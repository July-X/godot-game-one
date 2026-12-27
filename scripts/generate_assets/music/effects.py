"""Short, layered game sounds. Gun transients and alerts stay in the centre."""
import numpy as np

from synth import Mix, RATE, TAU, gate, hz, instrument, pitch, save, time, wind


def bolt(start, end, duration, grain=.13, seed=7):
    t = time(duration)
    p = pitch(t, start, end, duration*.18)
    air = wind(t, seed, 950, 6800)
    body = np.sin(p) + .27*np.sin(p*2.04) + .12*np.sin(p*3.5)
    return gate(t, .0015, .012) * (body + grain*air*np.exp(-t*54)) * np.exp(-3.8*t/duration)


def chime(frequency, duration, metal=.35):
    t = time(duration)
    p = TAU * frequency * t
    tine = np.sin(p + metal*np.sin(2.01*p)*np.exp(-18*t))
    edge = .33*np.sin(2.38*p) + .16*np.sin(3.86*p)
    return gate(t, .002, .028) * (tine + metal*edge) * np.exp(-3.2*t/duration)


def dash_pass():
    """One close fly-by. The 160 ms dash ends before the wing wash dies away."""
    duration = .32
    t = time(duration)
    cue = Mix(duration)

    # Soft motor impulse. Its second harmonic survives a small phone speaker.
    p = pitch(t, 180, 92, .048)
    thrust = (np.sin(p) + .5*np.sin(2*p)) * gate(t, .007, .12) * np.exp(-24*t)
    cue.place(0, thrust, .63)

    # Sweep the air's bandwidth past the listener without a laser-like chirp.
    # Read the same air faster at closest approach, then coast into a dark tail.
    speed = .57 + .75*np.exp(-((t-.055)/.045)**2)
    cursor = np.cumsum(speed)
    frames = np.arange(len(t))
    swell = gate(t, .042, .12) * np.exp(-((t-.043)/.085)**2)
    air = np.interp(cursor, frames, wind(t, 41, 345, 1650))
    cue.place(0, air*swell, .33)
    wake = gate(t, .065, .14) * np.exp(-((t-.065)/.125)**2)
    # A faint open fifth settles on E and B as the air clears.
    hum = TAU * (330*t + 80*.044*np.tanh((t-.068)/.044))
    cue.place(0, (np.sin(hum) + .48*np.sin(1.5*hum))*wake, .135)
    for side in (-1, 1):
        wing = np.interp(cursor, frames, wind(t, 54+side, 1020, 2900))
        cue.place(0, wing*wake, .21, side*.88)
    return cue


def mothership_beam(write):
    # Leave the first two alert notes clear, then pull both turbines up into lock.
    t = time(2)
    charge = Mix(2)
    rise = gate(t, 1.76, .065) ** 1.5
    for side in (-1, 1):
        phase = TAU * (110*t + 24*t**3 + side*2.5*t)
        turbine = np.sin(phase + .56*np.sin(phase*2)) + .36*np.sin(phase*1.5)
        charge.place(0, (turbine + .55*wind(t, 91+side, 410, 2900))*rise, .57, side*.64)
    write("beam_charge", .21, charge)

    # One second of ignition, then a four-second periodic jet. The FFT noise
    # and all oscillators wrap at the same sample, including the stereo edges.
    t = time(4)
    sin = np.sin
    body = Mix(4)
    phase = TAU*73.5*t + .16*sin(TAU*6.25*t) + .23*sin(TAU*1.5*t)
    ripple = .82 + .11*sin(TAU*4.25*t) + .07*sin(TAU*1.75*t)
    core = .62*sin(phase) + .46*sin(2*phase) + .32*sin(3*phase) + .22*sin(5*phase)
    body.place(0, (core + .65*wind(t, 116, 145, 850))*ripple)
    for side in (-1, 1):
        flame = wind(t, 120+side, 340, 2300) + .28*wind(t, 130+side, 2400, 5700)
        body.place(0, flame*(.48 + .12*sin(TAU*3*t + side)), .82, side*.85)
    fire = Mix(5)
    fire.data[:] = np.concatenate((body.data[-RATE:], body.data))
    t = time(1)
    fire.data[:RATE] *= np.minimum(1, t[:, None]/.014)
    fire.place(0, bolt(425, 54, .82, .6), 3.8)
    fire.place(0, bolt(1960, 156, .42), 1.75)
    fire.place(0, wind(t, 188, 150, 3800)*gate(t)*np.exp(-5*t), 2.3)
    fire.data *= .36
    write("beam_fire", .37, fire)

    t = time(.36)
    steam = wind(t, 194, 520, 4000)*gate(t)*np.exp(-10*t)
    write("beam_release", .23, bolt(465, 63, .36, .5) + .66*steam)

    # The shorter co-op pulse crosses the whole lane at once.
    pulse = Mix(.28)
    pulse.place(0, bolt(1050, 128, .26, .38), 1.15)
    pulse.place(.006, bolt(294, 73.5, .24, .45, 207))
    t = time(.22)
    pulse.place(.018, wind(t, 221, 320, 2600)*gate(t)*np.exp(-14*t), .8)
    write("boss_pulse_fire", .34, pulse)


