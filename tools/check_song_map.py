"""Check mapped attacks against the recordings. Requires FFmpeg and NumPy."""
import json
from pathlib import Path
import subprocess
import sys

import numpy as np

GAME = Path(__file__).resolve().parents[1] / "game"


def attacks(path):
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path), "-ac", "1",
        "-ar", "16000", "-f", "f32le", "-",
    ])
    # 30 ms windows, 10 ms hop. Count rises in each frequency band so
    # a new pitch over a sustained bow can register without a volume jump.
    samples = np.frombuffer(raw, dtype="<f4")
    frames = np.lib.stride_tricks.sliding_window_view(samples, 480)[::160]
    power = abs(np.fft.rfft(frames * np.hanning(480))) ** 2
    bands = np.log1p(power[:, :120].reshape(len(frames), 40, 3).sum(axis=2))
    rise = np.maximum(bands[2:] - bands[:-2], 0).sum(axis=1)
    # Compare each attack with its local floor. The accompaniment is much
    # quieter than the leads. Keep only the strongest rise in 110 ms.
    view = np.lib.stride_tricks.sliding_window_view
    floor = np.median(view(np.pad(rise, 25), 51), axis=1)
    peaks = np.flatnonzero((rise == view(np.pad(rise, 5), 11).max(axis=1))
                           & (rise > np.maximum(.1, 2 * floor)))
    return peaks * .010 + .025


def main(song):
    data = json.loads((GAME / "world/data/songs" / (song + ".json")).read_text())
    for part, track in data.items():
        if not isinstance(track, dict) or "notes" not in track:
            continue
        found = attacks(GAME / "audio/music" / f"{song}_{part}.ogg")
        notes = track["notes"]
        count = sum(bool(np.any(np.round(abs(found - t), 6) <= .060)) for t in notes)
        print(f"{part}: {count}/{len(notes)} mapped notes within 60 ms "
              f"({count / len(notes):.1%}, {len(found)} detected onsets)")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "two_old_friends")
