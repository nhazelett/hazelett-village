"""Check sword.log from a complete review_swordplay.py --render take.

Run after the usual timing, grip and contact checks. Counts sample the
game thread after actor updates, not pixels or time to the display.
"""
import argparse
from pathlib import Path
import re
from typing import NamedTuple


class Light(NamedTuple):
    frame: int
    strips: int
    echoes: int
    sheet: int
    quads: int
    wisps: int
    stones: int
    guards: int
    parries: int
    cuts: int
    waves: int
    slams: int
    lamps: int

    def visible(self):
        # The mint curl uses quads in the shared sheet. A heavy wave
        # belongs to the wave pool. Neither needs a second component.
        return (self.strips+self.echoes+self.sheet+self.stones+self.guards+
                self.parries+self.cuts+self.waves+self.lamps)


def check(text):
    command=next(s for s in text.splitlines() if 'LogInit: Command Line:' in s)
    assert '-SwordTrace' in command and '-SwordStop=' not in command and '-FPS=60' in command
    shot=int(re.search(r'-SwordStudy=(\d+)',command)[1])
    count=int(re.search(r'SWORD_REVIEW frames=(\d+)',text)[1])
    rows=[Light(*map(int,s.split())) for s in re.findall(r'SWORD_LIGHT ([^\r\n]+)',text)]
    views=[tuple(map(float,s.split())) for s in re.findall(r'SWORD_VIEW ([^\r\n]+)',text)]
    assert len(rows)==len(views)==count and count>0,(len(rows),len(views),count)
    assert all(r.frame==v[0]==k for k,(r,v) in enumerate(zip(rows,views,strict=True)))
    assert all(0<=r.wisps<=r.quads<=192*r.sheet and 0<=r.slams<=r.waves for r in rows)
    peak=max(r.visible() for r in rows)
    print(f'Take {shot}, {count} frames, peaks {peak} visible components, '
          f'{max(r.quads for r in rows)} nontransparent quads')
    if '-SwordBare' in command:
        assert peak==0
        print('PASS no sword light with --bare')
        return

    widths=[(int(k),int(action),float(cm)) for k,action,cm in
            re.findall(r'SWORD_WIDTH (\d+) (\d+) ([\d.]+)',text)]
    flakes=[tuple(map(int,s.split())) for s in re.findall(r'SWORD_FLAKES ([^\r\n]+)',text)]
    assert all(0<=k<count and rows[k].strips for k,_,_ in widths)
    assert all(0<=k<count and rows[k].stones and 0<=bark+leaves<=40 for k,leaves,bark in flakes)
    if shot in (1,2,17,18,21,22,24,25):
        moves=(1,6,8) if shot>=24 else (1,2,3,4,8,6) if shot>=21 else (1,2,3,4,8) if shot>=17 else range(1,9)
        for action in moves:
            wide=[cm for _,move,cm in widths if move==action and cm>=22.]
            assert len(wide)>=3,(shot,action,len(wide))
        assert not flakes
        print('PASS a lit band at least 22 cm wide on every swing, no wood on misses')
    if shot in (3,4,7,8):
        assert any(bark>=8 and leaves>=4 for _,leaves,bark in flakes)
        print('PASS bark and leaves share the 40-piece pool')
        k,=[int(v[0]) for v in views if v[3]==6 and v[4]==0.]
        hold=rows[k+1:k+26]
        assert len(hold)==25 and all(r.strips and r.cuts and r.quads for r in hold),hold
        assert len({r.quads for r in hold})>=5
        print('PASS bright edge and changing sparks throughout the heavy hold')
    if shot in (13,14):
        assert not flakes

    def response(label,field,cues):
        # Count each onset once. A wave that outlives its spawning tick
        # is a single response, as is a heavy that hits two targets.
        starts=[r.frame for r in rows if getattr(r,field) and
                (not r.frame or not getattr(rows[r.frame-1],field))]
        assert len(starts)==len(cues) and all(0<=j-i<=1 for i,j in zip(cues,starts,strict=True)),(label,cues,starts)
        if cues:
            print(f'PASS {label} confirmations {cues}, first visible frames {starts}')

    response('Heavy','slams',[int(v[0]) for v in views if v[3]==6 and v[4]==0.])
    response('Parry','parries',[int(v[0]) for v in views if v[1]==5 and v[2]==0.])
    rolls=[int(v[0]) for v in views if v[1]==9 and v[2]==0.]
    safe=[tuple(map(int,s.split())) for s in re.findall(r'SWORD_ROLL ([^\r\n]+)',text)]
    assert [k for k,_ in safe]==rolls
    response('Perfect roll','wisps',[k for k,perfect in safe if perfect])
    if shot in (28,29):
        assert len(rolls)==1
        mint=[r for r in rows if r.wisps]
        if shot==29:
            assert len(mint)>=14 and max(r.wisps for r in mint)==44
        else:
            assert not mint
        print('PASS early roll stays quiet' if shot==28 else 'PASS mint strokes for the counter window')
    if 13<=shot<=16:
        parry=shot>=15
        rims=[tuple(map(float,s.split())) for s in re.findall(r'SWORD_RIM ([^\r\n]+)',text)]
        radii=[cm for k,turned,cm in rims if cm>0 and turned==parry]
        if parry:
            assert len(radii)>=12 and max(radii)>108 and radii[0]<65,radii
        else:
            assert len(radii)>=6 and radii[0]>49 and min(radii)<39,radii
        print('PASS shield light, bright radius in cm',round(radii[0]),round(min(radii)),round(max(radii)))
    if shot in (13,14):
        response('Block','guards',[int(v[0]) for v in views if v[1]==4 and v[2]==0.])
        assert not any(r.cuts or r.slams for r in rows)
    if shot in (1,2,9,10):
        assert any(r.strips for r in rows)
        assert not any(r.cuts or r.guards or r.parries or r.slams for r in rows)
        print('PASS miss has a trail and no hit streak, rim or heavy wave')
    assert rows[-1].visible()==0,rows[-1]
    print('PASS all visible sword effects cleared by the end of the take')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('log',type=Path)
    check(parser.parse_args().log.read_text(errors='replace'))
