/*
 * beepbox - play a melody on whatever buzzer this machine has.
 *
 * The melody is a spkr(4) "play string" (the IBM BASIC PLAY subset).
 * Two backends render the very same parsed tone list:
 *
 *   spkr   /dev/speaker   PC console speaker / piezo   (needs root)
 *   oss    /dev/dsp       synthesized square waves on the sound card
 *
 * Auto-selection prefers the piezo when it is both usable and confirmed
 * audible ("beepbox -p" records that once), and falls back to the sound
 * card otherwise - so one command works on devices with and without a
 * wired-up piezo.
 *
 * The play-string interpreter mirrors sys/dev/speaker/spkr.c exactly
 * (integer centisecond math, pitch table, and quirks included), so both
 * backends render identical output.
 */

#include <sys/types.h>
#include <sys/ioctl.h>
#include <sys/soundcard.h>
#include <sys/stat.h>

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <dev/speaker/speaker.h>	/* tone_t, SPKRTONE */

/* ---- constants mirrored from spkr.c ---- */
#define WHOLE_NOTE	4	/* quarter notes per whole note */
#define MIN_VALUE	64	/* the most we can divide a note by */
#define DFLT_VALUE	4	/* default value (quarter note) */
#define FILLTIME	8	/* for articulation, break note in parts */
#define STACCATO	6	/* 6/8 of note interval is filled */
#define NORMAL		7	/* 7/8 of note interval is filled */
#define LEGATO		8	/* all of note interval is filled */
#define DFLT_OCTAVE	4
#define MIN_TEMPO	32
#define DFLT_TEMPO	120
#define MAX_TEMPO	255
#define NUM_MULT	3
#define DENOM_MULT	2
#define OCTAVE_NOTES	12

/* letter to half-tone:  A   B  C  D  E  F  G */
static const int notetab[8] = { 9, 11, 0, 2, 4, 5, 7 };

/*
 * American Standard A440 equal-tempered scale, frequencies rounded to
 * nearest integer.  Our octave 0 is standard octave 2 (so "o2 c" is
 * middle C) - note this contradicts the spkr(4) man page, but matches
 * the kernel driver that has to render it.
 */
static const int pitchtab[] = {
/*        C     C#    D     D#    E     F     F#    G     G#    A     A#    B  */
/* 0 */   65,   69,   73,   78,   82,   87,   93,   98,  103,  110,  117,  123,
/* 1 */  131,  139,  147,  156,  165,  175,  185,  196,  208,  220,  233,  247,
/* 2 */  262,  277,  294,  311,  330,  349,  370,  392,  415,  440,  466,  494,
/* 3 */  523,  554,  587,  622,  659,  698,  740,  784,  831,  880,  932,  988,
/* 4 */ 1047, 1109, 1175, 1245, 1319, 1397, 1480, 1568, 1661, 1760, 1865, 1975,
/* 5 */ 2093, 2217, 2349, 2489, 2637, 2794, 2960, 3136, 3322, 3520, 3729, 3951,
/* 6 */ 4186, 4435, 4698, 4978, 5274, 5588, 5920, 6272, 6644, 7040, 7459, 7902,
};
#define NPITCH ((int)(sizeof(pitchtab) / sizeof(pitchtab[0])))	/* 84 */

/* ------------------------------------------------------------------ */
/* tone events: frequency in Hz, absolute start and duration, both in   */
/* centiseconds.  Sequential notes start where the previous one ended;  */
/* a chord is several events sharing one start (they may overlap).      */
/* ------------------------------------------------------------------ */

struct evt {
	int freq;	/* Hz */
	int start;	/* centiseconds from the start of the tune */
	int dur;	/* centiseconds */
};

static struct evt	*segs;
static size_t		 nsegs, capsegs;
static int		 now_cs;	/* playback cursor, centiseconds */

static void
emit(int freq, int start, int dur)
{
	if (dur <= 0)
		return;
	if (nsegs == capsegs) {
		capsegs = capsegs ? capsegs * 2 : 256;
		segs = realloc(segs, capsegs * sizeof *segs);
		if (segs == NULL) {
			fprintf(stderr, "beepbox: out of memory\n");
			exit(1);
		}
	}
	segs[nsegs].freq = freq;
	segs[nsegs].start = start;
	segs[nsegs].dur = dur;
	nsegs++;
}

/* ------------------------------------------------------------------ */
/* play-string interpreter, mirroring playstring() in spkr.c          */
/* ------------------------------------------------------------------ */

struct pstate {
	int octave;	/* currently selected octave */
	int whole;	/* whole-note time at current tempo, in ticks */
	int value;	/* whole divisor for note time */
	int fill;	/* controls spacing of notes */
	int octtrack;	/* octave-tracking on? */
	int octprefix;	/* override current octave-tracking state? */
	int lastpitch;
};

/* compute the pitch of a letter note (cp[1] may be an accidental),
 * advancing *cpp past it; mirrors the letter case of playstring() */
