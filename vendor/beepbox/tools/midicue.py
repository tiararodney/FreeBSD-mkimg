#!/usr/bin/env python3
"""Minimal MIDI -> beepbox event converter.

Parses a type-0/1 standard MIDI file and prints note events converted
to beepbox units (start/duration in centiseconds, pitch in Hz), ready
to paste into a raw cue table.  One voice per row.

usage: midicue.py file.mid
"""
import sys

d = open(sys.argv[1], 'rb').read()
assert d[:4] == b'MThd', "not a MIDI file"
ntrk = int.from_bytes(d[10:12], 'big')
div = int.from_bytes(d[12:14], 'big')
assert div & 0x8000 == 0, "SMPTE division not supported"

def vlq(buf, i):
    v = 0
    while True:
        b = buf[i]; i += 1
        v = (v << 7) | (b & 0x7f)
        if not b & 0x80:
            return v, i

# collect (tick, note, vel, on/off) across all tracks
events = []
pos = 14
for _ in range(ntrk):
    assert d[pos:pos+4] == b'MTrk'
    ln = int.from_bytes(d[pos+4:pos+8], 'big')
    i, end, tick, status = pos + 8, pos + 8 + ln, 0, None
    while i < end:
        dt, i = vlq(d, i)
        tick += dt
        if d[i] & 0x80:
            status = d[i]; i += 1
        if status == 0xff:
            meta = d[i]; i += 1
            mlen, i = vlq(d, i)
            if meta == 0x51:
                tempo = int.from_bytes(d[i:i+3], 'big')
                events.append((tick, 'tempo', tempo, 0))
            i += mlen
        elif status in (0xf0, 0xf7):
            mlen, i = vlq(d, i)
            i += mlen
        else:
            ev, ch = status & 0xf0, status & 0x0f
            if ev in (0x80, 0x90):
                note, vel = d[i], d[i+1]; i += 2
                events.append((tick, 'on' if ev == 0x90 and vel else 'off',
                               note, vel))
            elif ev in (0xa0, 0xb0, 0xe0):
                i += 2
            else:
                i += 1
    pos = end

events.sort(key=lambda e: e[0])
tempo = 500000  # default 120 BPM
t0 = tempo / div / 10000.0  # ticks -> centiseconds
live, notes = {}, []
for tick, kind, a, b in events:
    if kind == 'tempo':
        tempo = a
        t0 = tempo / div / 10000.0
    elif kind == 'on':
        live.setdefault(a, []).append((tick, b))
    else:
        if live.get(a):
            start, vel = live[a].pop(0)
            hz = 440.0 * 2 ** ((a - 69) / 12)
            notes.append((round(start * t0), round((tick - start) * t0),
                          a, round(hz), vel))

notes.sort()
print("start(cs) dur(cs) midi hz vel")
for s, d_, m, hz, v in notes:
    print(f"{s:8d} {d_:6d} {m:4d} {hz:5d} {v:4d}")
print(f"\n{len(notes)} notes, total ~{max(s+d_ for s, d_, *_ in notes)} cs "
      f"({div} ticks/quarter)")
print("\nevent table rows:")
for s, d_, m, hz, v in notes:
    print(f"\t{{ {hz:3d}, {s:3d}, {d_:3d} }},\t/* midi {m} */")
