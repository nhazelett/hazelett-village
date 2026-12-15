"""Four-player opening on a fresh profile, restart, and eight seats on the same save."""
from contextlib import contextmanager
from pathlib import Path
import json
import os
import shutil
import subprocess
import time
import traceback
import story_run as game

game.scene = "fam1"
out = game.proof
frames = Path(os.environ["FRAMES"])
four = game.four
send, expect = game.command, game.expect
report = []
bugs = []
record = out / "record"

def stills(key):
    return sorted(frames.glob(key+"-*.jpg"))

def video(key):
    pics = stills(key)
    assert pics, key
    review = pics[-1]
    if key=="01-porch":
        review = pics[min(len(pics)-1,5)]
    shutil.copy(review,out/(key+".jpg"))
    # Sample the entire step into 2-8 seconds in chronological order.
    roll = frames / "roll"
    roll.mkdir(exist_ok=True)
    for f in roll.glob("*.jpg"):
        f.unlink()
    n = min(40,len(pics))
    for i in range(n):
        os.link(pics[round(i*(len(pics)-1)/max(1,n-1))],roll/f"{i:03}.jpg")
    subprocess.run(["ffmpeg","-loglevel","error","-framerate",str(min(5,n/2)),
                    "-i",str(roll/"%03d.jpg"),"-c:v","libx264","-preset","veryfast",
                    "-crf","19","-pix_fmt","yuv420p","-r","15","-movflags","+faststart",
                    str(out/(key+".mp4"))],check=True)

def save_report():
    (out/"steps.md").write_text("| Step | Result | Seconds | Failure log |\n|---|---|---:|---|\n"+"\n".join(report)+"\n")

@contextmanager
def step(key, optional=False):
    start = time.monotonic()
    record.write_text(key)
    failed = ""
    try:
        yield
    except Exception as error:
        failed = f"{type(error).__name__} {str(error)[:250]}".replace("|","/")
        traceback.print_exc()
        if not optional:
            raise
        bugs.append(key)
    finally:
        seconds = time.monotonic()-start
        time.sleep(1.5)
        record.write_text("")
        time.sleep(.25)
        if stills(key):
            video(key)
        elif not failed:
            raise AssertionError("No camera frames for "+key)
        line = f"| {key} | {'FAIL' if failed else 'PASS'} | {seconds:.1f} | {failed} |"
        report.append(line)
        save_report()
        print("FAM",line,flush=True)

def host():
    return expect([1])[1]

def move(x,z):
    send("move",xy=[x,z])

def piece(kind,x,z,anchor="",height=0):
    old = host()["built"]
    now = send("piece",piece=kind,xy=[x,z],anchor=anchor,height=height)[1]
    fresh = set(now["built"])-set(old)
    assert len(fresh)==1, (kind,now["hint"],now["at"],now["wood"],now["stone"],old)
    key = fresh.pop()
    assert now["built"][key]==kind
    return key

def bundle(kind,goal):
    material = "wood" if kind=="pine" else "stone"
    got = host()[material]
    for batch in range(6):
        if got>=goal:
            break
        got = send("work",kind=kind,goal=goal)[1][material]
        print("FAM round",kind,batch,got,flush=True)
    assert got>=goal, (kind,goal,got)
    expect(**{material:got})

def bedtime(day):
    send("home")
    expect(day=day,phase="night",near="bed")
    game.sleep(day)

def snapshot():
    return {i:{k:r[k] for k in ["actor","look","name","built","claims","wood","stone","food","gear","lit",
                                      "park","spawn","letter","pins","day","band","cottage","index"]}
            for i,r in expect(four,peers=4).items()}