static int
note_pitch(struct pstate *st, char c, const char **cpp)
{
	const char *cp = *cpp;
	int pitch = notetab[c - 'A'] + st->octave * OCTAVE_NOTES;

	if (cp[1] == '#' || cp[1] == '+') {
		++pitch;
		++cp;
	} else if (cp[1] == '-') {
		--pitch;
		++cp;
	}
	if (st->octtrack && !st->octprefix) {
		if (abs(pitch - st->lastpitch) >
		    abs(pitch + OCTAVE_NOTES - st->lastpitch)) {
			++st->octave;
			pitch += OCTAVE_NOTES;
		}
		if (abs(pitch - st->lastpitch) >
		    abs(pitch - OCTAVE_NOTES - st->lastpitch)) {
			--st->octave;
			pitch -= OCTAVE_NOTES;
		}
	}
	st->octprefix = 0;
	st->lastpitch = pitch;
	*cpp = cp;
	return pitch;
}

static void
playtones(struct pstate *st, const int *pitches, int np, int value,
    int sustain)
{
	int sound, silence, snum = 1, sdenom = 1, i;

	/* this weirdness avoids floating-point arithmetic (and matches
	 * spkr.c, dots quirk included) */
	for (; sustain; sustain--) {
		snum *= NUM_MULT;
		sdenom *= DENOM_MULT;
	}

	if (value == 0 || sdenom == 0)
		return;

	for (i = 0; i < np; i++) {
		if (pitches[i] < -1 || pitches[i] > NPITCH - 1) {
			fprintf(stderr, "beepbox: pitch out of range\n");
			exit(2);
		}
	}

	if (np == 1 && pitches[0] == -1) {
		/* rest: just advance the cursor */
		now_cs += st->whole * snum / (value * sdenom);
		return;
	}

	sound = (st->whole * snum) / (value * sdenom)
	    - (st->whole * (FILLTIME - st->fill)) / (value * FILLTIME);
	silence = st->whole * (FILLTIME - st->fill) * snum /
	    (FILLTIME * value * sdenom);

	for (i = 0; i < np; i++) {
		if (pitches[i] == -1)
			continue;
		emit(pitchtab[pitches[i]], now_cs, sound);
	}
	now_cs += sound;
	if (st->fill != LEGATO)
		now_cs += silence;
}

#define GETNUM(cp, v)							\
	for ((v) = 0; isdigit((unsigned char)(cp)[1]); )		\
		(v) = (v) * 10 + (*++(cp) - '0')

static void
playstring(struct pstate *st, const char *s)
{
	const char *cp;
	int pitch, oldfill;

	for (cp = s; *cp != '\0'; cp++) {
		int sustain, timeval, tempo;
		char c = toupper((unsigned char)*cp);

		switch (c) {
		case 'A': case 'B': case 'C': case 'D':
		case 'E': case 'F': case 'G': {
			int tv = 0, pitches[1];

			/* compute pitch */
			pitch = note_pitch(st, c, &cp);

			/* ...which may be followed by an override time value */
			GETNUM(cp, tv);
			if (tv <= 0 || tv > MIN_VALUE)
				tv = st->value;

			/* ...and/or sustain dots */
			for (sustain = 0; cp[1] == '.'; cp++)
				sustain++;

			/* ...and/or a slur mark */
			oldfill = st->fill;
			if (cp[1] == '_') {
				st->fill = LEGATO;
				++cp;
			}

			pitches[0] = pitch;
			playtones(st, pitches, 1, tv, sustain);
			st->fill = oldfill;
			break;
		}
		case '[': {
			/* beepbox extension: [ceg]4 - several pitches sounding
			 * together, sharing one time value.  spkr(4) has no
			 * chords; the piezo plays them sequentially. */
			int pitches[32], np = 0, tv = 0;

			while (cp[1] != '\0' && cp[1] != ']') {
				char nc = toupper((unsigned char)*++cp);

				if (nc >= 'A' && nc <= 'G') {
					if (np >= 32) {
						fprintf(stderr, "beepbox: "
						    "chord too large\n");
						exit(2);
					}
					pitches[np++] = note_pitch(st, nc, &cp);
				} else if (nc == 'N') {
					GETNUM(cp, pitch);
					if (pitch < 0 || pitch > NPITCH) {
						fprintf(stderr, "beepbox: note N%d "
						    "out of range (N0..N84)\n", pitch);
						exit(2);
					}
					if (np >= 32) {
						fprintf(stderr, "beepbox: "
						    "chord too large\n");
						exit(2);
					}
					pitches[np++] = pitch - 1;
				}
				/* anything else inside a chord is skipped */
			}
			if (cp[1] == ']')
				++cp;
			if (np == 0)
				break;

			GETNUM(cp, tv);
			if (tv <= 0 || tv > MIN_VALUE)
				tv = st->value;
			for (sustain = 0; cp[1] == '.'; cp++)
				sustain++;
			oldfill = st->fill;
			if (cp[1] == '_') {
				st->fill = LEGATO;
				++cp;
			}
			playtones(st, pitches, np, tv, sustain);
			st->fill = oldfill;
			break;
		}
		case 'O':
			if (cp[1] == 'N' || cp[1] == 'n') {
				st->octprefix = st->octtrack = 0;
				++cp;
			} else if (cp[1] == 'L' || cp[1] == 'l') {
				st->octtrack = 1;
				++cp;
			} else {
				GETNUM(cp, st->octave);
				if (st->octave >= NPITCH / OCTAVE_NOTES)
					st->octave = DFLT_OCTAVE;
				st->octprefix = 1;
			}
			break;
		case '>':
			if (st->octave < NPITCH / OCTAVE_NOTES - 1)
				st->octave++;
			st->octprefix = 1;
			break;
		case '<':
			if (st->octave > 0)
				st->octave--;
			st->octprefix = 1;
			break;
		case 'N': {
			int pitches[1];

			GETNUM(cp, pitch);
			if (pitch < 0 || pitch > NPITCH) {
				fprintf(stderr, "beepbox: note N%d out of "
				    "range (N0..N84)\n", pitch);
				exit(2);
			}
			for (sustain = 0; cp[1] == '.'; cp++)
				sustain++;
			oldfill = st->fill;
			if (cp[1] == '_') {
				st->fill = LEGATO;
				++cp;
			}
			/* N is 1-based; N0 plays pitch -1 == rest */
			pitches[0] = pitch - 1;
			playtones(st, pitches, 1, st->value, sustain);
			st->fill = oldfill;
			break;
		}
		case 'L':
			GETNUM(cp, st->value);
			if (st->value <= 0 || st->value > MIN_VALUE)
				st->value = DFLT_VALUE;
			break;
		case 'P':
		case '~': {
			int rest = -1;

			GETNUM(cp, timeval);
			if (timeval <= 0 || timeval > MIN_VALUE)
				timeval = st->value;
			for (sustain = 0; cp[1] == '.'; cp++)
				sustain++;
			playtones(st, &rest, 1, timeval, sustain);
			break;
		}
		case 'T':
			GETNUM(cp, tempo);
			if (tempo < MIN_TEMPO || tempo > MAX_TEMPO)
				tempo = DFLT_TEMPO;
			st->whole = (100 * 60 * WHOLE_NOTE) / tempo;
			break;
		case 'M':
			if (cp[1] == 'N' || cp[1] == 'n') {
				st->fill = NORMAL;
				++cp;
			} else if (cp[1] == 'L' || cp[1] == 'l') {
				st->fill = LEGATO;
				++cp;
			} else if (cp[1] == 'S' || cp[1] == 's') {
				st->fill = STACCATO;
				++cp;
			}
			break;
		default:
			/* spkr.c silently skips anything it does not know */
			break;
		}
	}
}

