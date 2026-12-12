# Last Light · ENCORE soundcheck

An original instrumental written for ENCORE, in E minor at 120 BPM, 4/4. The electric piano introduces the five-note E–G–E–D–B call. In the chorus the guitar bends up from D to play that same E. A quieter answer, G–B–A–G–E, leaves room for the bass. No vocals, samples, loops, external recordings, pretrained instruments or third-party musical material are used. All score, sound design and mix decisions are in `Tools/Music/`. No external music credits or sample clearances are required.

## Listen for

| Seconds | Arrangement | Stereo RMS (dBFS) |
| --- | --- | ---: |
| 0–1.400 | Digital silence | — |
| 1.400–5.400 | Tines, then hat count-in, finger bass and a clean guitar pickup | −28.12 |
| 5.400–13.400 | Em9/A13 pocket, clipped upstrokes, ghost snares and a three-tom turn | −21.20 |
| 13.400–20.775 | First four-bar climb; last bar cuts short | −20.00 |
| 20.775–21.400 | Hard rest; no crash on the way back | — |
| 21.400–25.400 | The original groove returns **quieter** | −22.74 |
| 25.400–33.400 | Second climb, rotary keys, palm mutes, cymbal swell, snare/tom fill at 32.400 | −18.10 |
| 33.400–49.400 | Wide, overdriven chorus; varied reprise at 41.400 | −10.91 |
| 49.400–54.400 | Last full-band chord, three piano pickups, final Em9 | −20.93 |
| 54.400–61.000 | Guaranteed digital silence | — |

These are score boundaries, not scene cues. The director only gets the audio. For this piece **only the stereo master `Resources/Soundcheck.wav` ships**, not the reference stems or events. It is a 61.000 s, 2,690,100-frame stereo WAV, signed 16-bit PCM at 44.1 kHz, 10,760,444 bytes including the 44-byte header. There are no cue or ancillary chunks.

## Reproduce and check

From the repository root, with Python 3.13.9, NumPy 2.3.2 and SciPy 1.16.1 (tested versions):

```sh
python3 Tools/Music/render.py
python3 Tools/Music/verify.py --release Resources/Soundcheck.wav
```

The first command writes only to ignored `.work/music/`. The second checks the bundled master against the new render. To intentionally replace the release, run `python3 Tools/Music/render.py --release Resources/Soundcheck.wav`. Rendering and checking are offline; the app needs neither Python nor the reference files.

```sh
python3 Tools/Music/render.py --mute drums --out .work/music/no-drums
python3 Tools/Music/verify.py .work/music/no-drums
python3 Tools/Music/render.py --tempo 180 --seed 71261 --mute guitar --mute keys --out .work/music/fast
python3 Tools/Music/verify.py .work/music/fast
```

`--tempo` accepts 60–180 BPM. `--seed` defaults to `38571` and varies touch, timing, string geometry, room and noise, not the form. Repeat `--mute` for `drums`, `bass`, `guitar`, `keys` or individual drum voices: `kick`, `snare`, `hat`, `openHat`, `tom`, `crash`, `swell`. A group mute leaves the other printed stems bit-identical, including the original kick ducking and linked limiter gain. Individual drum edits remix the kit before those processors.

Each output directory contains `Soundcheck.wav`, four aligned stereo stems (`drums.wav`, `bass.wav`, `guitar.wav`, `keys.wav`) and `events.json`. The JSON describes sample rate, frame count, tempo, seed, mutes, sections, quarter-note grid through the last band hit and a sorted event list. `sample` is the zero-based excitation frame after timing variation; `time` is seconds. Each event includes `stem`, `instrument`, `articulation`, velocity, MIDI `notes` and gate `duration` in seconds (zero for natural one-shots). A strummed chord is one event. `tom` uses high/mid/low articulations. `swell` is a continuous crescendo, not a crash strike. Muted events are absent.

## Sound and measurements

`score.py` arranges the parts. `players.py` models plucked strings with changing pitch, pickup position and partial decay, then applies a bass grit channel or clean and oversampled overdrive guitar amps. Independent rhythm doubles flank the lead. Tine modulation and rotary drawbars share the keyboard stem. Drumheads use falling pitch and decaying modes; filtered excitations supply stick, wires and metal. `render.py` adds seeded stereo room responses, guitar delay, fader rides and a common peak limiter that also protects stem subsets.

`verify.py` reads the printed PCM, not an internal floating-point mix. On Apple M3, one full render took 7.30 s wall time with 557,531,136 bytes maximum resident size (`/usr/bin/time -l`). Two renders matched byte for byte, including stems and JSON; different math libraries may change low-order bits.

- Release SHA-256: `0f6fbd21c2b9908de65d9d3be6ad10f05a40a61e8ba3ac478abfe0d754cc24ec`.
- Sample peak −1.682 dBFS; 4× resampled estimate −1.192 dBFS. Maximum absolute channel mean fell from 0.01035 to 0.000294 full scale after AC coupling. Stem sum differs from the mix by at most two 16-bit counts after rounding. First nonzero frame at 1.400023 s; last at 54.295034 s.
- First build by bar: −22.57, −20.80, −19.39, −17.74 dBFS (rest excluded). Second: −22.03, −20.34, −17.77, −15.27. The chorus gains 10.28 dB over the groove; score density rises from 13.25 to 26.69 attacks/s across all parts. Simultaneous instruments count separately.
- Mixed PCM spectral-flux peaks fell within 50 ms of 162/174 distinct kick/snare groups (including ghost strokes). Matched absolute error: median 2.99 ms, p95 5.30 ms. Coincident hits within 23 ms count once. This checks transient placement, **not** drum classification, rendered contact or device latency.
- Verified drum mute with bit-identical remaining stems, 180 BPM bass and drums (seed `71261`), and 60 BPM kick only (seed `6302`). Measurement and file checks only: internal audio audition was unavailable; no speaker playback was performed.

## After Rain · nocturne

The second master, `Resources/AfterRain.wav`, is a 46-second original rubato waltz. Thirteen bars vary between 58 and 78 BPM. Tines carry the melody over low held tones; two slowly bowed glass voices slide into the middle and the last voicing. Echoes give way to digital silence from 39 seconds. The instrumentation is intentionally sparse: there is **no drum part**. The analyzer still suggested one hit, so this is also a useful false-positive control.

```sh
python3 Tools/Music/nocturne.py
cmp .work/music/AfterRain.wav Resources/AfterRain.wav
```

The 88-gesture ledger stays in `.work/music/nocturne.json`, outside the bundle. The rerender matched byte for byte on the test Mac. Release SHA-256: `424202669f997f348fcbf86a130aaa12b9628d56914ab9f0d237b61944649985`.
