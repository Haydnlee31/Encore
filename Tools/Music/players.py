"""Offline instruments. All excitations are mathematical or seeded noise."""

from functools import lru_cache

import numpy as np
from scipy import signal

from score import RATE


TAU = 2 * np.pi


def seconds(duration):
    return np.arange(round(RATE * duration), dtype=np.float32) / RATE


def tune(note):
    return 440 * 2 ** ((note - 69) / 12)


def pan(wave, position):
    levels = np.stack((1 - position, 1 + position), axis=-1).astype(np.float32)
    return wave[:, None] * np.sqrt(levels)


def peak(wave):
    return wave / max(1e-8, np.abs(wave).max())


def fade(time, attack, hold, release):
    rise = np.minimum(time / attack, 1)
    return rise * np.exp(np.minimum(hold - time, 0) / release)


@lru_cache(maxsize=64)
def poles(low, high, order):
    if low and high:
        return signal.butter(order, (low, high), 'bandpass', fs=RATE, output='sos')
    return signal.butter(order, low or high, 'high' if low else 'low', fs=RATE, output='sos')


def filter_audio(wave, low=0, high=0, order=2):
    return signal.sosfilt(poles(low, high, order), wave, axis=0).astype(np.float32)


def color(wave, frequency, resonance, amount):
    numerator, denominator = signal.iirpeak(frequency, resonance, fs=RATE)
    return wave + amount * signal.lfilter(numerator, denominator, wave).astype(np.float32)


def noise(random, time, low, high):
    raw = random.standard_normal(len(time), dtype=np.float32)
    shaped = filter_audio(raw, low, high)
    return shaped / np.std(shaped)


def head(time, frequency, drop, decay, phase=0):
    cycles = frequency * time + drop * decay * (1 - np.exp(-time / decay))
    return np.sin(TAU * cycles + phase)


def kick(event, random):
    time = seconds(.52)
    weight = event.velocity
    note = random.uniform(50.8, 52.4)
    phase = TAU * (note * time + 1.45 * (1 - np.exp(-time / .026)) + .56 * (1 - np.exp(-time / .0026)))
    shell = np.sin(phase) * np.exp(-time / .072) + .29 * np.sin(2 * phase + .44) * np.exp(-time / .046)
    knock = head(time, 146, 203, .006, .8) * np.exp(-time / .027)
    beater = noise(random, time, 1770, 4860) * np.exp(-time / .0088)
    air = noise(random, time, 76, 330) * np.exp(-time / .038)
    wave = 1.26 * shell + .49 * knock + .43 * beater + .17 * air
    wave = np.tanh(wave * 1.32) * np.minimum(1, time / .00054)
    return pan(wave * weight, 0)


def skin(event, random):
    snare = event.instrument == "snare"
    ghost = event.articulation == "ghost"
    pitch, position = (184, -.055) if snare else {
        "high": (153, .29), "mid": (119, -.12), "low": (87, -.43),
    }[event.articulation]
    pitch *= random.uniform(.983, 1.023)
    time = seconds(.56 if snare else .9)
    decay = .056 if snare else .118
    body = head(time, pitch, pitch * .66, .012) * np.exp(-time / decay)
    for ratio, level, life in ((1.59, .43, .74), (2.13, .26, .56), (2.65, .18, .38), (3.48, .11, .32)):
        body += level * head(time, pitch * ratio, 79, .009, random.random() * 2) * np.exp(-time / (life * decay))
    click = noise(random, time, 740, 6080) * np.exp(-time / .006)
    if snare:
        wires = noise(random, time, 1040, 9460)
        wires = color(wires, 3530, 1.3, .68) * np.exp(-time / (.036 if ghost else .066))
        wires *= 1 - np.exp(-time / .0023)
        cloud = noise(random, time, 350, 1920) * np.exp(-time / .043)
        wave = (.56 if ghost else .96) * body + .46 * wires + .39 * cloud + .84 * click
        wave = filter_audio(np.tanh(wave * 1.24), low=112, high=13400)
    else:
        wave = np.tanh(1.22 * body + .47 * click + .19 * noise(random, time, 230, 2700) * np.exp(-time / .057))
    wave *= np.minimum(1, time / .00047)
    return pan(wave * event.velocity * (.75 if snare else .78), position)


