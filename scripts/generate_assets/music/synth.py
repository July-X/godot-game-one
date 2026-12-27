"""Deterministic instruments for the score and arcade cues. Times in seconds."""
import wave

import numpy as np

RATE = 44100
TAU = 2 * np.pi


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def gate(t, attack=.003, release=.024):
    return np.minimum(t / attack, 1) * np.minimum((t[-1] - t) / release, 1)


def pitch(t, start, end, decay):
    # Integral of an exponential glide. Phase stays continuous through the bend.
    return TAU * (end * t + (start - end) * decay * (1 - np.exp(-t / decay)))


def wind(t, seed, low, high):
    """Band-limited air, with a private random sequence for each instrument."""
    f = np.fft.rfftfreq(len(t), 1 / RATE)
    spectrum = np.fft.rfft(np.random.default_rng(seed).standard_normal(len(t)))
    spectrum *= (1 - np.exp(-(f / low)**2)) * np.exp(-(f / high)**2)
    x = np.fft.irfft(spectrum, len(t))
    return x / x.std()


def instrument(name, note, seconds):
    t = time(seconds)
    f = hz(note)
    p = TAU * f * t
    sin = np.sin
    if name == "horizon":
        # Two slow, slightly drifting oscillators and a moving resonant overtone.
        drift = sin(TAU*.23*t + note)
        lift = np.sin(np.pi*t/t[-1])**2
        body = sin(.998*p + .63*drift) + .83*sin(1.002*p - .48*drift)
        shimmer = sin(2*p + .9*lift*sin(3*p)) + .36*sin(3.003*p + drift)
        return gate(t, .64, .91) * (.53*body + (.12+.27*lift)*shimmer)
    if name == "beacon":
        # Fast metallic onset, then a pair of beating partials that die away slowly.
        chime = sin(p + .8*sin(3.007*p)*np.exp(-t*6)) + .65*sin(p*1.003)
        ping = .31*sin(p*2.009) + .18*sin(p*4.71)
        return gate(t, .012, .36) * (.65*chime*np.exp(-t*1.84) + ping*np.exp(-t*5.1))
    if name == "pulse":
        p = pitch(t, f*1.026, f, .018)
        flutter = (.38+1.2*np.exp(-t*15))*sin(p)
        body = sin(p+flutter) + .52*sin(2*p+flutter) + .28*sin(3*p)
        return gate(t, .009, .08) * np.tanh(body*1.31) * np.exp(-t*4)
    if name == "glass":
        # FM tine and a much shorter, inharmonic hammer.
        tine = sin(p + 1.6 * np.exp(-t * 8) * sin(2.006 * p))
        bell = .36 * sin(2.01*p) + .23 * sin(4.18*p) + .09 * sin(6.7*p)
        return gate(t, .004, .19) * (tine*np.exp(-t*2.7) + bell*np.exp(-t*7))
    if name == "strings":
        bloom = .78 + .22 * sin(TAU * .66 * t + note)
        choir = sin(p) + .43*sin(p*1.004) + .31*sin(p*.994) + .24*sin(2*p+.2)
        return choir * bloom * gate(t, .39, .69)
    if name == "lead":
        p = pitch(t, f*.963, f, .019) + .18*sin(TAU*5.2*t)*np.minimum(1, t*2)
        reed = sin(p + (.26+.42*np.exp(-t*10))*sin(p)) + .19*sin(3*p) + .12*sin(4*p)
        return gate(t, .016, .091) * (reed + .26*sin(p*1.005) + .14*sin(1.993*p)) * (.75+.25*np.exp(-3*t))
    if name == "wire":
        # A pair of detuned, muted strings through a soft overdrive.
        p = pitch(t, f*1.056, f, .021)
        body = sin(p) + .43*sin(1.498*p) + .34*sin(2.003*p)
        scrape = sum(sin(p*i) / i for i in range(3, 16))
        drive = 1.4 + 2.7*np.exp(-t*16)
        x = np.tanh(drive*(body + scrape)) + .44*scrape
        return gate(t, .003, .058)*x*(.48+.52*np.exp(-t*10))
    if name == "brass":
        p = pitch(t, f*.91, f, .028)
        edge = .32 + .78 * np.exp(-t*4)
        horn = sin(p + edge*sin(p)) + .46*sin(.996*p) + .25*sin(2.008*p)
        return gate(t, .026, .11) * (horn + .19*sin(3*p) + .11*sin(5*p))
    if name == "pluck":
        return gate(t, .003, .038) * sin(p + 1.35*np.exp(-21*t)*sin(2*p)) * np.exp(-t*10)
    if name == "bass":
        p = pitch(t, f*1.19, f, .007)
        body = sin(p) + .42*sin(2*p) + np.exp(-t*9)*(.46*sin(3*p) + .25*sin(5*p))
        return gate(t, .004, .042) * np.tanh(body*1.38) * (.67+.33*np.exp(-t*12))
    raise ValueError(name)


def drums():
    t = time(.42)
    air = wind(t, 60, 1500, 9000)
    wire = wind(t, 69, 580, 6400)
    kick = np.sin(pitch(t, 205, 51, .023)) * np.exp(-12*t)
    snare = np.sin(pitch(t, 304, 182, .016)) * np.exp(-20*t)
    return {
        "kick": gate(t, .001) * np.tanh(1.7*kick + .22*air*np.exp(-240*t)),
        "snare": gate(t, .001) * (snare + .59*wire*np.exp(-14*t) + .2*air*np.exp(-35*t)),
        "tom": gate(t) * np.sin(pitch(t, 180, 78, .04)) * np.exp(-10*t),
        "hat": gate(t, .001) * air * np.exp(-53*t),
        "open": gate(t, .002) * air * np.exp(-15*t),
    }


class Mix:
    def __init__(self, seconds, loop=False):
        self.data = np.zeros((round(seconds*RATE), 2))
        self.loop = loop

    def place(self, start, mono, gain=1.0, pan=0.0):
        # Equal power panning. Only score events may wrap around the boundary.
        frame = round(start*RATE)
        if self.loop:
            frame %= len(self.data)
        stereo = mono[:, None] * (gain * np.sqrt([(1-pan)/2, (1+pan)/2]))
        length = min(len(mono), len(self.data) - frame)
        self.data[frame:frame+length] += stereo[:length]
        if self.loop and length < len(mono):
            self.data[:len(mono)-length] += stereo[length:]


def save(path, audio):
    with wave.open(str(path), "wb") as file:
        file.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(np.rint(np.clip(audio, -.9999, .9999)*32767).astype("<i2").tobytes())
