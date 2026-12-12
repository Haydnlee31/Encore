"""Build the stereo release and offline-only reference files for Last Light."""

import argparse
from dataclasses import asdict
import json
from pathlib import Path
import wave

import numpy as np
from scipy import ndimage, signal

from players import PLAYERS, filter_audio, seconds
from score import KIT, RATE, SECTIONS, STEMS, Score


ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SEED = 38571
TRIM = {"kick": .745, "snare": .87, "tom": .86, "openHat": .79, "crash": .84, "swell": .8}


def impulse(random, life):
    time = seconds(life)
    tail = random.standard_normal((len(time), 2), dtype=np.float32)
    tail *= (np.minimum(1, np.maximum(time - .018, 0) / .027) * np.exp(-6.9 * time / life))[:, None]
    tail /= np.sqrt(np.sum(tail ** 2, axis=0))
    for channel in range(2):
        for index, delay in enumerate((.011, .017, .025, .033, .045, .056, .069)):
            frame = round(RATE * (delay + random.uniform(-.002, .002)))
            tail[frame, channel] += (-1) ** (index + channel) * .56 * .86 ** index
    return filter_audio(tail, 210, 6160)


def reflections(dry, room, level):
    feed = .7 * dry + .3 * dry[:, ::-1]
    wet = signal.oaconvolve(feed, room, axes=0)[:len(dry)]
    dry += level * wet


def throw(waveform, start, sound, step):
    echo = filter_audio(sound, 392, 4170)
    for index, position in enumerate(((-.66, .17), (.73, .096), (-.33, .052)), 1):
        point = start + round(RATE * index * step * 3)
        side, gain = position
        waveform[point:point + len(echo)] += echo * [gain * (1 - side), gain * (1 + side)]


def perform(score, seed, muted):
    stems = {part: np.zeros((score.length, 2), dtype=np.float32) for part in STEMS}
    random = np.random.default_rng(seed)
    duck = np.ones(score.length, dtype=np.float32)
    dips = .42 * np.exp(-seconds(.28) / .066)
    for event in score.events:
        sound = PLAYERS[event.instrument](event, random)
        if event.instrument in muted and event.stem == "drums":
            continue
        first = event.sample
        stem = stems[event.stem]
        stem[first:first + len(sound)] += sound * TRIM.get(event.instrument, 1)
        if event.instrument == "kick":
            duck[first:first + len(dips)] *= 1 - dips * event.velocity
        if event.stem == "guitar" and event.articulation in ("lead", "bend", "lick", "slide"):
            throw(stem, first, sound, score.step)
    stems["bass"] *= duck[:, None]
    stems["keys"] = filter_audio(stems["keys"], low=45)
    stems["drums"] = filter_audio(stems["drums"], low=18)
    room = impulse(random, 1.05)
    hall = impulse(random, 2.13)
    for name, level in zip(STEMS, (.26, .056, .197, .12)):
        reflections(stems[name], room, level)
    reflections(stems["keys"], hall, .23)
    reflections(stems["guitar"], hall, .148)
    return stems


def faders(score):
    moves = ((0, .345), (1, .38), (2, .475), (5.5, .489), (6, .444), (7, .47),
             (8, .534), (9.6, .578), (10, .425), (11, .456), (12, .442), (13, .472),
             (14, .523), (15, .564), (15.87, .62), (15.95, .151), (15.999, 1.04), (20, 1.045),
             (23.99, 1.08), (24.16, .948), (24.68, .393), (25.8, .373))
    curve = np.interp(np.arange(score.length), [score.frame(bar) for bar, _ in moves],
                      [level for _, level in moves]).astype(np.float32)
    curve[:score.frame(0)] = 0
    stop = score.frame(SECTIONS["fakeRest"])
    brake = round(RATE * .063)
    curve[stop - brake:stop] *= np.cos(np.linspace(0, np.pi / 2, brake)) ** 2
    curve[stop:score.frame(10)] = 0
    stop = score.frame(SECTIONS["silence"])
    ring = round(RATE * .71)
    curve[stop - ring:stop] *= np.cos(np.linspace(0, np.pi / 2, ring)) ** 2
    curve[stop:] = 0
    return curve[:, None]


def master(score, stems, muted):
    gain = faders(score)
    summed = sum(stems.values())
    magnitude = sum(np.abs(stem) for stem in stems.values())
    worst_subset = .5 * (np.abs(summed) + magnitude).max(axis=1)
    drive = np.maximum(np.abs(summed).max(axis=1) * gain[:, 0] / 1.68, 1e-6)
    glue = .806 * gain[:, 0] * np.tanh(drive) / drive
    ceiling = ndimage.maximum_filter1d(worst_subset * glue, 529)
    ceiling = ndimage.uniform_filter1d(ceiling, 219)
    level = (glue / np.maximum(1, ceiling / .824))[:, None]
    for name, stem in stems.items():
        stem *= 0 if name in muted else level
    return sum(stems.values())


def save_pcm(destination, stereo):
    if not np.isfinite(stereo).all() or np.abs(stereo).max() >= 1:
        raise ValueError(f"Invalid PCM in {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(destination), 'wb') as output:
        output.setparams((2, 2, RATE, 0, 'NONE', 'not compressed'))
        output.writeframes(np.rint(stereo * 32767).astype('<i2').tobytes())


def render(tempo, seed, muted, directory, release):
    score = Score(tempo, seed)
    stems = perform(score, seed, muted)
    mix = master(score, stems, muted)
    save_pcm(directory / 'Soundcheck.wav', mix)
    if release:
        save_pcm(release, mix)
    for name, stem in stems.items():
        save_pcm(directory / f'{name}.wav', stem)
    reference = {
        'title': 'Last Light', 'sampleRate': RATE, 'totalFrames': score.length,
        'bpm': tempo, 'seed': seed, 'muted': sorted(muted), 'sections': score.sections,
        'beats': [round(score.frame(beat / 4) / RATE, 7) for beat in range(97)],
        'events': [asdict(event) for event in score.events if {event.stem, event.instrument}.isdisjoint(muted)],
    }
    (directory / 'events.json').write_text(json.dumps(reference, indent=2) + '\n', encoding='utf-8')
    print(f"{len(mix) / RATE:.3f}s, {len(reference['events'])} events, {directory}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tempo', '--bpm', type=float, default=120, help='Quarter notes per minute, 60–180')
    parser.add_argument('--seed', type=int, default=DEFAULT_SEED)
    parser.add_argument('--mute', action='append', choices=(*STEMS, *KIT), default=[], help='Repeat for each mute')
    parser.add_argument('--out', type=Path, default=ROOT / '.work/music', help='Offline mix, stems and event log')
    parser.add_argument('--release', type=Path, help='Also write only the stereo mix here')
    args = parser.parse_args()
    if not 60 <= args.tempo <= 180 or args.seed < 0:
        parser.error('Use 60–180 BPM and a nonnegative seed')
    if args.out.resolve().is_relative_to(ROOT / 'Resources'):
        parser.error('Keep the reference directory outside Resources. Use --release for the WAV alone.')
    render(args.tempo, args.seed, set(args.mute), args.out, args.release)


if __name__ == '__main__':
    main()