def metal(event, random):
    crash = event.instrument in ('crash', 'swell')
    opened = event.instrument == 'openHat'
    swell = event.instrument == 'swell'
    length = event.duration if swell else 2.56 if crash else event.duration + .12 if opened else .24
    time = seconds(length)
    tilt = .89 if event.articulation == 'left' else 1.05
    body = noise(random, time, 2100 if crash else 5250, 15200)
    body = color(body, 5840 if crash else 9180, 2.2, .8)
    body += noise(random, time, 930, 4320) * (.55 if crash else .15)
    modes = np.zeros_like(time)
    for index in range(27 if crash else 16):
        freq = random.uniform(680 if crash else 4390, 12600) * tilt
        offset = random.uniform(0, TAU)
        phase = TAU * freq * time + offset + .95 * np.sin(TAU * random.uniform(47, 161) * time + offset)
        modes += np.sin(phase) * (.083 if crash else .137)
    stick = noise(random, time, 1190 if crash else 3600, 10300) * np.exp(-time / .007)
    if swell:
        wave = (body + modes) * (time / length) ** 2.3 * np.minimum((length - time) / .057, 1)
        return pan(peak(wave) * .55 * event.velocity, -.31)
    if crash:
        air = (body + modes) * (.4 + .6 * (1 - np.exp(-time / .025))) * np.exp(-time / .4)
        wave = 1.19 * stick + air * (1 + .088 * np.sin(TAU * 18.1 * time))
        level, position = .46, -.77 if event.articulation == 'left' else .72
    elif opened:
        wave = (body + modes) * np.exp(-time / .18) * fade(time, .001, event.duration, .017) + .77 * stick
        level, position = .38, .47
    else:
        wave = (body + modes) * np.exp(-time / random.uniform(.021, .032)) + .61 * stick
        level, position = .32, .45
    wave = np.tanh(.36 * wave) * np.minimum(time / .00028, 1)
    return pan(wave * level * event.velocity, position)


def keys(event, random):
    rotor = event.articulation == 'rotor'
    chord = len(event.notes) > 1
    release = .042 if rotor else .123 if chord else .081
    time = seconds(event.duration + 7 * release + .07)
    stereo = np.zeros((len(time), 2), dtype=np.float32)
    velocity = event.velocity
    spread = random.uniform(.003, .011) if chord and not rotor else .001
    for index, note in enumerate(event.notes):
        delay = index * spread
        local = np.maximum(time - delay, 0)
        pitch = tune(note + random.uniform(-.025, .025))
        phase = TAU * pitch * local
        position = np.clip((note - 62) * .034, -.59, .58)
        if rotor:
            motion = TAU * 5.86 * (time + event.time)
            phase += .31 * np.sin(motion + .63 * index)
            wave = .57 * np.sin(phase) + .33 * np.sin(phase * .5) + .23 * np.sin(phase * 1.5)
            wave += .33 * np.sin(phase * 2) + .16 * np.sin(phase * 3) + .066 * np.sin(phase * 4)
            wave *= fade(local, .044, event.duration - delay, release)
            position = position * .58 + .53 * np.cos(motion)
        else:
            drive = velocity ** 1.65 * (1.45 * np.exp(-local / .095) + .31 * np.exp(-local / .68))
            phase += .028 * np.sin(TAU * 4.66 * local)
            tine = np.sin(phase + drive * np.sin(phase * 1.002 + .61))
            tine += .13 * np.sin(phase * 2.004 + .33) * np.exp(-local / .78)
            tine += .22 * velocity * np.sin(phase * 6.98 + .72) * np.exp(-local / .11)
            tine += .13 * np.sin(phase * 1.0022 + .25)
            wave = tine * np.exp(-local / (1.42 if chord else .87))
            wave += .075 * noise(random, time, 510, 3910) * np.exp(-local / .013)
            wave *= fade(local, .0037, event.duration - delay, release)
        stereo += pan(wave, position)
    stereo *= velocity / np.sqrt(len(event.notes))
    if rotor:
        return .22 * np.tanh(1.14 * stereo)
    tremolo = .94 + .06 * np.sin(TAU * 3.96 * (time + event.time))
    return .235 * np.tanh(1.22 * stereo) * tremolo[:, None]