def squadron(write):
    """Weapons follow the actual release events, including the delayed wing."""
    needle = Mix(.112)
    needle.place(0, bolt(1650, 390, .075, .16), .56)
    needle.place(.006, bolt(745, 211, .106, .38), .72)
    write("needle", .077, needle)

    shear = Mix(.153)
    for side in (-1, 1):
        shear.place(0, bolt(650 + side*60, 195, .153, .48, 71+side), .6, side*.52)
    shear.place(0, bolt(320, 109, .128), .84)
    write("shear", .092, shear)

    ring = Mix(.235)
    t = time(.235)
    rim = pitch(t, 275, 135, .055)
    ring.place(0, (np.sin(rim) + .32*np.sin(3*rim))*gate(t)*np.exp(-14*t))
    for side in (-1, 1):
        ring.place(.012, chime(552 + side*6, .215, .82), .56, side*.7)
    write("ring", .103, ring)

    claw = Mix(.18)
    for side, offset in ((-1, 0), (1, .032)):
        claw.place(offset, bolt(950, 113 + side*20, .142, .54, 42+side), .85, side*.64)
        claw.place(offset, chime(1380, .049, 1.35), .4, side*.7)
    write("claw", .123, claw)

    echo = Mix(.207)
    t = time(.207)
    phase = pitch(t, 210, 397, .068)
    echo.place(0, np.sin(phase + .68*np.sin(phase*2))*gate(t)*np.exp(-12*t), .95)
    echo.place(0, bolt(510, 94, .153, .46), .78)
    for side in (-1, 1):
        echo.place(.032, chime(793 + 9*side, .17, .55), .45, side*.77)
    write("echo", .113, echo)

    intercept = Mix(.31)
    intercept.place(.018, chime(988, .182, .22), .75)
    intercept.place(.076, chime(1480, .23, .19))
    write("intercept", .169, intercept)


def salvage(write):
    # Metallic latch, relay gate and a short transponder reply. Centre survives mono.
    latch = Mix(.23)
    latch.place(0, bolt(811, 113, .102, .86), .9)
    latch.place(.041, chime(612, .188, 1.25), .58, -.39)
    latch.place(.077, bolt(1990, 430, .136, .6), .41, .53)
    write("latch", .196, latch)
    ring = Mix(.315)
    ring.place(0, chime(hz(74), .31, .11), .81)
    ring.place(.057, chime(hz(81), .255, .16), .43, .42)
    write("relay", .146, ring)
    reply = Mix(.52)
    for i, note in enumerate([74, 81, 86]):
        reply.place(i*.107, instrument("beacon", note, .285), 1, (i-1)*.42)
    write("passenger", .192, reply)
    repair = Mix(.49)
    for i, note in enumerate([62, 69]):
        repair.place(i*.129, instrument("glass", note, .36), .8 if i else 1)
        repair.place(.015+i*.129, chime(hz(note+12), .31, .07), .29, (-1)**i*.35)
    write("mend", .158, repair)
    thrust = Mix(.55)
    t = time(.55)
    rising = pitch(t, 120, 588, .31)
    motor = np.sin(rising) + .3*np.sin(2.01*rising)
    thrust.place(0, motor * gate(t, .044, .28) * np.exp(-t*2))
    for side in (-1, 1):
        thrust.place(0, wind(t, 36+side, 520, 4400)*gate(t, .14, .4), .19, .76*side)
    write("overdrive", .156, thrust)


