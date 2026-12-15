"""Disposable four-process Godot run. Teleport between objectives, use normal host decisions."""
import time, os, sys
from pathlib import Path
import story_run as g
g.scene="fam1"
os.environ["GROUP_JOIN"]="1"
out=g.proof
send=g.command
expect=g.expect
party=g.four
def snap(key,eye=None,aim=None):
    (out/'record').write_text(key)
    # The software renderer may still be drawing the previous frame.
    until=time.monotonic()+50
    files=[]
    while time.monotonic()<until:
        files=sorted(p for p in out.glob(key+'-*.jpg') if p.stat().st_size>1000)
        if len(files)>=3:break
        time.sleep(.12)
    if not files:raise RuntimeError("No rendered frame for "+key)
    if eye:send('photo',key=key,eye=eye,aim=aim)
    else:
        import shutil
        shutil.copy(files[-2] if len(files)>1 else files[0],out/(key+'.jpg'))
    (out/'record').write_text('')
    h=expect()[1]
    print(key,h["day"],h["step"],h["wood"],h["stone"],h["ore"],h["heat"],h["near"],h["scene"],flush=True)
def start(day=3):
    for i in party:g.launch(i)
    expect(peers=len(party))
    send("jump_day",day=day)
    expect(day=day)
    time.sleep(1)
def third():
    start()
    snap('01-soot')
    send("next",party)
    h=expect()[1]
    x,z=h['forge']
    snap("01-step-front",[x,1.25,z+5.7],[x,.89,z+2])
    snap("01-step-side",[x+3.9,1.38,z+2.9],[x,.9,z+2])
    for id,eye in [('front',[x,3.7,z+9]),('side',[x+8,4,z+3])]:
        snap("02-ruin-"+id,eye,[x,1.5,z])
    for kind,material in [('pine','wood'),('boulder','stone')]:
        for _ in range(7):
            if expect()[1][material]>=h['cost']:break
            send('work',kind=kind,goal=h['cost'])
            print('gather',material,expect()[1][material])
    snap("02-band-front",[52,3,-1],[52,2,-10])
    snap("02-band-side",[44,3,-9],[52,2,-10])
    send("party",xy=[x,z+2.3])
    send('help',task='smith-build')
    expect(step=1)
    snap("03-smithy-front",[x,3.3,z+10],[x,2,z])
    snap("03-smithy-side",[x+9,3,z+4],[x,2,z])
    send('party',xy=[x+6,z+1])
    for i in range(5):
        send('help',party,task='smith-mine')
        time.sleep(.66)
        if expect()[1]['step']==2:break
    expect(step=2,ore=h['cost']//2)
    snap("04-ore",[x+11,3.5,z+6],[x+6,1,z+1])
    send('party',xy=[x-3,z+4])
    snap("04-outcrop-front",[x+6,1.37,z+5],[x+6,.54,z+1])
    snap("04-outcrop-side",[x+10,1.6,z+1.3],[x+6,.54,z+1])
    snap('04-bellows-front',[x+1.7,1.6,z+3.1],[x+1.7,.96,z+.7])
    snap('04-bellows-side',[x+4,1.6,z+1.2],[x+1.7,.96,z+.7])
    send('party',xy=[x+1.8,z+1.45])
    for i in range(9):
        send('help',party,task='smith-pump')
        time.sleep(.68)
        if expect()[1]['step']==3:break
    expect(step=3)
    snap('05-trio')
    send('next',party)
    send('party',xy=[0,6])
    send('age',seconds=68)
    expect(phase='night')
    snap('06-night',[1.4,2.1,6],[0,1,0])
    snap('06-bass-front',[-1,1.7,.35],[2,1,-1.5])
    snap('06-bass-side',[3.7,1.5,1],[2,1,-1.5])
    snap('07-mail',[44,1.9,12],[44,1.5,9])
    snap('07-mail-side',[46,1.88,9.5],[44,1.48,9])
    snap('07-fire',[x+3,2,z+6],[x+.55,1,z])
    send('party',xy=[0,0],radius=3)
    g.sleep(3)
    expect(day=4)
    snap('08-morning')

def run():
    third()
    g.stop()
    for seat in party:g.launch(seat)
    expect(day=4,peers=4,ore=h['cost']//2)
    print('PASS restart')
    g.stop()
def execute(fn):
    try:fn()
    finally:
        for child in g.children.values():
            if child.poll() is None:child.kill()
if __name__=="__main__":execute(run)
