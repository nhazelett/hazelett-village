"""Mux the original call stems with the fixed-step review render."""
from pathlib import Path
from subprocess import run
import sys

root = Path(sys.argv[1])
args = ["ffmpeg", "-loglevel", "error", "-y", "-framerate", "24", "-i", str(root / "%04d.png")]
filters = []
for i, cue in enumerate((root / "calls.txt").read_text().splitlines(), 1):
    name, offset, db = cue.rsplit(" ", 2)
    args.extend(["-i", name])
    filters.append(f"[{i}:a]volume={db}dB,adelay={round(float(offset)*1000)}:all=1[v{i}]")
voices = "".join(f"[v{i+1}]" for i in range(len(filters)))
mix = f"{voices}amix=inputs={len(filters)}:normalize=0,apad,atrim=duration=30,afade=t=out:st=28:d=2[a]"
run(args + ["-filter_complex", ";".join(filters+[mix]), "-map", "0:v", "-map", "[a]",
            "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
            "-c:a", "aac", "-ar", "48000", "-b:a", "128k", sys.argv[2]], check=True)
