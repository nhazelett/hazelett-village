"""Drive separate game processes. Player one renders, guests use the same scene headless."""
import json
import os
import subprocess
import time
from pathlib import Path

proof = Path(os.environ["PROOF"])
children = {}
serial = 0
scene = "st2"
four = [1,2,3,4]

def launch(seat):
    state = proof/f"state-{seat}.json"
    state.unlink(missing_ok=True)
    profile = Path(os.environ["RUNNER_TEMP"])/"story-profiles"/str(seat)
    profile.mkdir(exist_ok=True,parents=True)
    args = ["--headless"] if seat!=1 else ["--display-driver","x11","--windowed","--resolution","960x540","--rendering-method","gl_compatibility"]
    args += ["--audio-driver","Dummy","--max-fps","30","--path","game",f"res://tests/network/{scene}.tscn",
             "--","--dev",f"--instance={seat}"]
    with (proof/f"player-{seat}.log").open("a") as log:
        children[seat] = subprocess.Popen(["godot",*args],env=dict(os.environ,XDG_DATA_HOME=str(profile)),stdout=log,stderr=subprocess.STDOUT)
    expect([seat])

def expect(seats=None, **wanted):
    seats = seats or list(children)
    start = time.monotonic()
    while time.monotonic()-start < 55:
        got = {}
        for seat in seats:
            file = proof/f"state-{seat}.json"
            if children[seat].poll() is not None:
                raise RuntimeError(f"Player {seat} exited early")
            if file.exists():
                got[seat] = json.loads(file.read_text())
        if len(got)==len(seats) and all(all(row.get(k)==v for k,v in wanted.items()) for row in got.values()):
            return got
        time.sleep(.1)
    raise AssertionError((wanted,got))

def command(action,seats=None,**values):
    global serial
    serial += 1
    seats = seats or [1]
    tmp = proof/"command.tmp"
    tmp.write_text(json.dumps(dict(values,action=action,seats=seats,serial=serial)))
    tmp.replace(proof/"command.json")
    if action!="quit":
        return expect(seats,ready=serial)
    for seat in seats:
        assert children[seat].wait(timeout=25)==0
        del children[seat]
    (proof/"command.json").unlink()

def stop():
    guests = [seat for seat in children if seat!=1]
    if guests:
        command("quit",guests)
        expect(peers=1)
    command("quit")

def shot(key,day,phase,step=None):
    states = expect(day=day,phase=phase,peers=len(children),**({} if step is None else {"step":step}))
    print("STORY PASS",key,states,flush=True)
    command("shot",key=key)
    assert (proof/f"{key}.jpg").stat().st_size>10000

def sleep(day):
    command("bed",[1,2,3])
    expect(day=day,beds=3)
    print("STORY PASS three still waiting",day,flush=True)
    command("bed",[4])
    expect(day=day+1,beds=0)

def move(seat, xy, task=None):
    actor = expect([seat])[seat]["actor"]
    command("move", actor=actor, xy=xy, where="flag" if xy is None else "")
    if task:
        expect([seat],near=task)

def focus(xy,offset=(-8,6,8)):
    command("camera",xy=xy,offset=offset)

def run():
    for seat in four:
        launch(seat)
    command("morning")
    command("age",seconds=150)
    expect(day=2,welcome=False,peers=4)
    focus([52,-9])
    shot("01-staked",2,"morning")
    move(1,None)
    command("help")
    shot("02-claimed",2,"midday",1)
    command("stock",wood=22,stone=6)
    move(2,[27,-4.5],"job-post")
    command("help",[2])
    expect(carry=True)
    focus([27,-4.5],[-3,2,4])
    command("shot",key="03-carried")
    move(2,[49,-6.5],"job-frame")
    command("help",[2])
    expect(step=1,wood=22,carry=True)
    command("stock",wood=35,stone=6)
    time.sleep(.7)
    command("help",[2])
    expect(step=2,wood=12,band=2,carry=False)
    focus([52,-9])
    shot("04-band-frame",2,"midday",2)
    stop()
    for seat in four:
        launch(seat)
    expect(step=2,wood=12,band=2,peers=4)
    focus([46,11],[-4,3,-5])
    move(3,[46,9],"job-wall")
    command("help",[3],request="begin")
    expect(brace=True)
    command("help",[3],request="cancel")
    expect(brace=False,step=2,wood=12)
    time.sleep(.8)
    command("help",[3],request="begin")
    expect(brace=True)
    command("shot",key="05-brace")
    command("age",seconds=3)
    command("help",[3],request="finish")
    expect(step=3,wood=0,stone=0,cottage=1)
    focus([46,12],[-6,6,-7])
    shot("06-cottage-staked",2,"afternoon",3)
    focus([0,0],[-7,11,10])
    for i, xy in enumerate([[-5,-5],[5,-5],[5,5],[-5,5]]):
        move(i+1,xy,f"job-pin{i}")
        command("help",[i+1])
        expect(pins=(1<<(i+1))-1)
    expect(letter=True)
    shot("07-bunting",2,"dusk",4)
    focus([27.8,1.5],[1.6,1,3])
    command("shot",key="08-letter")
    command("age",seconds=70)
    focus([-2,2],[-3,2,5])
    shot("09-sleepy",2,"night")
    for seat, xy in enumerate([[-1,-2],[1,-2],[2,0],[-1,0]],1):
        move(seat,xy,"bed")
    sleep(2)
    expect(day=3,band=3,cottage=1,letter=True)
    focus([52,-9])
    shot("10-band-walls",3,"timed")
    # Render just the later models. The story and save stop at day three.
    for day, xy, stage in [(4,[52,-9],"band-roof"),(5,[46,12],"cottage-frame"),
                            (6,[46,12],"cottage-walls"),(7,[46,12],"cottage-roof")]:
        command("preview",day=day)
        focus(xy,[-6,6,8 if day==4 else -8])
        command("shot",key="preview-"+stage)
    stop()

if __name__=="__main__":
    try:
        run()
    finally:
        for p in children.values():
            if p.poll() is None:
                p.terminate()
        for log in sorted(proof.glob("player-*.log")):
            content = log.read_text(errors="replace")
            if children or "ERROR:" in content:
                print(log.name, content[-1700:])
                for line in content.splitlines():
                    if "ERROR:" in line:
                        print(line)
    for log in proof.glob("player-*.log"):
        assert "ERROR:" not in log.read_text(errors="replace"),log
