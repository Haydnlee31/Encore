# ENCORE audio analysis

**Verified offline:** streaming and packet independence, silence recovery, steady pulse on the specified fixtures, and the director's singing control on the demo and isolated guitar. **Partial:** mixed drum transcription, pitch and performer inference. **Not measured here:** live capture, real commercial recordings, rendered contact, device buffering, Bluetooth or display sync. These are causal PCM tests run faster than playback, not a listening or animation test.

## Reproduce

Run from the repository root on macOS with Apple Swift. No microphone, audio device, network, downloaded model or third-party Swift package is required.

```sh
scripts/check-analysis
scripts/check-analysis --director
```

The first script builds with `swiftc -swift-version 5 -O Sources/Analysis/*.swift Tests/Analysis/*.swift -o .work/analysis/check`. It writes [analysis.json](../Evidence/analysis.json) and a [Soundcheck trace](../Evidence/analysis-soundcheck.csv). The second also compiles the app's performance and stage sources and writes [analysis-director.json](../Evidence/analysis-director.json). Both exit nonzero on their regression checks. The trace samples roughly every 50 ms and on every emission; `voice@seconds` records the estimated onset, not the row's emission time. Empty `failedChecks` does not mean perfect detection. A missing measurement is `null` or omitted.

For the reported **labeled** demo and stem results, first run `python3 Tools/Music/render.py` as described in [music.md](music.md). The optional generator has its own dependencies. Without it, the bundled WAV is still analyzed, but no reference scores are invented. The benchmark finishes processing mono PCM before opening the event log, and only uses labels when the generated WAV matches the bundle byte for byte. `--reference=/path/to/render` overrides `.work/music` for the analyzer run. `--reference-only` and `--demo-only` write trial results to `.work/analysis` instead of replacing the main evidence.

## Streaming contract

- Use one `MusicAnalyzer(sampleRate:)` per contiguous mono stream on a serial worker, not the audio callback. A seek, gap or sample-rate change needs a new instance and a fresh time origin. `process(_:)` accepts arbitrary `[Float]` chunks. Incomplete hops carry into the next call. Feed silence for tail analysis if the clock continues after playback.
- `AudioFeatures.time` is the exclusive end of the analyzed samples in seconds, measured from the first sample. A hop is the nearest whole sample to 5 ms (221 samples at 44.1 kHz). Each `DrumHit` appears **once**, when confirmed. Its earlier `time` estimates the onset. Other voices can be confirmed out of onset order. There is no future PCM or file metadata in the detector.
- A 15 Hz DC blocker, 4-hop linear RMS, silence hysteresis and relative meters with a 3.5 s decaying peak track level. The mirrored ring feeds Accelerate Hann FFTs. At 48 kHz the quick transform uses 1,024 samples, zero-padded to 2,048; a 4,096-sample pitch transform runs every fourth active hop. Band energies, positive spectral changes and noise spread drive independent pending attacks. Typical decisions require at least 24 ms for snares, 40 ms for low drums and 52 ms for metal. A raw 20 ms peak envelope distinguishes decaying sine bursts from steady tones when a single spectral window covers less than a cycle.
- The pulse tracker retains at most 128 weighted accents, fits a phase histogram and locally refines tempo over 51–205 BPM candidates. A 3.8 s window can supersede the 9 s fit. Weak flux-only patterns need more corroboration. Phase wraps at 1, with 0 on the beat. `alternateBPM` and `tempoAmbiguity` expose competing octaves. Brief gaps allow coasting; honor `isSilent` to suppress gestures. Unsupported pulse estimates decay to zero. This tracks a pulse, not barlines or time signatures.
- `bass`, `guitar`, `keys` and `vocal` are overlapping activity scores, **not** separated stems or calibrated probabilities. The slow path follows a bass line and up to five upper harmonic tracks using persistence, spectral shape, vibrato and vowel-like peaks. `bassHz` and `pitchHz` are estimates, not polyphonic note transcription. `pitchConfidence` accompanies the selected lead or bass fallback. Use the sample clock, not arrival wall time, when lining these up with motion.

## Validation design

The tuning seed is `0xDEC1B3`. The first withheld run (`0xAF13D8`) exposed one false kick on an abrupt 37 Hz sine. [First withheld result](../Evidence/analysis-first-withheld.json) preserves that failure. After fixing it, the same seed became a regression set. **Audit `0xC48713`** ran after the correction, without further detector tuning. It uses another seed and a semitone shift on the accompaniment, contours, solos and sub controls. Both variations change sample rates, timing jitter, syncopation, double-kick and flam spacing, rolls, tom spacing and stops. They share the synthesis engine; independent seeds are not independent recordings.

