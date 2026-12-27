"""Eclipse Route • render the complete score and effects with Python + NumPy."""
import argparse
from pathlib import Path

import numpy as np

from synth import Mix, RATE, TAU, drums, gate, instrument, pitch, save, time, wind

# Bass, then close upper voicings. Pitch numbers use middle C = 60.
CHORDS = {
    "d": (38, 57, 62, 65, 76), "b": (34, 57, 62, 65, 70),
    "f": (41, 57, 60, 65, 72), "c": (36, 55, 60, 64, 74),
    "g": (31, 55, 58, 65, 69), "a": (33, 55, 61, 64, 69),
    "e": (39, 58, 63, 67, 74), "s": (33, 55, 62, 64, 69),
}
# Onset, pitch, duration in quarter notes. Four related eight-bar phrases.
HOOK = [
    [(0,74,.62), (.75,77,.38), (1.5,79,.46), (2,81,1.7)],
    [(.5,79,.4), (1,77,1.12), (2.5,74,.49), (3.25,69,.5)],
    [(0,72,1.25), (1.5,77,.4), (2,79,.64), (2.75,81,.75)],
    [(0,76,1.7), (2.5,72,.37), (3,74,.75)],
    [(0,74,.62), (.75,77,.38), (1.5,79,.46), (2,81,.6), (2.75,84,1)],
    [(0,86,1.32), (1.5,84,.36), (2,81,.86), (3,77,.65)],
    [(0,79,1.1), (1.25,77,.38), (2,76,.94), (3.25,72,.43)],
    [(0,73,1.4), (2.5,69,.4), (3.25,73,.53)],
]
ANSWER = [
    [(0,69,1.4), (2.5,72,.56), (3.25,74,1.25)],
    [(1,77,1.8)], [(0,70,1.4), (2,74,.6), (2.75,77,1.3)],
    [(1,76,1.65), (3.25,67,.38)],
    [(0,69,1.1), (1.5,72,.32), (2,77,1.7)],
    [(.5,74,.72), (1.5,69,1.12)], [(0,70,1.7), (2.5,69,.45), (3,67,.68)],
    [(0,64,1.6), (2,69,.6), (2.75,73,.96)],
]
SHADOW = [
    HOOK[0], [(.5,82,.4), (1.25,81,.6), (2,77,1.42)],
    [(0,79,.6), (.75,75,1.0), (2.5,74,1.15)], [(0,69,1.55), (3,72,.65)],
    [(0,74,.45), (.75,77,.55), (1.5,79,.46), (2,82,1.62)],
    [(.5,84,.4), (1,82,.42), (1.75,79,1.5)],
    [(0,75,1.3), (1.5,74,.44), (2,70,1.2)], HOOK[7],
]
# A quiet descent after the crest. The last pickup resolves across the loop.
DRIFT = [
    [(.5,77,1.65), (2.75,74,1.25)], [(1,70,.7), (2,74,1.8)],
    [(0,69,2.3), (3,65,.64)], [(.5,67,1.32), (2,72,1.75)],
    [(0,74,1.7), (2,69,1.58)], [(.75,70,.65), (1.5,74,1.9)],
    [(0,72,1.2), (1.75,67,1.64)], [(0,69,1.7), (3,73,.82)],
]
SCORE = {
    "title": (96, [("dbfcdbca", HOOK), ("fdbcfdga", ANSWER)]),
    "cruise": (120, [("dbfcdbca", HOOK), ("fdbcfdga", ANSWER),
                     ("dbfcgbca", HOOK), ("gbfcdbca", DRIFT)]),
    "boss": (144, [("dbedbgea", SHADOW), ("dbgcdbea", SHADOW), ("dbedbgea", SHADOW)]),
}


def flyby(bus, at, beat, side, strength):
    """A soft sweep across the stereo field. No competing weapon transients."""
    t = time(5*beat)
    u = t / t[-1]
    envelope = np.sin(np.pi*u)**3
    engine = np.sin(pitch(t, 485, 94, .95)) * .46
    for channel in (-1, 1):
        air = wind(t, 49+channel, 480, 4200) * .29
        pan = (u if channel == side else 1-u)**.5
        bus.place((at-2.5)*beat, (engine+air)*envelope*pan, strength, channel)