def run():
    with step("01-porch"):
        for seat in four:
            game.launch(seat)
        initial = expect(day=1,peers=4,gates=True)
        assert len({r["name"] for r in initial.values()})==4,initial
        assert len({json.dumps(r["look"],sort_keys=True) for r in initial.values()})==4,initial
        assert all("FAM porch" in (out/f"player-{seat}.log").read_text() for seat in four)
    with step("02-bramble"):
        send("site")
        expect([1],near="bramble")
        send("help")
        expect(index=0)
    with step("03-wood"):
        bundle("pine",26)
        expect(index=1)
    with step("04-stone"):
        bundle("boulder",14)
    with step("05-wall"):
        move(10,13)
        floor = piece("floor",10,8)
        wall = piece("wall",9,8,floor)
    with step("06-cabin"):
        piece("wall",11,8,floor)
        piece("wall",10,7,floor)
        opening = piece("doorway",10,9,floor)
        piece("flat_roof",10,8,wall,2.6)
        piece("door",10,9,opening)
        expect(index=2)
        assert len(host()["spawn"])==3
    with step("07-garden"):
        move(18,14)
        bed = piece("garden_bed",18,10)
        expect(index=3)
    with step("08-plant"):
        send("seed")
        assert host()["seeds"], "no seeds found in meadow"
        move(18,12)
        send("crop",id=bed,harvest=False)
        expect(planted=1)
    with step("09-road"):
        for index,(x,z) in enumerate(host()["road"]):
            move(x,z+3.5)
            piece("hanging_lantern",x,z)
            expect(lit=index+1)
        expect(index=4,phase="dusk")
    with step("10-first-fire"):
        for seconds in [6,7,7,9,35]:
            send("age",seconds=seconds)
            time.sleep(.6)
        move(0,5)
        expect(phase="night")
    with step("11-morning"):
        bedtime(1)
        expect(day=2,phase="morning")
    with step("12-homestead"):
        send("age",seconds=140)
        expect(welcome=False)
        send("claim")
        expect(step=1)
        assert host()["claims"]
    with step("13-harvest"):
        move(18,12)
        send("crop",id=bed,harvest=True)
        expect(planted=0)
        assert host()["food"]>=3
    with step("14-more-wood"):
        bundle("pine",35)
    with step("15-band-house"):
        move(27,-4.5)
        send("help")
        expect(carry=True)
        move(49,-6.5)
        send("help")
        expect(step=2,band=2)
    with step("16-cottage"):
        send("age",seconds=70)
        move(46,9)
        send("align",yaw=3.14159)
        expect(mayor=True)
        send("hold")
        expect(step=3,cottage=1)
        send("release")
    with step("17-rack",optional=True):
        move(73.9,11.8)
        send("gear")
        assert host()["gear"]["pick"]=={"whole":5},host()["gear"]
    for i,species in enumerate(["hare","boar"],18):
        with step(str(i)+"-"+species,optional=True):
            result = send("fight",species=species)[1]["battle"]
            print("FAM duel",result)
            assert result.get("after",999)<result.get("before",0) and result["hits"]>0,result
    with step("20-gate",optional=True):
        send("trail")
        x,z = host()["at"]
        print("FAM gate position",x,z,flush=True)
        assert abs(x+244)<5 and abs(z-32)<2,(x,z,host()["open"])
    with step("21-bunting"):
        for i in [0,1,2,3]:
            send("pin",i=i)
            expect(pins=(1<<(i+1))-1)
        expect(letter=True,phase="dusk")
    with step("22-band-night"):
        move(0,5)
        for seconds in [12,12,12,12,10,6]:
            send("age",seconds=seconds)
            time.sleep(.8)
        expect(day=2,phase="night")
    with step("23-day-three"):
        bedtime(2)
        expect(day=3,phase="morning",cottage=1,band=3)
        saved = snapshot()
        (out/"saved.json").write_text(json.dumps(saved,indent=2))
    with step("24-restart",optional=True):
        game.stop()
        for seat in four:
            game.launch(seat)
        restored = snapshot()
        (out/"restored.json").write_text(json.dumps(restored,indent=2))
        differences = [(i,k,saved[i][k],restored[i][k]) for i in four for k in saved[i] if saved[i][k]!=restored[i][k]]
        assert not differences,differences
    with step("25-eight"):
        send("age",seconds=105)
        move(0,6)
        for seat in range(5,9):
            game.launch(seat)
        expect(peers=8,day=3,letter=True,pins=15,built=saved[1]["built"],claims=saved[1]["claims"])
    with step("26-goodbyes"):
        send("quit",[5,7])
        expect(peers=6)
        send("quit",[6,8])
        expect(peers=4,day=3,letter=True,pins=15,built=saved[1]["built"])
    game.stop()

if __name__=="__main__":
    try:
        run()
    finally:
        for child in game.children.values():
            if child.poll() is None:
                child.terminate()
        errors = []
        for log in sorted(out.glob("player-*.log")):
            content = log.read_text(errors="replace")
            if game.children or "ERROR:" in content:
                print(log.name,content[-1150:])
            errors.extend(l for l in content.splitlines() if "ERROR:" in l)
        print("FAM findings",bugs,errors[:8])
    assert len(report)==26 and not errors,errors
    for clip in sorted(out.glob("*.mp4")):
        duration = float(subprocess.check_output(["ffprobe","-v","error","-show_entries",
                         "format=duration","-of","csv=p=0",str(clip)]))
        assert duration>=1.8, (clip,duration)
    assert not bugs, bugs
    assert len(list(out.glob("*.mp4")))==26 and len(list(out.glob("*.jpg")))==26