**Streaming:** 3,000 frames encoded identically from a single block and irregular 1–8,192 sample packets. Empty and nonfinite input, a silent tail and nine rates from 8 to 192 kHz passed the timing/finite-value checks. A level-step probe opened at 5 ms and closed 80 ms after the low-level tail. Following a 20 dB cut, relative loudness recovered from 0.282 at 0.8 s to 0.628 at 6.8 s.

### Rhythm

At each reference beat after the first, score the last frame no later than that beat. Correct means confidence ≥0.5 and tempo within 4% of the preceding interval. Lock is the first beat of three consecutive correct observations, measured from the first grid beat. Phase statistics start at the third confirming beat, project the causal estimate to the grid instant and include subsequent confident errors. Values below are **audit** median/p95 absolute wrapped phase errors, not hit delivery latencies.

| Fixture | Lock (s) | Correct / evaluated | Phase (ms) |
|---|---:|---:|---:|
| 60 BPM, 44.1 kHz | 4.000 | 18/21 | 2.47 / 5.51 |
| 90 BPM, 48 kHz | 2.667 | 28/31 | 1.71 / 5.41 |
| 120 BPM, 32 kHz | 1.500 | 40/42 | 2.35 / 5.72 |
| 150 BPM, 96 kHz | 3.200 | 45/52 | 2.32 / 6.11 |
| 180 BPM, 44.1 kHz | 1.333 | 60/63 | 1.52 / 4.03 |
| Swing, 96 BPM | 2.500 | 30/33 | 2.65 / 5.71 |
| Drift, 103 BPM + 1.48 BPM/s | 2.289 | 38/41 | 15.37 / 24.48 |
| Offbeat accents, 134 BPM | 1.791 | 44/47 | 1.92 / 3.55 |
| Four to three beats/bar, 119 BPM | 1.513 | 39/41 | 2.61 / 5.03 |
| After 90 → 151 BPM | 2.384 | 22/27 | 2.71 / 6.80 |
| After seek to 7.276 s | 2.000 | 24/27 | 2.33 / 3.78 |
| After 5 s drum mute over held chord | 1.500 | 7/9 | 1.61 / 1.61 |

There were no confident half/double errors in these rows or their two other seeds. The intentionally ambiguous counterexample matters: identical evenly spaced bursts scored at 120 and 60 BPM favor 120. Against the 60 grid, all 10 confident audit estimates are double tempo; 9 offer the slower alternate. The irregular piano, speech-like, white-noise, silence and sustained-sub controls showed zero detected drums and zero confident-beat fraction. Regular piano alone locked in 3 s.

### Drums

Match identical voices one-to-one by smallest absolute error within ±45 ms. Wrong labels produce both a miss and an extra. Mid and low reference toms share `tomLow`; the continuous swell is not a crash strike. The simple comparison picks one kick, snare or hat by greatest rising normalized band at flux ≥0.16 with an 80 ms refractory period. It cannot label toms or simultaneous hits. These are detected events only; predictions do not count.

| Input | Matched / truth | Extra | Precision / recall | Simple P / R |
|---|---:|---:|---:|---:|
| Reference mixed grooves | 823/884 | 32 | .963 / .931 | .263 / .397 |
| Withheld rerun, mixed | 863/1,139 | 74 | .921 / .758 | .285 / .367 |
| Audit mixed | 848/1,136 | 74 | .920 / .746 | .294 / .361 |
| Audit drum challenges | 455/483 | 8 | .983 / .942 | .223 / .215 |
| Audit masked fills | 58/136 | 26 | .690 / .426 | .027 / .037 |
| Bundled Soundcheck | 344/417 | 24 | .935 / .825 | .229 / .314 |

Audit challenges included 52/54 double kicks, 59/60 flam notes, 150/160 roll notes, 76/82 alternating toms, 49/58 stop-pattern hits and no new hits inside the two long pauses. Separate click-free sine bursts scored 23/23. Across 31–82 Hz, eight start phases and four rates, a [pre-fix sweep](../Evidence/analysis-oscillators-before.json) found 828/1,664 sustained tones with false hits and 249/1,664 bursts without exactly one kick. The corrected sweep had zero of either. This does not eliminate errors on plucked bass: the demo's isolated bass stem produced 18 false kicks.

