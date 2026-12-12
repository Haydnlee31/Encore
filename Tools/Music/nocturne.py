"""After Rain. A rubato waltz for tines, bowed glass and damped strings."""

import argparse
import json
from pathlib import Path

import numpy as np

from players import TAU, fade, filter_audio, keys, pan, seconds, tune
from render import ROOT, impulse, reflections, save_pcm
from score import RATE, Strike


BARS = (
    (71, 51, (58, 62, 67), ((1, 74), (1.63, 77), (2, 79))),
    (73, 50, (58, 65, 68), ((.17, 77), (1.5, 74), (2.03, 72))),
    (76, 48, (55, 63, 67), ((0, 70), (1.66, 72), (2, 75), (2.5, 79))),
    (68, 46, (55, 62, 65), ((.06, 77), (1.06, 74), (2.13, 70))),
    (75, 44, (51, 60, 67), ((0, 72), (1, 75), (1.52, 79), (2.1, 82))),
    (78, 43, (50, 58, 65), ((.02, 81), (.51, 79), (1.08, 77), (2, 74))),
    (76, 41, (48, 56, 63), ((0, 72), (.52, 75), (1, 79), (1.65, 82), (2.03, 87))),
    (68, 46, (53, 60, 65, 68), ((.04, 86), (.94, 82), (1.5, 80), (2.09, 77))),
    (74, 51, (58, 62, 67), ((.08, 79), (1, 74), (1.65, 77), (2.13, 79))),
    (72, 48, (55, 63, 70), ((.07, 77), (1.11, 75), (2, 72))),
    (73, 44, (51, 60, 67), ((0, 70), (.55, 72), (1.09, 75), (2, 79))),
    (65, 46, (53, 60, 65, 68), ((.04, 77), (1.15, 74), (2.01, 70))),
    (58, 39, (46, 55, 62, 67), ((.1, 63), (.39, 70), (.88, 75), (1.71, 82))),
)


def glass(note, duration, random):
    time = seconds(duration + 2.6)
    pitch = tune(note)
    position = random.uniform(-.41, .41)
    stereo = np.zeros((len(time), 2), dtype=np.float32)
    for deviation in (-.004, .002):
        phase = TAU * pitch * (1 + deviation) * time
        phase += .073 * np.sin(TAU * 4.042 * time + random.random())
        tone = np.sin(phase) + .094 * np.sin(phase * 2.003) + .031 * np.sin(phase * 4.001)
        tone *= fade(time, .61, duration, .38) ** 2
        stereo += pan(tone, position)
        position *= -1
    return .035 * stereo


def compose(destination):
    random = np.random.default_rng(9193)
    mix = np.zeros((46 * RATE, 2), dtype=np.float32)
    ledger = []
    start = 1.12
    for index, (tempo, root, voicing, melody) in enumerate(BARS):
        period = 60 / tempo
        dynamic = (.65, .61, .66, .50, .72, .76, .86, .71, .76, .62, .6, .5, .39)[index]

        def play(notes, offset, beats, intensity, bowed=False):
            position = start + offset * period
            duration = beats * period
            velocity = intensity * dynamic
            first = round(position * RATE)
            event = Strike(first, position, 'keys', 'keys', 'tine', velocity, duration, notes)
            if bowed:
                sound = glass(notes[0], duration, random) * velocity
            else:
                sound = keys(event, random)
            mix[first:first+len(sound)] += sound
            ledger.append(dict(time=position, notes=notes, velocity=velocity, duration=duration,
                               articulation='glass' if bowed else 'tine'))

        play((root,), 0, 2.87, .84)
        play(voicing, .19 if index == 12 else .38, 3.67 if index == 12 else 2.49, .81)
        for note_index, (offset, note) in enumerate(melody):
            next_note = melody[note_index+1][0] if note_index+1 < len(melody) else 3.03
            play((note,), offset, next_note-offset+.17, random.uniform(.68, 1.07))
        if 3 < index < 10 or index == 12:
            play((voicing[-1],), .08, 2.84, .74, True)
            play((voicing[1],), .33, 2.39, .49, True)
        start += period * 3
    mix = filter_audio(mix, 42, 8120)
    reflections(mix, impulse(random, 2.26), .27)
    reflections(mix, impulse(random, 3.78), .264)
    mix = filter_audio(mix, 34, 7560)
    mix *= .67 / np.abs(mix).max()
    mix[39*RATE:] = 0
    save_pcm(destination, mix)
    (ROOT / '.work/music').mkdir(exist_ok=True, parents=True)
    (ROOT / '.work/music/nocturne.json').write_text(json.dumps(ledger, indent=2)+'\n')
    print(f'After Rain: {len(ledger)} gestures, last bar ends {start:.2f}s · {destination}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--release', type=Path, default=ROOT / '.work/music/AfterRain.wav')
    compose(parser.parse_args().release)