static void
parse_melody(const char *s)
{
	struct pstate st;

	st.octave = DFLT_OCTAVE;
	st.whole = (100 * 60 * WHOLE_NOTE) / DFLT_TEMPO;
	st.fill = NORMAL;
	st.value = DFLT_VALUE;
	st.octtrack = 0;
	st.octprefix = 1;
	st.lastpitch = OCTAVE_NOTES * DFLT_OCTAVE;
	now_cs = 0;

	playstring(&st, s);
}

/* load a raw event cue (exact Hz/centiseconds, no play-string) */
static void
load_events(const struct evt *ev, size_t n)
{
	size_t i;

	segs = malloc(n * sizeof *segs);
	if (segs == NULL) {
		fprintf(stderr, "beepbox: out of memory\n");
		exit(1);
	}
	memcpy(segs, ev, n * sizeof *segs);
	nsegs = capsegs = n;
	now_cs = 0;
	for (i = 0; i < n; i++)
		if (segs[i].start + segs[i].dur > now_cs)
			now_cs = segs[i].start + segs[i].dur;
}

/* ------------------------------------------------------------------ */
/* backends                                                           */
/* ------------------------------------------------------------------ */

static const char *spkr_path = "/dev/speaker";
static const char *oss_path = "/dev/dsp";
static const char *oss_path_fallback = "/dev/dsp0";

static int
spkr_available(void)
{
	int fd = open(spkr_path, O_WRONLY);

	if (fd < 0)
		return 0;
	close(fd);
	return 1;
}

static int
spkr_play(const struct evt *ev, size_t n)
{
	int fd, err = 0, cursor = 0;
	size_t i;

	fd = open(spkr_path, O_WRONLY);
	if (fd < 0) {
		fprintf(stderr, "beepbox: open %s: %s\n",
		    spkr_path, strerror(errno));
		return -1;
	}
	for (i = 0; i < n; i++) {
		tone_t one;

		if (ev[i].start > cursor) {
			/* articulation gap or rest: explicit silence */
			one.frequency = 0;
			one.duration = ev[i].start - cursor;
			if (ioctl(fd, SPKRTONE, &one) < 0) {
				fprintf(stderr, "beepbox: SPKRTONE: %s\n",
				    strerror(errno));
				err = -1;
				break;
			}
			cursor = ev[i].start;
		}
		/* the piezo has one voice; overlapping notes (chords)
		 * degrade to sequential playback */
		one.frequency = ev[i].freq;
		one.duration = ev[i].dur;
		if (ioctl(fd, SPKRTONE, &one) < 0) {
			fprintf(stderr, "beepbox: SPKRTONE: %s\n",
			    strerror(errno));
			err = -1;
			break;
		}
		cursor += ev[i].dur;
	}
	close(fd);
	return err;
}

