# beepbox

Play a melody on whatever buzzer a machine actually has: the piezo
(PC console speaker) if it is wired up and audible, otherwise the real
speakers via the sound card. One command, one melody format, any device.

## The "common doorway"

FreeBSD offers no single kernel door to "a buzzer":

| path | device | drives | notes |
|------|--------|--------|-------|
| `spkr` | `/dev/speaker` (`speaker.ko`) | piezo / PC-speaker circuit | root, play-string API |
| `oss` | `/dev/dsp` (sound card) | real speakers | unprivileged PCM |
| HDA "beep widget" | — | codec-internal beeper | **not usable**: `hdaa` exposes it only as a record source, never triggerable |

So the common doorway is the **melody notation** itself: beepbox parses a
`spkr(4)` play-string (IBM BASIC `PLAY` subset) into a tone list and
renders it on the selected backend. The parser mirrors
`sys/dev/speaker/spkr.c` exactly (same pitch table, same integer
centisecond timing, quirks included), so both backends sound identical.

## Usage

```
beepbox [-l] [-p] [-d] [-q] [-b backend] [-n name | playstring ...]

  playstring   spkr(4) melody, e.g. "o2 t200 l8 c e g c>"
               chords are a beepbox extension: [ceg]4 plays c,e,g
               together (the piezo, being one voice, plays them in
               sequence)
               (default: read the melody from stdin)
  -n name      play a named melody: started | failure | success |
               goodbye | fryer | goodbye-xp | started-xp
  -b backend   auto | spkr | oss   (default: auto)
  -l           list backends and named melodies, then exit
  -p           probe which backend is audible and save the answer
  -d           dump the parsed event list (start dur freq end) and exit
  -q           quiet (no diagnostics on stderr)
```

Examples:

```
beepbox -n success                      # "completed OK" cue
beepbox -n fryer                        # measured two-voice fryer alarm
beepbox 'o2 t240 l16 c e g > c g2'      # ad-hoc melody
beepbox -d '[ceg]4 c'                   # inspect what would play
echo 'o3 t120 l4 c d e f g4' | beepbox  # from stdin
sudo beepbox -b spkr -n failure         # force the piezo path
```

## Backend selection

`auto` prefers the piezo when it is **usable and confirmed audible**,
else falls back to the sound card. Some machines (e.g. ThinkPad X270)
have a working `/dev/speaker` whose PC-speaker circuit is not wired to
any transducer — usable, but silent. Audibility cannot be detected from
software, so run once:

```
sudo beepbox -p     # plays a chime per backend, asks "heard it?"
```

Results persist to `/usr/local/etc/beepbox.conf` (root) or
`~/.config/beepbox.conf` (user); `BEEPBOX_CONF` overrides the path.

```
$ beepbox -l
name   device         what                             usable      probe
spkr   /dev/speaker   piezo / PC console speaker       no          SILENT
oss    /dev/dsp       sound card (square-wave synth)   yes         audible   <- selected
```

## Named melodies

| name | aliases | character |
|------|---------|-----------|
| `started` | begin, launch | quick ascent, ends open on the dominant |
| `failure` | error, failed, fail | dark descent, collapses to low C |
| `success` | completed, done, ok | V-I cadence with a high sparkle |
| `goodbye` | bye, farewell, shutdown, halt | gentle legato wave home (signing off) |
| `fryer` | fryers, mcfryer | fryer alarm: two-voice 2.23 s cycle x2, measured from a real in-store recording (raw Hz event table: 1500/1000 beep-boop voice + 2000 eep voice, overlapping) |
| `goodbye-xp` | xp-shutdown, xpshutdown, windows-xp | Windows XP shutdown chime, chiptune approximation (from a MIDI transcription: A♭5-E♭5-A♭4 bell motif over A♭2+C3 pad, resolving to B♭4 over G2+E♭3) |
| `started-xp` | xp-startup, xpstart, windows-xp-startup | Windows XP startup chime, chiptune approximation (from a MIDI reconstruction: F6-E♭5-B♭5-A♭5-E♭5-F6(held)-B♭5 over A♭ pads, resolving over E♭) |

## Play-string quick reference

Notes `CDEFGAB` with `#`/`+` sharp, `-` flat; `O n` octave (0-6,
`O L`/`O N` octave tracking); `>` `<` octave up/down; `N n` note 1-84
(`N0` = rest); `L n` note value (1-64, default 4 = quarter); `T n`
tempo in quarter notes/min (32-255, default 120); `P n` / `~` rest;
`M L|N|S` legato/normal/staccato; `.` sustain dots; `_` slur.
`[ceg]` plays the bracketed notes together (beepbox extension; not in
spkr(4) — the piezo plays chords sequentially).

**Gotcha:** in the kernel's scale, octave 2 is middle C ("o2 c" = 262
Hz) — the `spkr(4)` man page says octave 3, which is wrong. beepbox
matches the driver, not the man page.

## Build / install

```
make            # needs a C compiler only
make install    # PREFIX=$(HOME) by default -> ~/bin/beepbox
```

## Requirements

- FreeBSD (uses `dev/speaker/speaker.h` and OSS ioctls).
- `/dev/speaker` needs `speaker.ko` loaded and root:
  `sudo kldload speaker` (or `speaker_load="YES"` in `/boot/loader.conf`).
- `/dev/dsp` works unprivileged; the synth renders square waves at 25%
  amplitude, 48 kHz stereo, with 3 ms attack/release ramps.