def percussion(stage):
    """Four bars without harmonic roots, so they fit every section of the score."""
    beat = 60 / SCORE[stage][0]
    boss = stage == "boss"
    kit = drums()
    stem = Mix(16*beat, True)
    t = time(.6)
    shell = np.sin(pitch(t, 310, 112 if boss else 148, .021))
    rim = np.sin(pitch(t, 690, 204, .013)) + .46*wind(t, 127, 800, 6300)
    shell = gate(t, .001) * np.tanh(shell*1.45 + rim*np.exp(-54*t)) * np.exp(-9*t)
    for bar in range(4):
        def hit(voice, offset, gain, pan):
            stem.place((4*bar+offset)*beat, voice, gain, pan)

        pulses = [0, .75, 1.5, 2.5, 3] if boss else [.5, 1.25, 1.75, 2.5, 3.25]
        for i, at in enumerate(pulses):
            hit(shell, at, .75 if i in (0, 3) else .42, (-1)**i*.32)
        for i in range(8):
            if i % 2 or bar % 2:
                hit(kit["hat"], i*.5+.25, .17 if i % 2 else .09, (-1)**i*.62)
        hit(kit["open"], .5 if boss else 2.5, .12, -.34)
        if bar % 2:
            for i in range(3 if bar == 3 else 2):
                hit(kit["tom"], 3+i*.25, .52+.1*i, .44-.45*i)
        else:
            hit(kit["snare"], 3.75, .23, .42)
    signal = np.tanh(stem.data)
    signal -= signal.mean(axis=0)
    return signal * (.021 / np.sqrt(np.mean(signal**2)))


