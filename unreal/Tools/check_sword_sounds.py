"""Find the actual attack transients in the 60 Hz private mixer recording."""
import argparse
from pathlib import Path
import wave

import numpy as np

HZ = 16000


def mono(file, pitch=1.0):
    with wave.open(str(file), 'rb') as w:
        assert w.getsampwidth() == 2
        data = np.frombuffer(w.readframes(w.getnframes()), dtype='<i2')
        signal = data.reshape(-1, w.getnchannels()).mean(axis=1)
        step = w.getframerate() * pitch / HZ
    samples = np.interp(np.arange(0, len(signal), step), np.arange(len(signal)), signal)
    # De-emphasize the low notes of the changing forest score.
    freq = np.fft.rfftfreq(len(samples), 1 / HZ)
    return np.fft.irfft(np.fft.rfft(samples) * np.minimum(1, freq / 1050), len(samples))


def locate(mix, source, frame):
    expected = round(frame * HZ / 60)
    start = expected - HZ // 6
    window = mix[start:expected + HZ // 6 + len(source)]
    # Normalize at every offset so a louder impact cannot win on volume.
    n = len(source)
    sums = np.r_[0., np.square(window).cumsum()]
    power = (sums[n:] - sums[:-n]) * np.square(source).sum()
    match = np.correlate(window, source, 'valid') / np.sqrt(np.maximum(1., power))
    best = int(np.argmax(match))
    return (start + best) * 60 / HZ, match[best]


def check(directory, pair, parry):
    # Scripted review shots 3 and 5. Compare each *first* use to the frame
    # on which the action issued the cue, including both shield contacts.
    cases = [
        (pair, [('SilkCut', 1.048, 37), ('CrossWind', 1.096, 60),
                ('FalconDive', 1.048, 105), ('BoughCrack', 1., 114)]),
        (parry, [('ShieldStars', 1., 89), ('SilverSlip', 1., 139), ('ShieldStars', 1., 243)]),
    ]
    misses = []
    for path, cues in cases:
        mix = mono(path)
        for name, pitch, frame in cues:
            heard, similarity = locate(mix, mono(directory / (name + '.wav'), pitch), frame)
            print(f'{name} expected {frame}, heard {heard:.2f}, match {similarity:.3f}')
            if similarity < .17 or abs(heard - frame) > 3:
                misses.append((name, frame, round(heard, 2)))
    assert not misses, misses
    print('PASS first blade, impact, parry, dodge and repeated parry within three frames of their cues')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='Generated sword WAV directory')
    parser.add_argument('pair', type=Path, help='Shot 3 Swordplay.wav')
    parser.add_argument('parry', type=Path, help='Shot 5 Swordplay.wav')
    options = parser.parse_args()
    check(options.directory, options.pair, options.parry)