static int
oss_available(void)
{
	int fd = open(oss_path, O_WRONLY);

	if (fd < 0)
		fd = open(oss_path_fallback, O_WRONLY);
	if (fd < 0)
		return 0;
	close(fd);
	return 1;
}

static void
write_all(int fd, const void *buf, size_t len)
{
	const char *p = buf;

	while (len > 0) {
		ssize_t w = write(fd, p, len);

		if (w < 0) {
			if (errno == EINTR)
				continue;
			fprintf(stderr, "beepbox: write dsp: %s\n",
			    strerror(errno));
			exit(1);
		}
		p += w;
		len -= (size_t)w;
	}
}

static int
oss_play(const struct evt *ev, size_t n)
{
	int fd, fmt = AFMT_S16_LE, ch = 2, rate = 48000;
	size_t i, total = 0;
	int16_t *buf;

	fd = open(oss_path, O_WRONLY);
	if (fd < 0)
		fd = open(oss_path_fallback, O_WRONLY);
	if (fd < 0) {
		fprintf(stderr, "beepbox: open %s: %s\n",
		    oss_path, strerror(errno));
		return -1;
	}
	(void)ioctl(fd, SNDCTL_DSP_SETFMT, &fmt);
	(void)ioctl(fd, SNDCTL_DSP_CHANNELS, &ch);
	(void)ioctl(fd, SNDCTL_DSP_SPEED, &rate);
	if (ch < 1)
		ch = 1;
	if (ch > 2)
		ch = 2;

	/* render the whole event list into one buffer, mixing overlaps */
	for (i = 0; i < n; i++) {
		size_t end = (size_t)(ev[i].start + ev[i].dur) *
		    (size_t)rate / 100;

		if (end > total)
			total = end;
	}
	buf = calloc(total ? total : 1, (size_t)ch * sizeof *buf);
	if (buf == NULL) {
		fprintf(stderr, "beepbox: out of memory\n");
		exit(1);
	}

	/* how many voices sound at once at the busiest moment? */
	int maxc = 1;
	for (i = 0; i < n; i++) {
		size_t j, c = 0;

		for (j = 0; j < n; j++)
			if (ev[j].freq > 0 &&
			    ev[j].start < ev[i].start + ev[i].dur &&
			    ev[i].start < ev[j].start + ev[j].dur)
				c++;
		if ((int)c > maxc)
			maxc = (int)c;
	}
	/* keep up to 3 voices at full level; more share the headroom */
	double gain = 0.25;
	if (maxc > 3)
		gain = 0.25 * 3.0 / maxc;

	for (i = 0; i < n; i++) {
		size_t a, b, s, ramp, ns;

		if (ev[i].freq <= 0)
			continue;
		a = (size_t)ev[i].start * (size_t)rate / 100;
		b = (size_t)(ev[i].start + ev[i].dur) * (size_t)rate / 100;
		if (b > total)
			b = total;
		ns = b - a;
		if (ns == 0)
			continue;

		ramp = (size_t)rate * 3 / 1000;	/* 3 ms attack/release */
		if (ramp * 2 > ns)
			ramp = ns / 2;

		for (s = 0; s < ns; s++) {
			double env = 1.0, v, ph;
			int c;

			ph = (double)s * (double)ev[i].freq / (double)rate;
			if (ramp > 0) {
				if (s < ramp)
					env = (double)s / ramp;
				else if (s >= ns - ramp)
					env = (double)(ns - s) / ramp;
			}
			/* square wave at 25% amplitude (shared headroom) */
			v = ((ph - (long)ph) < 0.5 ? 1.0 : -1.0) *
			    gain * env;
			for (c = 0; c < ch; c++) {
				int32_t acc = (int32_t)buf[(a + s) * (size_t)ch +
				    (size_t)c] + (int32_t)(v * 32767.0);

				if (acc > 32767)
					acc = 32767;
				if (acc < -32767)
					acc = -32767;
				buf[(a + s) * (size_t)ch + (size_t)c] =
				    (int16_t)acc;
			}
		}
	}
	if (total > 0)
		write_all(fd, buf, total * (size_t)ch * sizeof *buf);
	free(buf);
	/* drain: don't let close() cut off the tail of the tune */
	(void)ioctl(fd, SNDCTL_DSP_SYNC, NULL);
	close(fd);
	return 0;
}

/* ------------------------------------------------------------------ */
/* probe configuration: which backend is actually audible?            */
/* ------------------------------------------------------------------ */

enum bk { BK_SPKR = 0, BK_OSS = 1 };
enum pr { PR_UNKNOWN = 0, PR_OK, PR_SILENT, PR_UNAVAILABLE };

static const struct backend {
	enum bk	 id;
	const char *name;
	const char *path;
	const char *what;
	int	(*available)(void);
	int	(*play)(const struct evt *, size_t);
} backends[] = {
	{ BK_SPKR, "spkr", "/dev/speaker", "piezo / PC console speaker",
	  spkr_available, spkr_play },
	{ BK_OSS,  "oss",  "/dev/dsp",     "sound card (square-wave synth)",
	  oss_available, oss_play },
};
#define NBACKENDS ((int)(sizeof(backends) / sizeof(backends[0])))

static enum pr probe_result[2];