def render(folder):
    folder.mkdir(parents=True, exist_ok=True)

    def write(name, peak, sound):
        if isinstance(sound, Mix):
            data = sound.data
        else:
            data = np.column_stack((sound, sound))
        # Keep level decisions here, not in an importer's normalisation option.
        data = np.tanh(data)
        save(folder / (name + ".wav"), data * (peak / np.max(np.abs(data))))

    def notes(name, peak, length, *score):
        cue = Mix(length)
        for onset, frequency, gain in score:
            cue.place(onset, chime(frequency, length-onset), gain)
        write(name, peak, cue)

    # A short midrange punch and a much faster spark above it.
    gun = Mix(.093)
    gun.place(0, bolt(545, 137, .085, .42), .84)
    gun.place(.002, bolt(1950, 520, .039), .34)
    write("shoot", .143, gun)
    write("volley", .108, bolt(414, 155, .139, .27))
    squadron(write)
    salvage(write)
    laser = Mix(.215)
    for side in (-1, 1):
        laser.place(.005, bolt(1680+side*90, 248, .21), .51, side*.62)
    laser.place(0, bolt(513, 85, .15))
    write("laser", .18, laser)
    for i in range(4):
        hit = Mix(.064+.012*i)
        hit.place(0, bolt(880-120*i, 300-42*i, .052+.01*i, .72))
        hit.place(.004, chime(1290-140*i, .06+.012*i), .42)
        write(f"hit_{i}", .105+.021*i, hit)
    write("graze", .086, chime(1480, .065))
    write("shield_hit", .163, chime(1260, .106, 1.95) + .48*bolt(2010, 472, .106))
    broken = Mix(.33)
    broken.place(0, bolt(718, 110, .22, .84))
    for i, freq in enumerate([2650, 1480, 1910, 960, 1520, 705]):
        broken.place(.009*i**1.46, chime(freq, .18, 1.72), .48-.055*i, (-1)**i*.76)
    write("shield_break", .35, broken)

    # Low, pitched impact under a wide, band-limited debris tail.
    blasts = [("enemy_death", .21, .226), ("explosion", .42, .27),
              ("elite_death", .53, .33), ("mothership", 1.22, .37)]
    for index, (name, duration, peak) in enumerate(blasts):
        mix = Mix(duration)
        t = time(duration)
        for side in (-1, 1):
            debris = wind(t, 78+index+side, 80, 1400) + .34*wind(t, 12+side, 1500, 5500)
            mix.place(0, debris*gate(t, .002)*np.exp(-6*t/duration), .59, side*.68)
        mix.place(0, bolt(305-index*35, 65-index*8, duration, .35), 1.26)
        for i in range(index):
            mix.place(.083*(i+1), bolt(302, 51, duration*.6, .94, 9+i), .7/(1+i), .43*(-1)**i)
        write(name, peak, mix)

    # Ascending tritone for imminent fire, descending fifth for approach.
    notes("warning", .345, .455, (0,880,1), (.225,1245,1.16))
    mothership_beam(write)
    notes("approach", .265, .405, (0,523.25,1), (.185,349.23,1.14))
    notes("pulse", .135, .085, (0,720,1))
    notes("reward", .145, .31, (0,hz(74),1), (.07,hz(77),.87), (.14,hz(81),.79))
    notes("select", .098, .095, (0,hz(74),1), (.012,hz(81),.39))
    notes("confirm", .123, .18, (0,hz(69),1), (.046,hz(81),.85))
    hurt = Mix(.205)
    hurt.place(0, bolt(305, 92, .205, .54))
    hurt.place(.052, bolt(221, 111, .153, .24), .95)
    write("hurt", .355, hurt)
    for name, start, end, duration in [("recharge",315,850,.29), ("transport",380,250,.18)]:
        t = time(duration)
        p = pitch(t, start, end, duration*.53)
        write(name, .143, (np.sin(p)+.37*np.sin(1.5*p))*gate(t, duration*.34, .055))

    write("dash", .18, dash_pass())

    # Two approach glissandi meet at A4. The theme lands at the wing latch.
    fusion = Mix(.89)
    t = time(.34)
    for side in (-1, 1):
        p = pitch(t, 440+side*180, 440, .068)
        fusion.place(0, gate(t,.18,.055)*np.sin(p), .43, side*.84)
    for i, note in enumerate([62, 65, 67, 69]):
        fusion.place(.04+.1*i, instrument("glass", note, .5), .84, (-1)**i*.49)
    fusion.place(.34, bolt(191, 52, .53), 1.36)
    write("fusion", .235, fusion)
    cannon = Mix(.54)
    cannon.place(0, bolt(285, 49, .54, .6), 1.45)
    for side in (-1, 1):
        cannon.place(.016, bolt(1510+side*90, 168, .4), .55, side*.77)
        cannon.place(.093, chime(hz(62+side*7), .42), .36, side*.82)
    write("cannon", .31, cannon)
