"""Cut the two Godot takes at actual damage ticks. Never interpolate poses."""
import base64
import os
from pathlib import Path
import re
import subprocess

PROOF = Path("proof")
ROOT = Path(os.environ["RUNNER_TEMP"])
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
parts = []


def ff(*args):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-filter_complex_threads", "2",
                    *map(str, args)], check=True)


def label(words, x, y, size, color="fff7db"):
    return (f"drawtext=fontfile={FONT}:text='{words}':x={x}:y={y}:"
            f"fontsize={size}:fontcolor=0x{color}")


def pair(mode, title, contacts=None):
    inputs, filters = [], []
    names = [f"old-{mode}", f"mossback-{mode}"]
    count = 38 if contacts else max(len(list((ROOT / d).glob("*.png"))) for d in names)
    speed = 4 if contacts else 1
    for i, name in enumerate(names):
        start = contacts[i]-15 if contacts else 0
        inputs.extend(["-framerate", "60", "-start_number", start, "-i", ROOT / name / "%04d.png"])
        filters.append(f"[{i}:v]trim=end_frame={count},setpts={speed}*(PTS-STARTPTS),"
                       f"fps=60,tpad=stop_mode=clone:stop={count},trim=end_frame={count*speed},"
                       f"scale=960:540,setsar=1[v{i}]")
    stamp = "CONTACT ALIGNED    /    0.25x" if contacts else "REAL TIME    /    60 FPS"
    overlay = ["[v0][v1]hstack,pad=1920:664:0:62:0x153534",
               "drawbox=x=958:y=62:w=4:h=540:color=0x153534:t=fill",
               label("BEFORE", 35, 15, 30), label("AFTER", 995, 15, 30, "ffd47d"),
               label(title, 35, 617, 29),
               label(stamp, "w-text_w-35", 620, 24, "ffd47d")]
    if contacts:
        overlay.append("drawbox=x=0:y=602:w=1920:h=4:color=0xffd47d:t=fill:enable='between(n,60,63)'")
    filters.append(",".join(overlay) + "[out]")
    name = ROOT / f"part-{len(parts)}.mp4"
    ff(*inputs, "-filter_complex", ";".join(filters), "-map", "[out]", "-an",
       "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", 17, "-preset", "veryfast", name)
    parts.append(name)


def hits(name):
    log = (PROOF / f"{name}.log").read_text()
    return [int(v) for v in re.findall(r"^CONTACT (\d+) ", log, re.M)]


pair(0, "Sweep   /   Backhand   /   Overhead   /   Ground slam")
pair(1, "Parry   /   Uppercut")
for mode, titles in enumerate([["Sweep", "Backhand", "Overhead", "Ground slam"], ["Uppercut"]]):
    old, new = hits(f"old-{mode}"), hits(f"mossback-{mode}")
    assert len(old) == len(new) == len(titles)
    for idx, title in enumerate(titles):
        pair(mode, title, (old[idx], new[idx]))

playlist = ROOT / "parts.txt"
playlist.write_text("".join(f"file '{name}'\n" for name in parts))
ff("-f", "concat", "-safe", 0, "-i", playlist, "-c", "copy",
   "-movflags", "+faststart", PROOF / "Hammer-Before-After.mp4")

# Small visual check for reviewers reading the Actions log. Top to bottom
# shows the sweep, backhand and overhead ten physics ticks past impact.
sheet = PROOF / "Follow-through.jpg"
ff(*[arg for part in parts[2:5] for arg in ("-ss", "1.667", "-i", part)],
   "-filter_complex", "[0:v][1:v][2:v]vstack=inputs=3,scale=1080:-2[out]",
   "-map", "[out]", "-frames:v", "1", "-q:v", "3", sheet)
encoded = base64.b64encode(sheet.read_bytes()).decode()
for pos in range(0, len(encoded), 3500):
    print("A28_PREVIEW", encoded[pos:pos+3500])