static void
config_path(char *dst, size_t dstsz)
{
	const char *env = getenv("BEEPBOX_CONF");
	const char *home = getenv("HOME");

	if (env != NULL && env[0] != '\0') {
		snprintf(dst, dstsz, "%s", env);
		return;
	}
	if (geteuid() == 0) {
		snprintf(dst, dstsz, "/usr/local/etc/beepbox.conf");
		return;
	}
	if (home != NULL && home[0] != '\0') {
		snprintf(dst, dstsz, "%s/.config/beepbox.conf", home);
		return;
	}
	snprintf(dst, dstsz, "/usr/local/etc/beepbox.conf");
}

static void
read_config(void)
{
	char path[1024], line[256];
	const char *home = getenv("HOME");
	FILE *f = NULL;

	if (getenv("BEEPBOX_CONF") != NULL && getenv("BEEPBOX_CONF")[0] != '\0') {
		snprintf(path, sizeof path, "%s", getenv("BEEPBOX_CONF"));
		f = fopen(path, "r");
	}
	if (f == NULL && home != NULL && home[0] != '\0') {
		snprintf(path, sizeof path, "%s/.config/beepbox.conf", home);
		f = fopen(path, "r");
	}
	if (f == NULL) {
		snprintf(path, sizeof path, "/usr/local/etc/beepbox.conf");
		f = fopen(path, "r");
	}
	if (f == NULL)
		return;
	while (fgets(line, sizeof line, f) != NULL) {
		char *eq = strchr(line, '='), *nl = strchr(line, '\n');
		int b;

		if (nl != NULL)
			*nl = '\0';
		if (line[0] == '#' || line[0] == '\0' || eq == NULL)
			continue;
		*eq = '\0';
		for (b = 0; b < NBACKENDS; b++) {
			char key[64];

			snprintf(key, sizeof key, "probe.%s",
			    backends[b].name);
			if (strcmp(line, key) != 0)
				continue;
			if (strcmp(eq + 1, "ok") == 0)
				probe_result[b] = PR_OK;
			else if (strcmp(eq + 1, "silent") == 0)
				probe_result[b] = PR_SILENT;
			else if (strcmp(eq + 1, "unavailable") == 0)
				probe_result[b] = PR_UNAVAILABLE;
		}
	}
	fclose(f);
}

static void
write_config(void)
{
	char path[1024], dir[1024];
	FILE *f;
	int b;

	config_path(path, sizeof path);
	snprintf(dir, sizeof dir, "%s", path);
	{
		char *slash = strrchr(dir, '/');

		if (slash != NULL && slash != dir) {
			*slash = '\0';
			(void)mkdir(dir, 0755);
		}
	}
	f = fopen(path, "w");
	if (f == NULL) {
		fprintf(stderr, "beepbox: cannot write %s: %s\n",
		    path, strerror(errno));
		return;
	}
	fprintf(f, "# beepbox probe results (written by 'beepbox -p')\n");
	for (b = 0; b < NBACKENDS; b++) {
		const char *v = "unknown";

		switch (probe_result[b]) {
		case PR_OK:		v = "ok"; break;
		case PR_SILENT:		v = "silent"; break;
		case PR_UNAVAILABLE:	v = "unavailable"; break;
		default:		break;
		}
		fprintf(f, "probe.%s=%s\n", backends[b].name, v);
	}
	fclose(f);
	printf("beepbox: probe results saved to %s\n", path);
}

static const char *
pr_name(enum pr p)
{
	switch (p) {
	case PR_OK:		return "audible";
	case PR_SILENT:		return "SILENT";
	case PR_UNAVAILABLE:	return "unavailable";
	default:		return "not probed";
	}
}

/* ------------------------------------------------------------------ */
/* backend selection                                                  */
/* ------------------------------------------------------------------ */

static const struct backend *
pick_backend(const char *want, int quiet)
{
	const struct backend *heur = NULL;
	int b, any_probe = 0;

	for (b = 0; b < NBACKENDS; b++) {
		if (probe_result[b] != PR_UNKNOWN)
			any_probe = 1;
	}

	if (want != NULL && strcmp(want, "auto") != 0) {
		for (b = 0; b < NBACKENDS; b++) {
			if (strcmp(want, backends[b].name) == 0) {
				if (!backends[b].available()) {
					fprintf(stderr, "beepbox: backend "
					    "'%s' (%s) is not available\n",
					    backends[b].name, backends[b].path);
					exit(1);
				}
				return &backends[b];
			}
		}
		fprintf(stderr, "beepbox: no such backend '%s'\n", want);
		exit(1);
	}

	/* auto: prefer a backend confirmed audible, piezo first */
	for (b = 0; b < NBACKENDS; b++) {
		if (!backends[b].available())
			continue;
		if (probe_result[b] == PR_OK)
			return &backends[b];
		if (heur == NULL)
			heur = &backends[b];
	}
	if (heur == NULL) {
		fprintf(stderr, "beepbox: no backend available "
		    "(need /dev/speaker or /dev/dsp)\n");
		exit(1);
	}
	if (!quiet) {
		if (any_probe)
			fprintf(stderr, "beepbox: no backend confirmed "
			    "audible, falling back to '%s'\n", heur->name);
		else if (isatty(STDERR_FILENO))
			fprintf(stderr, "beepbox: backends not probed yet; "
			    "run 'beepbox -p' once to find the audible one\n");
	}
	return heur;
}

