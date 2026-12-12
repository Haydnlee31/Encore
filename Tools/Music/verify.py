"""Check a rendered mix and its offline references without starting an audio device."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
import wave

import numpy as np
from scipy import fft, ndimage, signal

from score import RATE, STEMS


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_pcm(path, length):
    with path.open('rb') as source:
        header = source.read(44)
    require(header[12:16] == b'fmt ' and header[36:40] == b'data', f'{path}: unexpected WAV chunks')
    require(path.stat().st_size == 44 + 4 * length, f'{path}: wrong length or extra metadata')
    with wave.open(str(path), 'rb') as source:
        require(source.getparams()[:5] == (2, 2, RATE, length, 'NONE'), f'{path}: wrong audio format')
        return np.frombuffer(source.readframes(length), dtype='<i2').reshape(-1, 2)


def db(value):
    return round(float(20 * np.log10(value)), 3) if value > 0 else None


def attack_times(mono):
    width, stride = 882, 110
    windows = np.lib.stride_tricks.sliding_window_view(mono, width)[::stride]
    tapered = windows * np.hanning(width).astype(np.float32)
    spectrum = np.sqrt(np.abs(fft.rfft(tapered, axis=1)[:, :255]))
    flux = np.maximum(0, spectrum[2:] - spectrum[:-2]).mean(axis=1)
    threshold = ndimage.median_filter(flux, size=161) * 2.1 + .006
    peaks = signal.find_peaks(flux, height=threshold, distance=round(.055 * RATE / stride))[0]
    return ((peaks + 1) * stride + width / 2) / RATE


def attack_probe(mix, events):
    targets = []
    for event in events:
        if event['instrument'] in ('kick', 'snare') and (not targets or event['time'] - targets[-1] > .023):
            targets.append(event['time'])
    if not targets:
        return None
    candidates = attack_times(mix.mean(axis=1))
    differences = []
    for target in targets:
        if not candidates.size:
            break
        nearest = np.argmin(abs(candidates - target))
        if abs(candidates[nearest] - target) <= .05:
            differences.append(1000 * abs(candidates[nearest] - target))
            candidates = np.delete(candidates, nearest)
    return {'kickSnareGroups': len(targets), 'nearbyFluxPeaks': len(differences),
            'absoluteMsP50P95': np.round(np.percentile(differences, (50, 95)), 3).tolist() if differences else None}


def verify(directory, release):
    info = json.loads((directory / 'events.json').read_text(encoding='utf-8'))
    length = info['totalFrames']
    events = info['events']
    cuts = {name: round(seconds * RATE) for name, seconds in info['sections'].items()}
    muted = set(info['muted'])
    require(info['sampleRate'] == RATE, 'Incorrect reference rate')
    require(length - cuts['silence'] >= RATE * 6, 'Not enough silence at the end')
    require(all(0 <= event['sample'] < length and event['sample'] == round(event['time'] * RATE)
                for event in events), 'Incorrect event timestamp')
    require(all({event['instrument'], event['stem']}.isdisjoint(muted) for event in events), 'Muted reference')
    require(all(first['sample'] <= second['sample'] for first, second in zip(events, events[1:])), 'Unsorted events')
    require(np.max(abs(np.diff(info['beats']) - 60 / info['bpm'])) < 1.1 / RATE, 'Beat grid drift')
    destination = directory / 'Soundcheck.wav'
    if release:
        require(release.read_bytes() == destination.read_bytes(), 'Release audio differs from the reference')
        require(not muted and release.stat().st_size < 13_000_000, 'Invalid release size or mutes')
    pcm = read_pcm(destination, length)
    residual = pcm.astype(np.int32)
    for stem in STEMS:
        audio = read_pcm(directory / f'{stem}.wav', length)
        residual -= audio
        expected = [event for event in events if event['stem'] == stem]
        if not expected:
            require(not audio.any(), f'Unexpected signal in {stem}')
        else:
            first = np.flatnonzero(audio.any(axis=1))
            require(first.size and 0 <= first[0] - expected[0]['sample'] < .04 * RATE,
                    f'{stem} start does not match the reference')
        require(not audio[:cuts['firstNote']].any() and not audio[cuts['silence']:].any(), f'{stem} leaked into silence')
        require(not audio[cuts['fakeRest']:cuts['grooveAgain']].any(), f'{stem} leaked into the rest')
    error = int(np.max(abs(residual)))
    require(error <= 2, 'Stem sum differs by more than two 16-bit counts')
    mix = pcm.astype(np.float32) / 32768
    offset = np.max(abs(mix.mean(axis=0, dtype=np.float64)))
    require(offset < .001, 'Excessive DC offset')
    true_peak = max(abs(signal.resample_poly(channel, 4, 1)).max() for channel in mix.T)
    require(true_peak < 1, 'Oversampled peak clips')
    active = np.flatnonzero(pcm.any(axis=1))
    if release:
        require(active.size and abs(active[0] / RATE - 1.4) < .005, 'Wrong release start')
        require(not pcm[cuts['fakeRest']:cuts['grooveAgain']].any(), 'Fake break not silent')
        require(not pcm[cuts['silence']:].any(), 'Trailing signal')
    sections = {}
    for start, stop in (('firstNote', 'groove'), ('groove', 'firstBuild'), ('firstBuild', 'fakeRest'),
                        ('grooveAgain', 'secondBuild'), ('secondBuild', 'chorus'), ('chorus', 'lastHit'),
                        ('lastHit', 'silence')):
        excerpt = mix[cuts[start]:cuts[stop]]
        count = sum(cuts[start] - .012 * RATE <= event['sample'] < cuts[stop] - .012 * RATE
                    and event['instrument'] != 'swell' for event in events)
        sections[start] = {'rmsDBFS': db(np.mean(excerpt ** 2) ** .5), 'eventsPerSecond': round(count * RATE / len(excerpt), 3)}
        if start in ('firstBuild', 'secondBuild'):
            measure = 240 * RATE / info['bpm']
            bars = [excerpt[round(bar * measure):round((bar + 1) * measure)] for bar in range(4)]
            sections[start]['barRmsDBFS'] = [db(np.mean(block ** 2) ** .5) for block in bars]
    if release:
        for build in ('firstBuild', 'secondBuild'):
            levels = sections[build]['barRmsDBFS']
            require(all(later > earlier for earlier, later in zip(levels, levels[1:])), f'{build} stopped rising')
        require(sections['chorus']['rmsDBFS'] > sections['groove']['rmsDBFS'] + 6, 'Insufficient chorus contrast')
        require(sections['chorus']['eventsPerSecond'] > sections['groove']['eventsPerSecond'] * 1.8, 'Sparse chorus')
        require(sections['grooveAgain']['rmsDBFS'] <= sections['groove']['rmsDBFS'] + 1, 'False return too loud')
    return {'sha256': sha256(destination.read_bytes()).hexdigest(), 'duration': length / RATE,
            'firstLastSeconds': (active[[0, -1]] / RATE).round(6).tolist() if active.size else [],
            'samplePeakDBFS': db(abs(mix).max()), 'fourTimesPeakDBFS': db(true_peak),
            'maximumStemErrorLSB': error, 'maximumChannelDC': round(float(offset), 7),
            'events': len(events), 'sections': sections,
            'mixedOnsetProbe': attack_probe(mix, events)}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', nargs='?', type=Path, default=Path(__file__).resolve().parents[2] / '.work/music')
    parser.add_argument('--release', type=Path, help='Require an identical, marker-free release with full dynamics')
    args = parser.parse_args()
    print(json.dumps(verify(args.directory, args.release), indent=2))
