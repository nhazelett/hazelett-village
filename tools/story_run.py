"""Drive separate game processes. Player one renders, guests use the same scene headless."""
import json
import os
import subprocess
import time
from pathlib import Path

proof = Path(os.environ["PROOF"])
children = {}
serial = 0
scene = "st1b"
four = [1,2,3,4]

def launch(seat):
    state = proof/f"state-{seat}.json"
    state.unlink(missing_ok=True)
    profile = Path(os.environ["RUNNER_TEMP"])/"story-profiles"/str(seat)
    profile.mkdir(exist_ok=True,parents=True)
    args = ["--headless"] if seat!=1 else ["--display-driver","x11","--windowed","--resolution","960x540","--rendering-method","gl_compatibility"]
    if os.name=="nt" and seat==1:
        args=args[2:]
    args += ["--audio-driver","Dummy","--max-fps","30","--path","game",f"res://tests/network/{scene}.tscn",
             "--","--dev",f"--instance={seat}"]
    if os.getenv("TRIAL_GATES"):args.append("--story-gates="+os.environ["TRIAL_GATES"])
    with (proof/f"player-{seat}.log").open("a") as log:
        children[seat] = subprocess.Popen([os.environ.get("GODOT","godot"),*args],env=dict(os.environ,XDG_DATA_HOME=str(profile),APPDATA=str(profile),LOCALAPPDATA=str(profile)),stdout=log,stderr=subprocess.STDOUT)
    if seat==1 or not os.environ.get("GROUP_JOIN"):expect([seat])

def expect(seats=None, **wanted):
    seats = seats or list(children)
    start = time.monotonic()
    while time.monotonic()-start < (18 if 'scene' in wanted else 75):
        got = {}
        for seat in seats:
            file = proof/f"state-{seat}.json"
            if children[seat].poll() is not None:
                raise RuntimeError(f"Player {seat} exited early")
            if file.exists():
                try:got[seat] = json.loads(file.read_text())
                except (FileNotFoundError,PermissionError):continue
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
    for attempt in range(100):
        try:
            tmp.replace(proof/"command.json")
            break
        except PermissionError:
            if attempt==99:raise
            time.sleep(.015)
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

def run():
    for seat in four:
        launch(seat)
    shot("01-morning",1,"morning")
    command("finish")
    command("age",seconds=720)
    shot("02-midday",1,"midday",1)
    stop()
    for seat in four:
        launch(seat)
    shot("03-resumed",1,"midday",1)
    command("finish")
    command("finish")
    shot("04-moon",1,"afternoon",3)
    command("finish")
    shot("05-dusk",1,"dusk")
    command("age",seconds=660)
    shot("06-night",1,"night")
    sleep(1)
    shot("07-morning",2,"morning")
    command("age",seconds=135)
    expect(welcome=False)
    command("quit",[4])
    expect(peers=3)
    command("finish")
    launch(4)
    shot("08-late-join",2,"midday",1)
    command("finish")
    command("finish")
    shot("09-moon",2,"afternoon",3)
    command("finish")
    shot("10-dusk",2,"dusk")
    command("age",seconds=70)
    shot("11-night",2,"night")
    sleep(2)
    expect(welcome=False)
    shot("12-morning",3,"timed")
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