/* ------------------------------------------------------------------ */
/* named melodies                                                     */
/* ------------------------------------------------------------------ */

/*
 * Four cues with deliberately different contour, register, rhythm and
 * affect (octave 2 == middle C in the spkr(4) scale):
 *
 *   started  fast ascending run C-E-G-C' landing on the dominant G'
 *            (open-ended: "under way", not yet resolved)
 *   failure  dark descending run G-F-Eb-Db collapsing to low C1
 *            (flattened steps, lowest register: "sunk")
 *   success  V-I cadence G-B-C' held, then a high C'' sparkle
 *            (resolved home + celebration)
 *   goodbye  gentle legato zigzag G-E-F-D-C settling home
 *            (a parting wave: slow, smooth, closing)
 */
/*
 * The fryer alarm, measured from a real in-store recording (analysis in
 * tools/): a 2.23 s cycle with two overlapping voices - a mid
 * "beep-boop" alternation (1500/1000 Hz) and a higher 2000 Hz "eep"
 * run.  The buzzer's pitches are exact round Hz, not tempered notes,
 * so this cue is a raw event table (start/duration in centiseconds)
 * rather than a play-string.  Two cycles, as the alarm repeats.
 */
static const struct evt fryer_ev[] = {
	/* cycle 1 */
	{ 1500,   0, 12 },	/* beep-boop-beep-boop-beep: steady */
	{ 1000,  14, 12 },	/* 140 ms pulse (from the clean 3rd phrase */
	{ 1500,  28, 12 },	/* occurrence in the recording) */
	{ 1000,  42, 12 },
	{ 1500,  56, 12 },
	{ 2000,  74,  9 },	/* beep-eep-eep-eep */
	{ 2000,  98, 12 },
	{ 2000, 110, 10 },
	{ 2000, 122,  9 },
	{ 1500, 152, 11 },	/* beep-boo-beep: steady 120 ms pulse */
	{ 1000, 164, 11 },
	{ 2000, 166,  6 },	/* second eep run, overlapping */
	{ 1500, 176, 11 },
	{ 2000, 190,  8 },
	{ 2000, 202,  8 },
	{ 2000, 213, 13 },
	{ 2000, 227,  5 },
	{ 2000, 240,  9 },
	/* cycle 2 */
	{ 1500, 223, 12 },
	{ 1000, 237, 12 },
	{ 1500, 251, 12 },
	{ 1000, 265, 12 },
	{ 1500, 279, 12 },
	{ 2000, 297,  9 },
	{ 2000, 321, 12 },
	{ 2000, 333, 10 },
	{ 2000, 345,  9 },
	{ 1500, 375, 11 },
	{ 1000, 387, 11 },
	{ 2000, 389,  6 },
	{ 1500, 399, 11 },
	{ 2000, 413,  8 },
	{ 2000, 425,  8 },
	{ 2000, 436, 13 },
	{ 2000, 450,  5 },
	{ 2000, 463,  9 },
};

/*
 * The Windows XP shutdown chime, chiptune approximation.  Exact pitches
 * and timing from a MIDI transcription (tools/midicue.py converts it):
 * the bell motif A♭5 - E♭5 - A♭4 over an A♭2+C3 pad, resolving to B♭4
 * over a G2+E♭3 chord.  As a raw event table (start/duration in
 * centiseconds) so the voices overlap exactly as the MIDI says.
 */
static const struct evt goodbyexp_ev[] = {
	{ 831,   0,  19 },	/* midi 80: A♭5, bell motif */
	{ 104,   0,  84 },	/* midi 44: A♭2 pad */
	{ 131,   0,  84 },	/* midi 48: C3 pad */
	{ 622,  28,  19 },	/* midi 75: E♭5 */
	{ 415,  56,  19 },	/* midi 68: A♭4 */
	{ 466,  84,  19 },	/* midi 70: B♭4, resolution */
	{  98,  84,  28 },	/* midi 43: G2 */
	{ 156,  84,  28 },	/* midi 51: E♭3 */
};

/*
 * The Windows XP startup chime, chiptune approximation.  Exact pitches
 * and timing from a MIDI reconstruction (tools/midicue.py): the bell
 * figure F6-E♭5-B♭5-A♭5-E♭5-F6(held)-B♭5 over A♭ pads, resolving over
 * an E♭-ish chord.  Doubled tracks were deduplicated and the sustained
 * F6 shimmer merged to one span.
 */
static const struct evt startedxp_ev[] = {
	{ 1245,   0,  30 },	/* F6: opening bell */
	{   87,   0,  90 },	/* F2 bass */
	{  262,   0, 180 },	/* C4 */
	{  311,   0, 180 },	/* E♭4 */
	{  415,   0, 180 },	/* A♭4  (A♭/F pad) */
	{  622,  30,  15 },	/* E♭5 */
	{  932,  45,  45 },	/* B♭5 */
	{  831,  90,  30 },	/* A♭5 */
	{  104,  90,  90 },	/* A♭2 bass */
	{  262,  90,  90 },	/* C4 */
	{  311,  90,  90 },	/* E♭4 */
	{  415,  90,  90 },	/* A♭4  (A♭ pad) */
	{ 1245,  90, 180 },	/* F6: held shimmer (merged sustain) */
	{  622, 120,  30 },	/* E♭5 */
	{  156, 180,  90 },	/* E♭3 */
	{  233, 180,  90 },	/* B♭3 */
	{  349, 180,  90 },	/* F4 */
	{  392, 180,  90 },	/* G4  (E♭ pad) */
	{  932, 180,  90 },	/* B♭5 */
};

