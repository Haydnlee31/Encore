"""Last Light, a miniature for quartet. Positions are zero-based sixteenths."""

from dataclasses import dataclass
from random import Random


RATE = 44100
INTRO = 1.4
TAIL = 6.6
STEMS = ("drums", "bass", "guitar", "keys")
KIT = ("kick", "snare", "hat", "openHat", "crash", "tom", "swell")
SECTIONS = {
    "firstNote": 0, "groove": 2, "firstBuild": 6, "fakeRest": 9 + 11 / 16,
    "grooveAgain": 10, "secondBuild": 12, "fill": 15.5, "chorus": 16,
    "reprise": 20, "lastHit": 24, "silence": 26.5,
}


@dataclass(frozen=True)
class Strike:
    sample: int
    time: float
    stem: str
    instrument: str
    articulation: str
    velocity: float
    duration: float
    notes: tuple


class Score:
    def __init__(self, tempo, seed):
        self.tempo = tempo
        self.step = 15 / tempo
        self.random = Random(seed)
        self.sections = {name: round(self.frame(bar) / RATE, 7) for name, bar in SECTIONS.items()}
        self.length = self.frame(SECTIONS["silence"]) + round(TAIL * RATE)
        self.events = []
        self.intro()
        for bar, version in zip((2, 3, 4, 5, 10, 11), range(6)):
            self.verse(bar, version)
        self.staircase(6, False)
        self.staircase(12, True)
        self.refrain()
        self.coda()
        self.events.sort(key=lambda event: event.sample)

    def frame(self, bar):
        return round(RATE * (INTRO + bar * 16 * self.step))

    def add(self, bar, step, part, velocity, length=0, notes=(), mode="normal"):
        role = "drums" if part in KIT else part
        lag = {"kick": 0, "snare": 5, "hat": -2, "openHat": -2, "tom": 2,
               "crash": 2, "keys": 5, "guitar": 3, "bass": 7, "swell": 0}[part]
        scatter = 1.8 if role == "drums" else 4
        offset = lag + self.random.uniform(-scatter, scatter) + (6 if step % 2 == 1 else 0)
        if step == 0 and (part == "kick" or bar == 0):
            offset = 0
        if step == 0 and bar in (10, 16, 24):
            offset = max(0, offset)
        sample = self.frame(bar + step / 16) + round(offset * RATE / 1000)
        strength = min(1, velocity * self.random.uniform(.967, 1.03))
        self.events.append(Strike(sample, round(sample / RATE, 7), role, part, mode,
                                  round(strength, 4), round(length * self.step, 6), tuple(notes)))

    def line(self, bar, voice, pattern, volume=1, default="normal"):
        for step, pitch, length, *options in pattern:
            velocity = options[0] if options else 1
            mode = options[1] if len(options) > 1 else default
            notes = (pitch,) if isinstance(pitch, int) else pitch
            self.add(bar, step, voice, volume * velocity, length, notes, mode)

    def pulse(self, bar, kicks, snares, level=1, ghosts=()):
        for step in kicks:
            self.add(bar, step, "kick", level * (1 if step % 4 == 0 else .86))
        for step in snares:
            self.add(bar, step, "snare", level * (.96 if step == 4 else 1))
        for step in ghosts:
            self.add(bar, step, "snare", level * .37, mode="ghost")

    def intro(self):
        self.line(0, "keys", [
            (0, (40, 52, 59, 62, 66, 67), 15.8, .72), (.28, 76, 4.4),
            (5, 79, 1.8, .82), (7, 76, 2.4, .87), (10, 74, 1.8, .73), (12, 71, 4.4, .93),
        ], .73)
        self.line(1, "keys", [
            (0, (48, 55, 59, 62, 64), 10.8, .82), (2, 67, 1.7), (4, 71, 1.5),
            (6, 69, .8, .81), (7, 67, 2), (10, 64, 5), (12, (47, 57, 63, 66), 3.5, .72),
        ], .69)
        for step in (4, 8, 10, 12):
            self.add(1, step, "hat", .16 + .026 * step)
        self.add(1, 14, "openHat", .53, 1.8)
        self.add(1, 15, "snare", .37, mode="ghost")
        self.line(1, "bass", [(8, 35, 3.5, .64), (12, 38, 1.4, .67), (14, 39, 1.8, .71, "slide")])
        self.line(1, "guitar", [(10, (57, 63, 66, 71), 1.21, .62), (13, (64, 67), .62, .41, "rake")])

    def verse(self, bar, version):
        quiet = version == 4
        level = .7 if quiet else .81
        kicks = ((0, 6, 8, 11), (0, 7, 10), (0, 6, 8, 11),
                 (0, 6, 8, 10), (0, 6, 8), (0, 3, 6, 10, 14))[version]
        self.pulse(bar, kicks, (4, 12), level, ((7,), (9,), (3, 10), (7,), (10,), (7, 9))[version])
        for step in ((0, 4, 8, 12, 14), (0, 4, 6, 8, 12), (0, 4, 8, 12, 14),
                     (0, 4, 6, 8), (0, 4, 8, 12), (0, 4, 6, 8, 10, 12, 14))[version]:
            if step == 14 and version in (0, 2, 5):
                self.add(bar, step, "openHat", .64, 1.7)
            else:
                self.add(bar, step, "hat", level * (.74 if step % 4 == 0 else .52))
        if version == 3:
            for step, drum, weight in ((12.8, "high", .52), (14, "mid", .68), (15, "low", .8)):
                self.add(bar, step, "tom", weight, mode=drum)

        bass = (
            [(0, 28, 4.3), (5, 28, .73, .56, "dead"), (6, 40, 1.5), (8, 35, 2.1),
             (11, 38, 2.1), (14, 40, 1.7, .88, "slide")],
            [(0, 33, 2.5), (3, 40, 1.4), (6, 45, .76), (7, 43, 2.1), (10, 40, 2.7), (14, 31, 1.5)],
            [(0, 28, 4.7), (6, 40, .82), (7, 38, .78, .68), (8, 35, 2.2), (11, 31, 2),
             (14, 32, .73, .76), (15, 33, .74)],
            [(0, 33, 2.4), (3, 40, 2.1), (6, 43, 1.7), (8, 35, 1.7), (10, 47, 2.2), (14, 35, 1.4)],
            [(0, 28, 5.4), (6, 40, 1.5), (8, 35, 3.6), (13, 38, 2.5, .83, "slide")],
            [(0, 33, 2.5), (3, 40, 1.7), (6, 43, 2.4), (10, 45, 1.7), (12, 33, 1.7), (14, 35, 1.7)],
        )[version]
        self.line(bar, "bass", bass, level)
        electric, acoustic = ((55, 62, 66, 71), (52, 59, 62, 67)) if version % 2 == 0 else (
            (55, 61, 66, 71), (55, 59, 61, 66))
        if version == 3:
            electric, acoustic = (55, 60, 64, 71), (55, 60, 64, 67)
        self.line(bar, "keys", [(0, acoustic, 5.6), (7, acoustic, 1.54, .74)] if not quiet else
                  [(2, acoustic, 5), (12, acoustic, 3.4, .68)], .58)
        if version == 3:
            self.line(bar, "keys", [(8, (57, 63, 66, 74), 6.7)], .67)
            self.line(bar, "guitar", [(2, electric, 1), (6, electric, .67), (10, (57, 63, 66, 74), 1.6)], .74)
        elif version in (0, 1, 4):
            self.line(bar, "guitar", [(2, electric, 1.1), (5, electric, .59, .58, "rake"),
                      (6, electric, .83, .78), (10, electric, 1.27), (14, electric, 1.39, .72)], .56 if quiet else .78)
            if not quiet:
                self.line(bar, "keys", [(10, 71 if version == 0 else 73, 2.2), (13, 74 if version == 0 else 71, 2.5)], .66)
        else:
            self.line(bar, "guitar", [(2, electric, .9), (5, electric, .69, .62, "rake")], .76)
            self.line(bar, "guitar", [(6, 69, 3.6, .94, "bend"), (10, 67, 1.7), (12, 64, 3.4, .86)]
                      if version == 2 else [(7, 64, 1.7), (9, 67, 1.8), (11, 69, 2.5), (14, 71, 1.7)], .61, "lick")

    def staircase(self, first, big):
        chords = ((52, 55, 59, 62), (54, 57, 62, 64), (55, 59, 62, 66), (57, 59, 64, 66))
        for index, (chord, root) in enumerate(zip(chords, (36, 38, 40, 35))):
            bar = first + index
            last = index == 3
            end = (15 if big else 10) if last else 16
            level = .63 + index * (.113 if big else .079)
            self.line(bar, "keys", [(0, chord, min(15.7, 7.9 if last else end), .86)], level)
            if big:
                self.line(bar, "keys", [(0, chord, end - .12)], .49 + .14 * index, "rotor")
            if last:
                self.line(bar, "keys", [(8, (57, 63, 66, 72), end - 8)], level)
            for step in range(0, end, 4):
                if last and step >= 8:
                    break
                self.add(bar, step, "kick", level * (1 if step % 8 == 0 else .82))
                if step % 8 == 4:
                    self.add(bar, step, "snare", level)
                self.add(bar, step, "bass", level, 3.6 if index < 2 else 1.71, (root,))
                if index >= 2:
                    self.add(bar, step + 2, "bass", level * .77, 1.58, (root + (12 if step % 8 else 0),))
            for step in range(0, min(8 if last else 16, end), 2):
                loose = (index > 0 and step % 8 == 6) or (big and index > 1 and step % 4 == 2)
                self.add(bar, step, "openHat" if loose else "hat", level * (.84 if loose else .68), 1.8 if loose else 0)
                if index > 0 and step % 4 == 2:
                    self.add(bar, step + 1, "snare", level * (.38 + index * .09), mode="ghost")
                if big or step % 4 == 2:
                    self.add(bar, step, "guitar", level * (.88 if step % 4 == 0 else .71),
                             1.44, (root + 12, root + 19), "palm" if big else "normal")
                note = chord[(step // 2) % 4] + 12
                self.add(bar, step, "keys", level * .76, 2.3, (note,))
            if last:
                if big:
                    self.line(bar, "bass", [(8, 35, 2), (10, 38, 1.8), (12, 39, 2.4, 1, "slide")], .93)
                    self.line(bar, "guitar", [(8, (47, 54, 59), 6.4)], .9, "power")
                    self.pulse(bar, (8, 12), (8, 9, 10), .91)
                    for step, drum in ((11, "high"), (12, "mid"), (13, "mid"), (14, "low")):
                        self.add(bar, step, "tom", .89 + .028 * (step - 11), mode=drum)
                else:
                    self.add(bar, 8, "kick", .81)
                    self.add(bar, 8, "snare", .88)
                    self.add(bar, 8, "bass", .82, 1.7, (35,))
                    self.add(bar, 9, "tom", .74, mode="low")
        if big:
            self.line(first + 2, "guitar", [(0, 64, 5.6), (6, 67, 3.7), (10, 69, 5.7, .91, "bend")], .67, "lead")
            self.line(first + 3, "guitar", [(0, 71, 5.6), (6, 74, 1.83), (8, 75, 6.2)], .74, "lead")
            self.add(first + 2, 0, "swell", .73, 30.4, mode="crescendo")

    def refrain(self):
        call = [(0, 74, 4.8, 1, "bend"), (5, 79, 1.84), (7, 76, 2.72), (10, 74, 1.74), (12, 71, 3.7)]
        reply = [(2, 67, 1.74), (4, 71, 1.87), (6, 69, .87), (7, 67, 2.7), (10, 64, 5.8)]
        solo = (
            call, reply,
            [(0, 72, 4.8, .96, "bend"), (5, 76, 1.86), (7, 74, 2.5), (10, 71, 1.78), (12, 67, 3.6)],
            [(2, 69, 1.67), (4, 74, 1.74), (6, 76, 1.67), (8, 78, 4.82, 1, "slide"), (13, 74, 2.75)],
            call, reply[:-1] + [(10, 72, 1.8), (12, 74, 1.79), (14, 76, 1.72)],
            [(0, 79, 4.87, 1, "slide"), (5, 76, 1.85), (7, 74, 1.85), (9, 73, 1.85),
             (11, 76, 1.85), (13, 79, 2.82)],
            [(0, 76, 5.8, 1, "bend"), (6, 74, 1.84), (8, 75, 5.72, 1, "slide")],
        )
        changes = ((28, (55, 59, 62, 64)), (36, (52, 55, 59, 64)), (31, (50, 55, 59, 62)),
                   (38, (54, 57, 62, 66)))
        for index, melody in enumerate(solo):
            bar = 16 + index
            root, chord = changes[index % 4]
            self.line(bar, "guitar", melody, .98, "lead")
            self.line(bar, "keys", [(0, chord, 7.8 if index >= 6 else 15.8)], .85, "rotor")
            self.line(bar, "keys", [(2, chord, 1.8), (6, chord, 1.6)], .76)
            for step in (0, 4, 8, 10, 12, 14) if index < 6 else (0, 4):
                voice = chord[step // 2 % 4] + (12 if index >= 4 or step >= 8 else 0)
                self.add(bar, step, "keys", .59 if step % 4 else .66, 1.62, (voice,))
            if index >= 6:
                self.line(bar, "keys", [(8, (55, 61, 64, 69) if index == 6 else (57, 63, 66, 71), 7.1)], .96, "rotor")
            fill = index in (3, 7)
            self.pulse(bar, (0, 3, 6, 8, 10, 14) if not fill else (0, 3, 6, 8, 11),
                       (4, 12) if not fill else (4, 10, 11), 1, (7, 15) if not fill else (7,))
            for step in range(10 if fill else 16):
                if step == 0 or (step == 8 and index % 2 == 0):
                    self.add(bar, step, "crash", .98 if step == 0 else .81, mode="left" if step else "right")
                elif step in (6, 14) or step == 10 and index % 2 == 1:
                    self.add(bar, step, "openHat", .85, .92)
                elif step % 2:
                    self.add(bar, step, "hat", .46 if step % 4 == 1 else .57)
                else:
                    self.add(bar, step, "hat", .74 if step % 4 == 0 else .84)
            if fill:
                for step, drum in ((12, "high"), (13, "mid"), (14, "low"), (15, "low")):
                    self.add(bar, step, "tom", .92 if step != 13 else .78, mode=drum)
            for step in range(0, 14 if index == 7 else 16, 2):
                low = {6: 33, 7: 35}.get(index, root) if step >= 8 else root
                power = low + 12
                if step != 4:
                    offset = 3 if step == 2 else step
                    length = 2.92 if step in (0, 2) else 1.85
                    damp = step in (8, 12) and index % 2 == 1
                    self.add(bar, offset, "guitar", .93 if offset % 4 == 0 else .79,
                             length, (power, power + 7, power + 12), "palm" if damp else "power")
                bass_pitch = low + (12 if step == 10 else 7 if step == 4 else 0)
                self.add(bar, step, "bass", 1 if step % 4 == 0 else .84, 1.84, (bass_pitch,))

    def coda(self):
        self.pulse(24, (0,), (0,))
        self.add(24, 0, "crash", 1, mode="left")
        self.line(24, "bass", [(0, 28, 11.5)], .98)
        self.line(24, "guitar", [(0, (40, 47, 52), 9)], .95, "power")
        self.line(24, "guitar", [(0, 76, 11.6)], .9, "lead")
        self.line(24, "keys", [(0, (47, 52, 55, 59, 62), 10.5)], .74, "rotor")
        self.line(24, "keys", [(11, 67, 1.8), (13, 64, 1.7), (15, 62, 2.6)], .68)
        self.line(25, "keys", [(2, (40, 52, 59, 62, 66, 67, 71), 12.4)], .61)