**Biggest miss:** dense guitar, bass and overlapping cymbals mask quieter fills. Audit masked toms scored only 5/57. In the ordinary audit grooves closed-hat recall was .651 and open-hat precision .441. Per-voice breakdowns and signed errors are in the JSON. Do not extrapolate isolated-kit scores to mastered music.

**Soundcheck:** 61 s stereo downmixed to mono, exact [release](music.md) hash. Pulse lock took 6 s from the first grid beat, with 84/96 correct, no octave errors and 4.57/13.47 ms phase error. Matches: kick 91/101, snare 80/92, closed hat 120/162, open hat 32/33, crash 11/13 and toms 10/16. Isolated drums scored 368/417; subtracting the drum stem left four false hits and no stable lock. Reference stems are rounded PCM, so subtraction can leave small residues.

| Soundcheck timing vs. excitation | Median absolute | p95 absolute | Signed mean |
|---|---:|---:|---:|
| Retrospective onset label | 3.37 ms | 9.72 ms | +3.23 ms |
| Analysis hop confirming the hit | 49.77 ms | 59.12 ms | +46.76 ms |
| End of containing 512-sample packet | 55.40 ms | 66.49 ms | +52.47 ms |

These are sample-time differences for 344 matches. The packet row models availability before compute, scheduling and presentation. It does not assume the player or capture uses 512-sample packets.

### Parts and director

Scores use activity ≥.35 after the first 180 ms of each segment. The audit switched equal-RMS leads every 2.8 s, bass → keys → guitar → synthetic vowel → guitar. First crossings were 100/80/80/320/80 ms. Correct dominant fractions were 1/1/1/.939/1 versus .996/0/.781/0/.781 using the band's simple level mapping. In four normalized chord mixes with one instrument removed, absent-role activity was zero for bass, keys and vocal, but **31.2% for guitar**. On eight clean notes per role, all audit notes had an estimate within 50 cents, with median acquisition of 106/67/67/84 ms for bass/guitar/keys/vowel. The score excludes the first 180 and last 50 ms per note for frame accuracy; missing estimates count against it. This tests synthetic contours and bends, not real sung pitch or fret selection.

The separate [director run](../Evidence/analysis-director.json) compares the same frames with and without the Parts experiment. The singing control stayed at zero for the bundled mix, isolated drums, bass, keys and guitar, and the synthetic guitar bend. The synthetic sung melody exceeded .08 on 1,010/1,277 frames. With guitar removed, the director's guitar step exceeded .5 on 0% of frames vs 66.3% without Parts. An [earlier gate](../Evidence/Iterations/parts-before.json) gave 24.9% false forward frames on isolated keys and 82.1% on synthetic speech; the stricter gate reduced both to zero **at a cost**. It stepped forward on just 6% of the isolated guitar stem, versus 82.6% of a clean guitar melody and 64.3% of the bend. The raw classifier briefly mistook speech-like segments for singing; the director's filtered voice stayed zero. These are control values, not rendered pixels, and neither the speech nor the singing is a human recording.

### Cost and history

Apple M3, macOS 27.2.1 (26B131), Apple Swift 6.4.2 in Swift 5 mode, `-O`, arm64. On 1,522.616 s of synthetic PCM, 139,201 calls measured **0.015/0.025/0.114 ms** p50/p95/p99, 635× playback throughput. Process CPU including chunk copies and frame collection was 2.42 s, equivalent to 0.159% of one core at playback speed. This excludes synthesis, scoring, the separate oscillator sweep, app and renderer. On 5 ms audit swap packets, median calls cost 4.88 µs with fast analysis alone and 9.63 µs with the tonal update. These short-run costs vary with machine load; they are not a real-time deadline guarantee.

[Initial report](../Evidence/analysis-before.json) and [initial trace](../Evidence/analysis-before-soundcheck.csv) retain the earlier demo mix and the original poor kick-only (1/23) and tom (4/71) results. The [original detector rerun on the final mix](../Evidence/analysis-original-mix.json) matched 197/417 with 179 extras and failed to lock. Refinement separated pending bands, added low pitch and decay evidence, suppressed false snares on pitched attacks, and weighted recent pulse support. Historical snapshots are not regenerated by the current binary; the simple baseline is recomputed each run.
