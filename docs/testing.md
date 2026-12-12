# ENCORE · performance notes

**12 December 2026 UTC** · Apple M3 (8 CPU, 10 GPU), 16 GB · macOS 27.2.1 (26B131) · SDK 27.2 · Apple Swift 6.4.2, Swift 5 mode, `-O -whole-module-optimization`, Apple Clang 21.0.0 `-O2` · arm64 · native Metal, 4× MSAA. The release app, tests, Blender and film renders ran on this Mac. Window runs used real local playback clocks at **zero gain**. No speaker audition, microphone, screen recording, streaming account or live tap. These results are for original and synthetic music, not general accuracy on a music library.

## Acceptance

| Area | Status | What actually ran |
| --- | --- | --- |
| Offline player and demo | **Verified** | Both bundled masters, shuffled local playlist, mono 48 kHz offset excerpt, stereo 44.1 kHz medley, corrupt input, pause, switching and replay. [Export](../Evidence/export.log) · [soak](../Evidence/soak.log) |
| Streaming DSP and pulse | **Verified** on fixtures | Separate tuning, withheld and audit seeds. 60–180 BPM, swing, offbeats, drift, meter and tempo changes, seek, muting, silence, noise. [Rhythm table](analysis.md#rhythm) |
| Mixed parts and drum voices | **Partial** | Clean melody estimates work; masked fills, speech and isolated bass still cause confusion. [Per-voice results](../Evidence/analysis.json) |
| Live process/system audio | **Partial** | Ring, timestamping, injected permission failure, switches, dropout and route/process loss passed. Real authorization, separate-player soundcheck and system tap **unattempted**; no permission requested. [Capture](capture.md) · [sanitizers](../Evidence/capture.log) |
| Spotify / browser services | **Unattempted** | No service integration or protected-stream test. A browser process can mix tabs. |
| Ensemble and sets | **Verified** for inspected shots | Four original characters, both transformations, return to rest, front/side/close frame sequences, [grayscale companion](../Evidence/Still/Companion.png), [slow motion](../Evidence/Film/At-the-Kit.mp4). Full-body collision freedom in every pose is **not** established. |
| Desktop controls | **Partial** | Windowed and companion launches, transport actions, source errors, offset and camera rendering exercised. No exhaustive manual menu, full-screen, transparent-desktop, accessibility or monitor hot-plug pass. |
| Real latency | **Partial** | Measured Metal presentation timestamps and reconstructed local contact. Simulated live timing is separate. Independent simultaneous audio/display measurement **blocked** by lack of a reference recording; Bluetooth, hardware route changes and an intentional system sleep/wake **unattempted**. |
| Frame pacing | **Partial** | Median meets 60/30 targets. Missed refresh intervals, including a 200 ms outlier, make a blanket smoothness claim inappropriate. |
| Packaging | **Verified** locally | Ad-hoc signature verified before and after extracting the ZIP to a fresh path containing spaces; launched outside the checkout's build directory with packaged assets, no server and preferences bypassed. [Final retest](../Evidence/export-final.log): 110.77 s, 18 checks, 0 failures. Network was not physically disabled. No second OS, clean user account, notarization or Gatekeeper distribution test. |

## How close are the hits?

Three different clocks matter. A detector can estimate an earlier onset without having known about it at that instant. A scheduled strike isn't necessarily on screen. A presentation timestamp isn't a microphone measurement.

1. **Detector.** In *Last Light*, 344/417 exact voices within ±45 ms, 24 extras (precision .935, recall .825). Onset labels have 3.37/9.72 ms median/p95 absolute error. Confirmation arrives **49.77/59.12 ms** after excitation; the corresponding 512-sample packet ends at 55.40/66.49 ms. Tempo lock at 120 BPM took 6 s from the first beat. 84/96 correct; median/p95 phase 4.57/13.47 ms. [Trace](../Evidence/analysis-soundcheck.csv)
2. **Geometry.** Rebuild the rendered tip and felt instances and test them against the head or the tilted cymbal profile. Take the closest sampled pose per stroke within 6 mm. Greedily match once per reference and contact by voice and smallest source-time difference (≤45 ms); require absolute contact error <126 ms. Missed and extra events are **not** included in the timing percentiles. The offline local study supplies all analyzed frames; the app instead maintains a bounded lookahead. The causal study releases only completed 512-sample packets on virtual frame ticks, without driver, display or acoustic delay. [Contact scores](../Evidence/contact.json) · [test code](../Tests/Stage/Checks/ContactStudy.swift)
3. **Displayed local frames.** Replay the geometry at the visual timestamps actually submitted for frames with valid `CAMetalDrawable.presentedTime`. Extrapolate the AVAudioPlayerNode sample playhead, corrected for reported output latency, from draw start to presentation. The local renderer estimates its display lead from previous callbacks. No pixel detection or physical end-to-end calibration. [Retina results](../Evidence/Retina/presentation.json) · [individual contacts](../Evidence/Retina/presented-contacts.csv)

**Last Light, 417 reference drum events.** Errors in ms; positive mean = late. “Basic” removes limb planning, not spectral analysis.

| Path | Matched | Missed | Extra | Median abs | p95 abs | Mean signed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Local basic, 60 Hz | 344 | 73 | 22 | 6.10 | 10.86 | +4.76 |
| Local planned, 60 Hz | 339 | 78 | 21 | 6.12 | 10.86 | +4.78 |
| Local planned, 30 Hz | 339 | 78 | 21 | 7.73 | 14.22 | +3.70 |
| Causal basic, 60 Hz | 344 | 73 | 22 | 74.20 | 92.31 | +77.19 |
| Causal planned, 60 Hz | 324 | 93 | 44 | 69.21 | 91.79 | +50.00 |
| Display estimate, 1664×1000 | 334 | 83 | 20 | 6.03 | 18.18 | +5.46 |
| Display estimate, 820×516 | 338 | 79 | 21 | 9.86 | 25.45 | +3.60 |
| Display estimate, 1664×1000, +80 ms lead | 333 | 84 | 20 | 73.22 | 85.79 | −73.20 |

**Causal surprise cost.** Of the 324 matches, 123 forecast contacts had 5.76/9.00 ms median/p95. The other 201, including surprises, had **74.54/92.31 ms**, missing the median target. There were 33 unconfirmed forecasts and 26 unmatched forecast contacts; the two definitions differ (subsequent detector confirmation vs reference matching). The after-lock on-grid subset of this song had 165 matches at 7.64/89.82 ms. Forecasts are guesses, not detections.

**Separate steady fixtures** · 48 kHz, seed `0x21C7F5`. Locked subset = matched strokes after the first stable lock within 18 ms of a grid beat. These meet the <50/<100 ms goals **before** display and device delays. Whole-track counts include the start and off-grid events.

| BPM | Causal match / total | Extra | Locked matches | Locked median / p95 ms | All-event mean signed ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| 60 | 51/60 | 3 | 19 | 10.68 / 75.11 | +34.48 |
| 90 | 70/85 | 7 | 29 | 9.60 / 78.13 | +34.91 |
| 120 | 88/115 | 9 | 42 | 10.88 / 71.01 | +32.14 |
| 150 | 110/141 | 11 | 52 | 5.24 / 73.18 | +26.08 |
| 180 | 122/170 | 11 | 65 | 9.09 / 78.84 | +29.88 |

## Seven experiments

The options are independently switchable. Only the tracking shot is off by default. See [stage results](../Evidence/stage.json), [musical comparisons](../Evidence/musical.json) and the [run summary](../Evidence/stage.log).

**A · Limb planner — partial.** Basic → planned: 7 → 0 impossible same-limb recoveries and 47 → 0 frames with crossed or too-close grips on the local master, at the cost of five matches. Local exact matches: kick-only 23/23, rolls 143/162, flams 57/60, rapid kicks 42/54, alternating toms 75/84, stops 34/38. **Failed stress case:** masked fills 56/136 with 30 extras. The planner shortens reactive strokes and skips implausible combinations. A rest trick is gated by a lull and beat confidence, not guaranteed future silence. In the side film, mint marks contact, orange a tip in the air, amber a forecast; local rendering does not need forecasts.

**[Listening test](../Evidence/Film/Listening-Test.mp4).** Six separate renders of the production rig, all at the same clock time. Across the first 18 seconds they scheduled 95 strokes on the mix, 2 on the mix minus the printed drum stem, 32 on 32 kicks, 128 on 128 snares, 0 on a sustained 55 Hz tone, 0 on silence. Counts are plans, not matches. The clip shows 5.4–17.4 seconds, soloing each input in turn; only the kick view uses a special pedal lens. Rebuild after generating stems with `python3 Tools/Music/contrast.py` (same FFmpeg requirement as the films).

An independent Blender triangle check at the 360 planned contact instants found no gaps outside 6 mm (kick clearance 0.722 mm). A sampled shaft sweep, 33 points per stick at 60 Hz, caught [183 face and 722 ear-pad overlaps](../Evidence/sticks-before.json). Changing cymbal placement and the windup path gave [zero in 7,320 hand samples](../Evidence/geometry.json), minimum sampled face clearance 3.017 mm. The fox's boot penetrated the wedge by [77 mm](../Evidence/geometry-before.json); the revised 81-pose sweep lands within 0.001 mm. These are geometry checks in stage units, not timing evidence or exhaustive swept volumes.

**B · Instrument evidence — partial.** Fast percussive analysis plus slower harmonic tracks, no source-separated playback. On synthetic equal-level lead swaps the first activity crossings took 80–320 ms. Eight clean bass notes produced eight correct positions. Removing guitar reduced false step-forward time from 66.3% with broad energy to zero with the part gate, but the isolated guitar stem only got 6% forward time. No singing control on either master or isolated guitar. [Classifier cost, confusion and pitch](analysis.md#parts-and-director) · [role gates](../Evidence/analysis-director.json)

**C · Phrase memory — partial.** Eight-beat fingerprints, at most 24 sections, no raw audio. At 134 BPM, ABAB and ABABC matched 2/2 returns each, ABC and near-repeat ABX had no false callbacks. A quieter return matched 2/2; extra percussion matched 4/4. First callback about 3.14 s into the repeated section. Disabled: no callbacks. The varied demo reprise itself did not earn a repeat callback. No assumption about the last chorus; changing a live song inside one process without a gap can evade track-change detection.

**D · Crowd waves — partial.** [Same cue at 46.61 s from two cameras](../Evidence/Still/Front-Row.png). 6,478 instanced silhouettes, 85.7% eligible, 28/32 phase bins, median authored delay 122 ms at the rail vs 1,082 ms high up. With waves off the seats stay but the coordinated lift, lean and wave light are suppressed. Deck proxy intrusions fell from 3/6,488 to 0/6,478 and 0/9,318. These measure seat data, not optical flow or individual clap accuracy. No natural vocal recording to validate phone cues. At 1664×1000, 240 offscreen frames per preset, GPU median/p95 2.98/4.01, 3.43/4.12, 3.49/4.25 ms for empty/standard/dense. [Density log](../Evidence/density.log)

**E · Tracking lens — partial, opt-in.** Compare [standard](../Evidence/Film/Last-Light.mp4) with the [same 12–37 seconds](../Evidence/Film/Thread-the-Needle.mp4). The second take follows the washer, cord and kit through the opening. Two moves, 985 frames. After adjusting the tail and shoe, subdivision bounds found zero camera positions inside 74 mm (minimum 87.88 mm), zero cropped tips in 1,158 post-travel checks. 90 interruptions across five tempos, six cut points and three outcomes returned wide. Frustum tests don't prove line of sight. Peak turn 4.07°/frame at 60 Hz is intentionally more aggressive than the house shot.

**F · Intimate rooftop — verified** on fixtures. [After Rain](../Evidence/Film/After-Rain.mp4) crosses half open at 7.933 s, never peaks, then closes. Disabling it leaves the garage. Delicate and loud sparse inputs choose the city; dense quiet and gain-step controls choose neither. Eight-second crossfade: city, then one peak at 44.045 s, zero simultaneous opening. The early arena detector fired at 10.689 s; now *Last Light* holds through the false return, peaks only at 33.441 s and reaches idle at 58.177 s. Two runs concatenated yield two peaks. Random starts can miss a reveal when context is lost.

**G · Local reprise — verified** on fixtures. 170/170 state hashes match at fixed timestamps in forward and reverse sampling across 24–120 Hz. Seven checks inside the replay share poses and lights, six with different coverage. The replay seeks the original file, changes camera, then continues. No tap replay. The injected stream passed 14 checks alongside independent local replay.

## Playback and load

Visible, muted 62 s runs of the final build, 2× backing scale, resolutions are drawable pixels. Times below are p50 / p95 / p99 in ms. The camera is automatic in a normal concert window, not a native full-screen Space. CPU is process time divided by elapsed time, **as a percentage of one core**.

| View | Present interval | Schedule | CPU encode | GPU | CPU | Peak RSS |
| --- | --- | --- | --- | --- | ---: | ---: |
| [1664×1000](../Evidence/Retina/concert.log) | 16.67 / 16.67 / 33.33 | .027 / .054 / .079 | .360 / .725 / .982 | 12.61 / 18.24 / 24.30 | 6.74% | 93.7 MiB |
| [820×516](../Evidence/Retina/companion.log) | 33.33 / 50.00 / 66.67 | .045 / .097 / .153 | .410 / .869 / 1.15 | 8.41 / 12.83 / 15.29 | 4.64% | 90.0 MiB |

The window produced 3,637/1,856 valid presentations, including startup; 3,607/1,825 valid song ticks fed the contact check. Median draw-start → display was **73.97/40.62 ms**. Local lookahead compensates for most of it; a live source cannot. With a [manual +80 ms lead](../Evidence/Retina/advance.log) mean signed bias shifted by −78.66 ms. Earlier 1× [concert](../Evidence/concert.log) and [companion](../Evidence/companion.log) runs had 25/41.67 ms p95 presentation intervals. Their [reconstruction](../Evidence/presentation.json) uses the final stick paths on cadence recorded before that refinement. An [occluded run](../Evidence/Retina/background.log) produced no valid presentation callbacks; do not substitute draw rate.

**Injected stream:** [6,832 synthetic packets](../Evidence/stream.json), 128–960 frames, 1–9 ms virtual delivery jitter. Four injected drops, two resets, stale-input fade, max retained 5.989 s. Timestamp error p95 2.575 ms [before](../Evidence/Iterations/stream-before.json) → 0.019 ms after counting samples rather than complete hops. Virtual analysis lag p95 25.10 ms; worker processing/publication p95 .060 ms. Not HAL latency. [Sanitizer tests](../Evidence/capture.log) forced 3,072 overflow drops and 256 source switches. **Actual capture drops and audio-device underruns were not measured.**

**Soak:** [1,811.30 s](../Evidence/soak.log) muted local sources only, 87,039 draws, 24 playlist loads, five later reprises and 67 checks with zero failures. 10.87% of one CPU, peak/final 92.6/60.9 MiB RSS, zero renderer slot misses, max retained timeline 78.969 s. Analysis ahead 2.366–17.928 s (rewinding increases it). Occluded, no valid presentations. This preceded final live-clock, boot, stick and fallback-timer changes. [A no-display stall](../Evidence/display-asleep.log) led to a playback timer independent of drawing; [retest](../Evidence/no-draws.log) advanced 15.61 s with zero draws. The shorter ZIP test used the final build.

## Reproduce

Run from the project root. Only Apple's command line tools are needed to build the app. Optional generators and inspection scripts were tested with Python 3.13.9, NumPy 2.3.2, SciPy 1.16.1 and Pillow 11.3.0. Commands writing into `Evidence/` replace the corresponding results; timing varies with load and monitor.

```sh
scripts/build
python3 Tools/Music/render.py
python3 Tools/Music/verify.py --release Resources/Soundcheck.wav
python3 Tools/Music/nocturne.py
cmp .work/music/AfterRain.wav Resources/AfterRain.wav
CAPTURE_SANITIZERS=1 scripts/check-capture
scripts/check-analysis
scripts/check-analysis --director
scripts/check-stage
scripts/check-presentation
scripts/soak 1810
```

`check-presentation` needs an awake, unobstructed screen and records to the top-level evidence paths; `Retina/` preserves a second run. Both window tests use muted local playback. `scripts/check-stage --pilot` runs the smaller reference set in `.work/`. No automatic test requests capture access. [Manual acceptance](capture.md#evidence-and-remaining-check) is separate.

## Workshop

With Blender 4.5.17 LTS (`2f5ec98689b8`) installed, set `BLENDER` to its executable if not in `/Applications/Blender.app/Contents/MacOS/Blender`. No Blender install is needed to play.

```sh
scripts/sculpt
scripts/sculpt --tableau --render
scripts/build
scripts/film
```

`sculpt` writes 21 original parts into `Resources/Workshop.enc` and the editable `.work/Workshop.blend`. `--tableau` takes the Swift triangles and transforms at 8.404 s back to Blender, producing `.work/ENCORE.blend`, [clearance results](../Evidence/geometry.json) and, with `--render`, `.work/Tableau.png`. The [Cycles still](../Evidence/Still/Blender.jpg) uses studio lighting and approximate materials. It is an editable freeze, not the app's rig or a substitute for Metal footage.

`film` pipes offline BGRA frames to FFmpeg (tested with 9.0 via `imageio-ffmpeg` 0.8.2, or set `FFMPEG` to an executable with libx264 and AAC). For a single take use `scripts/film showcase`, `tracking`, `rooftop` or `study`. The quarter-speed study samples 31–34 s at 120 Hz and plays at 30. All four outputs were decoded and sampled after the final rig change.

```sh
dist/ENCORE.app/Contents/MacOS/Encore --render .work/study --times 8.404,20.99,33.44,34.03,36.82 --trace .work/cues.csv
dist/ENCORE.app/Contents/MacOS/Encore --bench 240 --from 35 --to 44 --width 1664 --height 1000 --crowd 2
```

The offline lab accepts `--file`, `--nocturne`, `--shot side`, `--contacts`, `--companion`, `--transparent`, `--reduced`, `--gentle` and `--options` (bitmask in menu order, 111 standard, 127 with tracking). It analyzes up to 180 seconds by default; `--limit` raises that to at most 480. `--causal` selects the live planner but preloads frames, so use the packet studies, **not** an offline render, for causality claims.
