"""Bake the player's complete contact mix into the playable Godot scene.

Run python3 tools/bake_footsteps.py <soft-boot.mp3> <grass.mp3> with NumPy,
SciPy and ffmpeg. Keep both ElevenLabs inputs outside the public repository.
Rebuilding is optional. The scene is ready to use without any local inputs.
"""
import argparse
import base64
import hashlib
import re
import subprocess
from pathlib import Path

import numpy as np
from scipy.signal import butter, lfilter, resample_poly, sosfilt

HZ, CUT = 24_000, 9_600
MATERIALS = ("grass", "dirt", "pine", "wood", "stone", "water")
ACTIVE = int(.18*HZ)  # Match perceived weight over the first 180 ms.
T = np.arange(CUT) / HZ
PLAYER = Path(__file__).resolve().parents[1] / "game/world/player.tscn"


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


# Keep the contact, not the original walking tempo. The grass clip starts
# mid-swish and some steps have a second shuffle well after the heel.
BOOT = (257, 709, 1178, 1668, 2203)
GRASS = (80, 803, 1648, 2440, 3356, 4208)
BOOT_SHA = "992e86cd8839eef134bcb0c96a944a6cae3bc850f445c4a5d88820e11c2caf01"
GRASS_SHA = "9cf75632970dfc536d837f051d2b8656f2a63aee0a90cba6dfbde39b741b3a72"


def recording(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"{path.name} doesn't match the recording used for the cut times")
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-nostdin", "-i", str(path),
                                   "-ar", "48000", "-ac", "2", "-f", "f32le", "-"])
    stereo = np.frombuffer(raw, "<f4").reshape(-1, 2)
    return resample_poly(stereo.astype(float).mean(axis=1), 1, 2)


def normalized(x):
    return x / rms(x[:ACTIVE])


def excerpt(audio, start_ms, duration):
    i = start_ms * HZ // 1000
    clip = audio[i:i+CUT]
    # Smooth, short attack. Fade the release before the next sprint contact.
    env = np.clip(T/.014, 0, 1) * np.cos(np.clip((T-.104)/(duration-.104), 0, 1)*np.pi/2)**2
    return normalized(clip*env)


def layers(boot, grass):
    sole = band(recording(boot, BOOT_SHA), 65, 6900)
    brush = band(recording(grass, GRASS_SHA), 310, 7900)
    boots = [excerpt(sole, ms, end) for ms, end in zip(BOOT, (.282,.251,.305,.225,.251))]
    # Five actual heel strikes. Make the sixth by crossfading the gentlest
    # heel into a different toe release with a slightly longer sole roll.
    roll = np.clip((T-.052)/.042, 0, 1)
    alternate = (1-roll)*boots[0] + roll*boots[2]
    boots.append(normalized(resample_poly(alternate, 109, 100)[:CUT]))
    swishes = [excerpt(brush, ms, end) for ms, end in zip(GRASS, (.274,.311,.265,.294,.272,.295))]
    return boots, swishes


def mix(material, i, original, boots, swishes):
    # Keep the board resonance, hard stone and splash exactly as authored.
    if material not in ("grass", "dirt", "pine"):
        return original
    base = normalized(original.astype(float))
    shoe = boots[i]
    if material == "grass":
        # Let the soft sole lead. The filtered original gives a hint of heel
        # weight underneath without masking the real blades.
        body = normalized(band(base, 55, 260))
        x = .70*shoe + .60*swishes[(i+2)%6] + .36*body
    elif material == "dirt":
        x = .94*shoe + .37*base
    else:
        x = .72*shoe + .72*base
    # Match the existing bus levels. Ease only the loudest peaks and leave
    # a sample of silence on both sides of every fixed-size animation cue.
    y = .81*np.tanh(normalized(x)*rms(original[:ACTIVE].astype(float))/(32768*.88))
    y *= np.clip(T/.002, 0, 1)*np.clip((.399-T)/.033, 0, 1)
    return np.rint(y*32767).astype("<i2")


def render(boot, grass):
    boots, swishes = layers(boot, grass)
    out = np.array([[mix(m, i, step(m, i), boots, swishes) for i in range(6)]
                    for m in MATERIALS])
    assert len({row.tobytes() for row in out.reshape(-1, CUT)}) == 36
    assert not out[:, :, (0, -1)].any()
    return out.astype("<i2").tobytes()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("boot", type=Path)
    parser.add_argument("grass", type=Path)
    args = parser.parse_args()
    pcm = render(args.boot, args.grass)
    scene = PLAYER.read_text(encoding="utf-8")
    # Only change the built-in stream, leaving player and collider edits intact.
    pattern = r'(\[sub_resource type="AudioStreamWAV" id="SoleContact"\]\n(?:[^\n]+\n)*?data = PackedByteArray\(")[A-Za-z0-9+/=]*("\))'
    encoded = base64.b64encode(pcm).decode("ascii")
    updated, count = re.subn(pattern, lambda m: m[1] + encoded + m[2], scene)
    if count != 1:
        raise ValueError("Expected a single SoleContact stream on the player")
    PLAYER.write_text(updated, encoding="utf-8")
