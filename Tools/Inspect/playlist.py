"""Make a reproducible local-only endurance playlist from the two demo recordings."""

from pathlib import Path
import random
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly


def prepare(folder):
    root = Path(__file__).resolve().parents[2] / 'Resources'
    folder.mkdir(parents=True, exist_ok=True)
    randomizer = random.Random(49187)
    tracks = []
    for name in ['Soundcheck', 'AfterRain']:
        sample_rate, data = wavfile.read(root / (name + '.wav'))
        assert sample_rate == 44100
        tracks.append(data)
    band, rain = tracks
    offset = randomizer.randrange(sample_rate * 12, sample_rate * 28)
    jump = band[offset:offset + 24 * sample_rate].mean(axis=1)
    mono = resample_poly(jump, 160, 147)
    wavfile.write(folder / 'jump.wav', 48000, mono.round().clip(-32768, 32767).astype('<i2'))
    randomizer.shuffle(tracks)
    medley = np.concatenate([*tracks, rain, band])
    wavfile.write(folder / 'set.wav', sample_rate, medley)
    print(f'Jump: +{offset / sample_rate:.5f}s, mono 48 kHz · medley: {len(medley) / sample_rate:.1f}s, stereo 44.1 kHz')


if __name__ == '__main__':
    prepare(Path(sys.argv[1]))