static const struct namedmel {
	const char *name;
	const char *aliases;	/* comma-separated */
	const char *desc;
	const char *str;	/* play-string, or NULL for a raw cue */
	const struct evt *ev;	/* raw event list, or NULL */
	size_t nev;
} melodies[] = {
	{ "started", "begin,launch",
	  "work started: quick ascent, ends open on the dominant",
	  "o2 t240 l16 c e g > c g2", NULL, 0 },
	{ "failure", "error,failed,fail",
	  "work failed: dark descent, collapses to low C",
	  "o2 t180 l8 g f e- d- < c2", NULL, 0 },
	{ "success", "completed,done,ok",
	  "work completed OK: V-I cadence with a high sparkle",
	  "o2 t200 l8 g b > c2 p16 > c4", NULL, 0 },
	{ "goodbye", "bye,farewell,shutdown,halt",
	  "signing off: gentle legato wave home",
	  "o2 t160 ml l4 g e f d c2", NULL, 0 },
	{ "fryer", "fryers,mcfryer",
	  "fryer alarm: two-voice 2.23 s cycle x2, measured from a real "
	  "in-store recording",
	  NULL, fryer_ev, sizeof(fryer_ev) / sizeof(fryer_ev[0]) },
	{ "goodbye-xp", "xp-shutdown,xpshutdown,windows-xp",
	  "Windows XP shutdown chime, chiptune approximation "
	  "(from a MIDI transcription)",
	  NULL, goodbyexp_ev,
	  sizeof(goodbyexp_ev) / sizeof(goodbyexp_ev[0]) },
	{ "started-xp", "xp-startup,xpstart,windows-xp-startup",
	  "Windows XP startup chime, chiptune approximation "
	  "(from a MIDI reconstruction)",
	  NULL, startedxp_ev,
	  sizeof(startedxp_ev) / sizeof(startedxp_ev[0]) },
};
#define NMELODIES ((int)(sizeof(melodies) / sizeof(melodies[0])))

static const struct namedmel *
find_melody(const char *name)
{
	int i;

	for (i = 0; i < NMELODIES; i++) {
		const char *p;

		if (strcmp(name, melodies[i].name) == 0)
			return &melodies[i];
		for (p = melodies[i].aliases; *p != '\0'; ) {
			const char *q = strchr(p, ',');
			size_t len = (q != NULL) ? (size_t)(q - p) : strlen(p);

			if (strlen(name) == len && strncmp(name, p, len) == 0)
				return &melodies[i];
			if (q == NULL)
				break;
			p = q + 1;
		}
	}
	fprintf(stderr, "beepbox: no named melody '%s' (see 'beepbox -l')\n",
	    name);
	exit(2);
}

/* ------------------------------------------------------------------ */
/* modes                                                              */
/* ------------------------------------------------------------------ */

static void
list_backends(const char *want)
{
	const struct backend *sel = pick_backend("auto", 1);
	int b, m;

	printf("%-6s %-14s %-32s %-11s %-12s\n",
	    "name", "device", "what", "usable", "probe");
	for (b = 0; b < NBACKENDS; b++) {
		printf("%-6s %-14s %-32s %-11s %-12s%s\n",
		    backends[b].name, backends[b].path, backends[b].what,
		    backends[b].available() ? "yes" : "no",
		    pr_name(probe_result[b]),
		    backends[b].id == sel->id ? "   <- selected" : "");
	}
	if (want != NULL && strcmp(want, "auto") != 0)
		printf("(forced backend: %s)\n", want);

	printf("\nnamed melodies (beepbox -n name):\n");
	for (m = 0; m < NMELODIES; m++)
		printf("  %-9s %s\n          [%s]\n",
		    melodies[m].name, melodies[m].desc,
		    melodies[m].str != NULL ? melodies[m].str :
		    "raw event cue");
}

static void
probe(void)
{
	static const struct evt chime[] = {
		{ 660, 0, 20 }, { 880, 26, 20 }, { 1100, 52, 20 },
	};
	char answer[32];
	int b;

	for (b = 0; b < NBACKENDS; b++) {
		if (!backends[b].available()) {
			probe_result[b] = PR_UNAVAILABLE;
			printf("backend '%s' (%s): not available, skipping\n",
			    backends[b].name, backends[b].what);
			continue;
		}
		printf("playing a chime on '%s' (%s)...\n",
		    backends[b].name, backends[b].what);
		(void)backends[b].play(chime, sizeof chime / sizeof chime[0]);

		printf("did you hear the chime on '%s'? [y/N] ",
		    backends[b].name);
		fflush(stdout);
		if (fgets(answer, sizeof answer, stdin) == NULL)
			answer[0] = '\0';
		probe_result[b] = (answer[0] == 'y' || answer[0] == 'Y') ?
		    PR_OK : PR_SILENT;
	}
	write_config();
	{
		const struct backend *sel = pick_backend("auto", 0);

		printf("auto selection now uses: '%s' (%s)\n",
		    sel->name, sel->what);
	}
}