def compose(stage):
    bpm, sections = SCORE[stage]
    beat = 60 / bpm
    seconds = 32 * len(sections) * beat
    music, rhythm = Mix(seconds, True), Mix(seconds, True)
    kit = drums()
    home, boss = stage == "title", stage == "boss"
    for section, (harmony, melody) in enumerate(sections):
        for bar, key in enumerate(harmony):
            start = 32*section + 4*bar
            bass, *chord = CHORDS[key]
            sparse = section == 1 and bar < 4 if boss else section == 3 or (section == 0 and bar < 4)
            reprise = section == 2

            def play(voice, pos, note, length, level, pan=0, delay=0):
                sound = instrument(voice, note, length * beat)
                onset = (start+pos)*beat
                bus = rhythm if voice == "bass" else music
                bus.place(onset, sound, level, pan)
                if delay:
                    bus.place(onset+.75*beat, sound, level*delay, .65)
                    bus.place(onset+1.5*beat, sound, level*delay*.47, -.7)

            # Give the horizon a slow stereo movement, with the bass in mono.
            for index, (note, pan) in enumerate(zip(chord, [-.65, .38, -.27, .75])):
                pad = index in (1, 3) or (home and index == 0)
                play("horizon" if pad else "strings", -.56, note, 5.23,
                     .164 if home else .109 if sparse else .088, pan)
            if bar in (0, 4):
                flyby(music, start, beat, -1 if bar else 1, .078 if home else .119)
            if bar % 2 == 0:
                play("beacon", 1.75, chord[1]+12, 3.6, .18 if home else .118, .67, .38)
                play("beacon", 3.25, chord[2]+12, 2.75, .135 if home else .089, -.72, .31)
            for pos, note, length in melody[bar]:
                if home:
                    play("glass", pos+.33, note-12, length+1.3, .48, -.18, .25)
                elif boss:
                    if sparse:
                        play("glass", pos, note, length+.75, .33, .23, .27)
                    else:
                        play("brass", pos, note-12, length, .39, -.1, .18)
                        if reprise and length >= .6:
                            play("lead", pos, note, length, .25, .18, .16)
                elif section == 3:
                    play("beacon", pos, note, length+1.4, .49, -.17, .31)
                    play("horizon", pos-.56, note-12, length+1.75, .25, .17)
                else:
                    play("lead", pos, note, length, .38, -.08, .21)
                    if reprise:
                        play("brass", pos, note-12, length, .19, .23)
            # Off-beat arpeggios answer the melody from the opposite side.
            steps = [0, 2, 1, 3, 2, 1, 3, 1] if section % 2 == 0 else [3, 2, 0, 1, 2, 3, 1, 2]
            for i, step in enumerate(steps):
                if (home or sparse) and i not in (1, 4, 6):
                    continue
                at = i*.5 + (.25 if boss else .04*(i % 2))
                play("glass" if home else "pulse" if section == 1 else "pluck", at, chord[step]+(12 if home else 0),
                     1.15 if home else .46, .153 if i % 2 else .098, (-1)**i*.55)
            if home:
                play("strings", -.2, bass, 4.63, .24)
                if section and bar < 7:
                    rhythm.place(start*beat, kit["kick"], .22)
                continue

            # 3+3+2 brass accents over a half-time backbeat in the boss section.
            if sparse:
                pattern = [(0,0,1.6), (2.5,7,.7)]
            elif boss:
                pattern = [(0,0,.68), (.75,0,.5), (1.5,12,.37), (2.5,0,.36), (3,0,.68)]
                for pos, weight in [(0,.23), (.75,.17), (1.5,.21), (3,.16)]:
                    play("brass", pos, bass+12, .55, weight, -.36)
                    play("brass", pos, bass+19, .5, weight*.67, .38)
                for at, length in [(0,.65), (.75,.64), (1.5,.42), (2.5,.35), (3,.78)]:
                    play("wire", at, bass, length, .37, -.56)
                    play("wire", at+.027, bass+.13, length, .36, .56)
                if bar in (0, 4):
                    t = time(1.6)
                    for side in (-1, 1):
                        wash = wind(t, 72+side, 3300, 12500) * gate(t, .008) * np.exp(-3*t)
                        music.place(start*beat, wash, .14, .83*side)
                    hit_tone = np.sin(2*np.pi*(39*t + 2.4*(1-np.exp(-t*19))))
                    rhythm.place(start*beat, hit_tone*gate(t)*np.exp(-3*t), .56)
            else:
                pattern = [(.12,0,.55), (.75,12,.33), (1.5,0,.6), (2.25,7,.43),
                           (2.95,0,.44), (3.5,12,.38)]
            for pos, interval, length in pattern:
                play("bass", pos, bass+interval, length, .54 if boss else .48)

            def hit(name, pos, gain, pan=0):
                rhythm.place((start+pos)*beat, kit[name], gain, pan)

            kicks = [0] if sparse else ([0,.75,1.5,2.75,3.5] if boss else [0,1.5,2,3.5])
            if section == 3 and bar in (0, 1, 7):
                kicks = []
            for pos in kicks:
                hit("kick", pos, .78 if boss else .67)
            for pos in ([2] if boss or sparse else [1,3]) if kicks else []:
                hit("snare", pos, .43 if boss else .34)
                hit("snare", pos+.042, .105, -.57)
            if not sparse:
                for i in range(8):
                    hit("open" if i == 5 else "hat", i*.5, .085 if i%2 else .042, .32)
                    if reprise and i%2:
                        hit("hat", i*.5+.25, .046, -.41)
            if bar in (3, 7):
                for i in range(3):
                    hit("tom", 3.25+i*.25, .25+i*.09, i*.42-.42)
                t = time(beat*3)
                swell = wind(t, bar+section, 1700, 7200)*gate(t,.13,.08)*(t/t[-1])**3
                music.place((start+1)*beat, swell, .091, -.3)

    # Reflect only the melodic instruments. Wrap the tails into the first bar.
    wet = music.data.copy()
    if home:
        for i in range(1, 7):
            wet += np.roll(music.data[:, ::-1], round(i*beat*RATE*.75), axis=0) * .24 * .72**i
    for i, ms in enumerate([39, 71, 109, 163, 231, 313, 421, 569, 737, 947]):
        wet += np.roll(music.data[:, ::-1], round(RATE*ms/1000), axis=0) * .12 * .83**i
    # Let the bass breathe on downbeats without compressing the entire mix.
    clock = np.arange(len(wet)) / (beat*RATE)
    if not home:
        wet *= (1 - .18*np.exp(-9*(clock % 1)))[:, None]
    mix = wet + rhythm.data
    mix -= mix.mean(axis=0)
    mix = np.tanh(.79*mix)
    return mix * ((.042 if home else .055) / np.sqrt(np.mean(mix**2)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--only", choices=(*SCORE, "fx"))
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for stage in SCORE:
        if not args.only or args.only == stage:
            save(args.output / f"{stage}-softlead-loop.wav", compose(stage))
            if stage != "title":
                save(args.output / f"{stage}-pulse-loop.wav", percussion(stage))
    if args.only in (None, "fx"):
        from effects import render
        render(args.output / "fx")