def string_wave(note, time, mode, random, detune, bass=False):
    muted = mode in ("dead", "palm", "rake")
    solo = mode in ("lead", "lick", "slide", "bend") and not bass
    pitch = tune(note + detune)
    tension = random.uniform(.14, .31) * np.exp(-time / .027)
    if mode == 'bend':
        tension += np.interp(time, [0, .026, .07, .133, .205], [0, .06, .86, 2.085, 2])
    if mode == 'slide':
        tension -= 3.4 * np.maximum(1 - time / .074, 0) ** 1.7
    if solo:
        wobble = np.clip((time - .123) / .177, 0, 1)
        tension += wobble * .206 * np.sin(TAU * random.uniform(5.3, 6.38) * time + random.uniform(0, TAU))
    phase = np.cumsum(np.exp2(tension / 12), dtype=np.float64) * (TAU * pitch / RATE)
    phase = phase.astype(np.float32)
    pluck = random.uniform(.177, .244) if bass else random.uniform(.105, .207)
    pickup = random.uniform(.172, .247) if bass else random.uniform(.094, .143) if solo else random.uniform(.06, .104)
    inharmonicity = random.uniform(.000014, .000041) if not bass else .000056
    wave = np.zeros_like(time)
    for harmonic in range(1, min(43, int(12200 / pitch))):
        amplitude = np.sin(np.pi * harmonic * pluck) * np.sin(np.pi * harmonic * pickup)
        amplitude /= harmonic ** (1.41 if bass else 1.15)
        decay = (harmonic - 1) ** 1.38 * (.30 if bass else .155)
        mode_phase = harmonic * (1 + inharmonicity * harmonic ** 2) ** .5 * phase
        wave += float(amplitude) * np.cos(mode_phase + random.normal(0, .095)) * np.exp(-time * decay)
    wave += (.293 if bass else .188 if solo else .067) * np.cos(phase + .1)
    wave *= np.exp(-time / (.043 if muted else 1.11 if bass else .85 if solo else .59))
    wave += noise(random, time, 590 if bass else 1830, 3400 if bass else 7850) * np.exp(-time / .013) * (.24 if muted else .078)
    if mode == "slide":
        wave += .106 * noise(random, time, 1030, 4960) * np.exp(-time / .038)
    return wave


def bass(event, random):
    time = seconds(event.duration + .144)
    wave = string_wave(event.notes[0], time, event.articulation, random, random.uniform(-.033, .033), True)
    wave *= fade(time, .0039, event.duration, .021)
    direct = color(filter_audio(wave, 31, 5100), 720, 1.3, .51)
    cabinet = filter_audio(np.tanh(1.67 * direct + .095 * direct ** 2), 28, 3440)
    grit = filter_audio(np.tanh(3.21 * direct + .22) - .2165, 170, 2100)
    return pan((.311 * cabinet + .154 * grit) * event.velocity, -.063)


def amplifier(wave, mode):
    clean = mode in ('normal', 'rake', 'lick')
    power = mode in ('power', 'palm')
    wave = filter_audio(wave, 106 if power else 141, 8200)
    if clean:
        wave = color(wave, 2540, 1.6, .68)
        return filter_audio(np.tanh(2.15 * wave), 144, 6370, 3)
    wave = color(wave, 820, .91, .43)
    wave = signal.resample_poly(wave, 2, 1)
    wave = np.tanh((5.3 if power else 7.2) * wave + .14) - np.tanh(.14)
    wave = signal.resample_poly(wave, 1, 2).astype(np.float32)
    wave = color(filter_audio(wave, 102, 5400), 1650, .95, .37)
    wave = color(wave, 3110 if power else 2690, 2.1, .44)
    return filter_audio(np.tanh(wave * 1.67), 85 if power else 143, 4540 if power else 4150, 4)


def guitar(event, random):
    mode = event.articulation
    power = mode in ("power", "palm")
    clean = mode in ("normal", "rake", "lick")
    chord = len(event.notes) > 1
    release = .012 if mode in ('rake', 'palm') else .023 if chord else .033
    time = seconds(event.duration + release * 8 + .065)
    stereo = np.zeros((len(time), 2), dtype=np.float32)
    for channel in range(2 if power else 1):
        notes = event.notes if random.random() < .71 or power else reversed(event.notes)
        body = np.zeros_like(time)
        spread = random.uniform(.0028, .0069)
        detune = (-.059 if channel else .043) if power else 0
        for index, note in enumerate(notes):
            delay = channel * .0134 + spread * index
            local = np.maximum(0, time - delay)
            sound = string_wave(note, local, mode, random, detune + random.uniform(-.037, .037))
            body += sound * fade(local, .0016, event.duration - delay, release)
        body /= np.sqrt(len(event.notes))
        if mode == "rake":
            body *= np.exp(-time / .021)
        wave = amplifier(body, mode)
        wave *= fade(time, .001, event.duration + .008, release)
        position = (.972 if channel else -.974) if power else .36 if clean else .057
        level = .142 if power else .344 if clean else .224
        stereo += pan(level * wave * event.velocity, position)
    return stereo


PLAYERS = {
    "kick": kick, "snare": skin, "tom": skin, "hat": metal, "openHat": metal,
    "crash": metal, "swell": metal, "bass": bass, "keys": keys, "guitar": guitar,
}