static char *
read_stdin(void)
{
	size_t len = 0, cap = 4096;
	char *buf = malloc(cap);

	if (buf == NULL) {
		fprintf(stderr, "beepbox: out of memory\n");
		exit(1);
	}
	for (;;) {
		size_t r = fread(buf + len, 1, cap - len - 1, stdin);

		len += r;
		if (r == 0)
			break;
		if (len + 1 >= cap) {
			cap *= 2;
			buf = realloc(buf, cap);
			if (buf == NULL) {
				fprintf(stderr, "beepbox: out of memory\n");
				exit(1);
			}
		}
	}
	buf[len] = '\0';
	return buf;
}

static void
dump_events(void)
{
	size_t i;

	/* start(s)  dur(s)  freq(Hz)  end(s) */
	for (i = 0; i < nsegs; i++)
		printf("%6.2f %6.2f %6d %6.2f\n",
		    segs[i].start / 100.0, segs[i].dur / 100.0,
		    segs[i].freq, (segs[i].start + segs[i].dur) / 100.0);
}

static void
usage(int code)
{
	fprintf(stderr,
"usage: beepbox [-l] [-p] [-d] [-q] [-b backend] [-n name | playstring ...]\n"
"\n"
"  playstring   spkr(4) melody, e.g. \"o2 t200 l8 c e g c>\"\n"
"               chords are a beepbox extension: [ceg]4 plays c,e,g\n"
"               together (the piezo, being one voice, plays them in\n"
"               sequence)\n"
"               (default: read the melody from stdin)\n"
"  -n name      play a named melody: started | failure | success |\n"
"               goodbye | fryer | goodbye-xp | started-xp\n"
"               (aliases: begin/launch, error/failed, completed/done/ok,\n"
"                bye/farewell/shutdown/halt, fryers/mcfryer,\n"
"                xp-shutdown/windows-xp, xp-startup)\n"
"  -b backend   auto | spkr | oss   (default: auto)\n"
"  -l           list backends and named melodies, then exit\n"
"  -p           probe which backend is audible and save the answer\n"
"  -d           dump the parsed event list (start dur freq end) and exit\n"
"  -q           quiet (no diagnostics on stderr)\n"
"\n"
"backends: spkr = /dev/speaker piezo (root), oss = /dev/dsp sound card\n"
"auto prefers the piezo when it is available and probed audible,\n"
"else falls back to the sound card.  Run 'sudo beepbox -p' once.\n");
	exit(code);
}

int
main(int argc, char **argv)
{
	const char *want = NULL, *named = NULL;
	char *melody = NULL;
	const struct backend *sel;
	int ch, list = 0, doprobe = 0, quiet = 0, dump = 0;

	while ((ch = getopt(argc, argv, "b:n:lpdqh")) != -1) {
		switch (ch) {
		case 'b': want = optarg; break;
		case 'n': named = optarg; break;
		case 'l': list = 1; break;
		case 'p': doprobe = 1; break;
		case 'd': dump = 1; break;
		case 'q': quiet = 1; break;
		case 'h': usage(0); break;
		default: usage(2);
		}
	}
	argc -= optind;
	argv += optind;

	read_config();

	if (list) {
		list_backends(want);
		return 0;
	}
	if (doprobe) {
		probe();
		return 0;
	}

	if (named != NULL && argc > 0)
		usage(2);
	if (named != NULL) {
		const struct namedmel *mel = find_melody(named);

		if (mel->ev != NULL) {
			load_events(mel->ev, mel->nev);
		} else {
			melody = strdup(mel->str);
			if (melody == NULL) {
				fprintf(stderr, "beepbox: out of memory\n");
				return 1;
			}
		}
	} else if (argc > 0) {
		size_t len = 0;
		int i;

		for (i = 0; i < argc; i++)
			len += strlen(argv[i]) + 1;
		melody = malloc(len + 1);
		if (melody == NULL) {
			fprintf(stderr, "beepbox: out of memory\n");
			return 1;
		}
		melody[0] = '\0';
		for (i = 0; i < argc; i++) {
			if (i > 0)
				strcat(melody, " ");
			strcat(melody, argv[i]);
		}
	} else if (!isatty(STDIN_FILENO)) {
		melody = read_stdin();
	} else {
		usage(2);
	}

	if (melody != NULL) {
		parse_melody(melody);
		free(melody);
	}

	if (dump) {
		dump_events();
		return 0;
	}

	if (nsegs == 0) {
		if (!quiet)
			fprintf(stderr, "beepbox: nothing to play\n");
		return 0;
	}

	sel = pick_backend(want, quiet);
	if (!quiet)
		fprintf(stderr, "beepbox: playing %zu tone(s) on '%s' (%s)\n",
		    nsegs, sel->name, sel->what);
	return sel->play(segs, nsegs) < 0 ? 1 : 0;
}
