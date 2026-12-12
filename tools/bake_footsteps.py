"""Original boot Foley. Run with Python 3, numpy and scipy; no input samples.

A single Godot WAV import preserves the fixed-size cuts. Keep its trim,
normalization, looping and compression off. Regenerate from the repo root
with python3 tools/bake_footsteps.py. No Python is needed at runtime.
"""
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, lfilter, sosfilt

HZ, CUT = 24_000, 9_600
MATERIALS = ("grass", "dirt", "pine", "wood", "stone", "water")
ACTIVE = int(.18*HZ)  # Match perceived weight over the first 180 ms.
T = np.arange(CUT) / HZ
OUT = Path(__file__).resolve().parents[1] / "game/audio/steps/boots.wav"


def rms(x):
    return np.sqrt(np.mean(x*x))


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], fs=HZ, btype="bandpass", output="sos"), x)


def burst(at, rise, fall):
    """Asymmetric pulse with timing in seconds."""
    dt = np.maximum(0, T-at)
    return (1-np.exp(-dt/rise))*np.exp(-dt/fall)


def room(x):
    # Weak, irregular early reflections keep the close-mic details together.
    out = x.copy()
    for lag, gain in ((103, .13), (183, -.09), (350, .08), (661, .05), (829, -.03)):
        out[lag:] += gain*x[:-lag]
    return out


def step(material, take):
    rng = np.random.default_rng(307610 + 100*MATERIALS.index(material) + take)
    choose = rng.uniform
    out = np.zeros(CUT)

    def mix(x, amount):
        out[:] += x * (amount/rms(x[:ACTIVE]))

    def noise(lo, hi):
        return band(rng.normal(size=CUT), lo, hi)

    def grains(at, spread, count, lo, hi, decay):
        # Tiny random collisions. A flexing blade is longer, softer and
        # less pitched than a snapping pine needle or a moving stone.
        cloud = np.zeros(CUT)
        for center in rng.normal(at, spread, count):
            start = int(center*HZ)
            life = choose(.5, 1.6)*decay
            n = min(CUT-start, int(5*HZ*life))
            if start < 0 or n < 4:
                continue
            t = T[:n]
            f = choose(lo, hi)
            grain = np.sin(2*np.pi*f*t) + rng.normal(size=n)*.42
            env = np.exp(-t/life)*(1-np.exp(-5*t/life))
            cloud[start:start+n] += choose(.15, 1)**2*env*grain
        return band(cloud, lo*.7, hi)

    def impact(at, freq):
        # Short pressure impulse as the boot compresses.
        u = np.pi*freq*(T-at-.006)
        return (1-2*u*u)*np.exp(-u*u)

    hard = material in ("wood", "stone")
    heel = choose(.003, .010)
    toe = heel + (choose(.024, .043) if hard else choose(.044, .074))
    weight = choose(.46, .83)
    pitch = choose(.90, 1.13) * (1.21 if hard else 1)
    roll = burst(heel, .003, .032) + weight*burst(toe, .005, .038)
    press = burst(heel, .001, .011) + weight*burst(toe, .001, .015)
    # Low sole compression and a second, smaller transfer onto the forefoot.
    mix(impact(heel, 141*pitch)+weight*impact(toe, 109*pitch), .38)
    mix(noise(57, 165*pitch)*roll, .55)
    mix(noise(145, 345*pitch)*roll, .45)
    mix(noise(260, 760*pitch)*press, .39 if hard else .25)
    # Leather and cloth shift briefly as the boot settles.
    mix(noise(510, 1850)*burst(toe+.019, .016, .036), .105)

    if material == "grass":
        # Long soft brush, first at the ankle and then under the sole.
        brush = burst(0, .005, .024) + burst(toe, .021, choose(.042, .061))
        flutter = np.abs(noise(8, 69))
        mix(noise(630, 2850)*brush*(.033+flutter), .32)
        mix(grains(toe+.04, .048, 280, 1860, 6200, .0032), .18)
        mix(grains(toe+.013, .037, 125, 430, 2010, .0050), .28)
    elif material == "dirt":
        # Packed soil, an uneven little scrape and the odd loose pebble.
        mix(noise(250, 1000)*roll, .34)
        mix(grains(heel+.023, .018, 140, 410, 2110, .0014), .36)
        mix(grains(toe+.016, .019, 96, 1310, 4500, .0011), .23)
        mix(noise(620, 2540)*burst(toe, .008, .017), .13)
        mix(grains(toe+choose(.042, .082), .013, 17, 660, 2370, .0017), .097)
    elif material == "pine":
        mix(noise(330, 1240)*roll, .22)
        mix(grains(toe, .048, 105, 595, 3020, .0023), .30)
        mix(grains(toe+.012, .057, 238, 2100, 8100, .0010), .34)
        for at in (heel+.014, toe+choose(.012, .046)):
            mix(grains(at, .006, 14, 1080, 4220, .0015), choose(.15, .23))
    elif material == "wood":
        # Excite a small set of damped board modes from the same impacts.
        kick = noise(120, 3700)*press
        mix(kick, .24)
        for freq, lifetime, gain in ((113, .056, .55), (208, .037, .55),
                                     (396, .022, .36), (689, .017, .27)):
            r = np.exp(-1/(HZ*lifetime))
            pole = 2*r*np.cos(2*np.pi*freq*choose(.96, 1.04)/HZ)
            mix(lfilter([1], [1, -pole, r*r], kick), gain)
        mix(grains(heel+.012, .011, 45, 540, 3260, .0012), .24)
    elif material == "stone":
        # Firmer heel and toe with a short bright return off the hard surface.
        tap = burst(heel, .0006, .006) + weight*burst(toe, .0008, .007)
        mix(noise(450, 1360)*press, .47)
        mix(noise(1630, 5400)*tap, .34)
        mix(grains(toe+.008, .005, 39, 980, 3520, .0014), .16)
        mix(noise(650, 2700)*burst(toe+.034, .003, .021), .11)
        out[394:] += .22*out[:-394]
        out[774:] += .11*out[:-774]
    elif material == "water":
        # Low entry, spray, then overlapping air bubbles with short rising
        # resonances. A few smaller drops fall back after the sole settles.
        mix(noise(460, 3620)*(roll+burst(toe+.012, .020, .043)), .42)
        mix(grains(toe+.031, .059, 260, 2160, 7380, .0021), .29)
        bubbles = np.zeros(CUT)
        for _ in range(420):
            start = int((heel+rng.gamma(2, .046))*HZ)
            f = choose(520, 2600)+start*.26
            life = choose(5, 14)/f
            n = min(CUT-start, int(HZ*life*4))
            if n > 0:
                t = T[:n]
                phase = 2*np.pi*f*t*(1+.072*t/life)
                bubbles[start:start+n] += np.sin(phase)*np.exp(-t/life)*choose(.15, 1)
        mix(bubbles, .55)

    # Even out perceived level across the six surfaces. Preserve dynamics
    # without sharp transients dominating the effects bus.
    out = band(room(out), 51, 8750)
    gain = (.110 if material in ("grass", "pine", "water") else .12)*choose(.93, 1.06)
    out = .80*np.tanh(out*gain/(.8*rms(out[:ACTIVE])))
    out *= np.clip((.399-T)/.036, 0, 1)*np.clip(T/.002, 0, 1)
    return np.rint(out*32767).astype("<i2")


if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as f:
        f.setparams((1, 2, HZ, 0, "NONE", "not compressed"))
        for name in MATERIALS:
            for index in range(6):
                f.writeframes(step(name, index).tobytes())
