"""Measure evaluated Unreal poses in Development review_swordplay recordings.

Joint centres and a swept blade are proxies, not a vertex-level fit test.
Use the clean flank movie to review the silhouette, cloth and hands too.
"""
from dataclasses import dataclass
import math
from pathlib import Path
import sys


def subtract(a,b):
    return tuple(x-y for x,y in zip(a,b,strict=True))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b,strict=True))


def lerp(a,b,t):
    return tuple(x+(y-x)*t for x,y in zip(a,b,strict=True))


def segment(p,a,b):
    ab=subtract(b,a)
    t=dot(subtract(p,a),ab)/max(dot(ab,ab),.0001)
    return math.dist(p,lerp(a,b,min(1.,max(0.,t))))


@dataclass
class Sample:
    k: int
    action: int
    age: float
    start: float
    shown: bool
    points: list


def poses(text):
    clock={}
    trace=[]
    for row in text.splitlines():
        if 'SWORD_CLOCK ' in row:
            n,action,age,start=row.split('SWORD_CLOCK ')[1].split()
            clock[int(n)]=(int(action),float(age),float(start))
        if 'SWORD_FRAME ' in row:
            p=row.split('SWORD_FRAME ')[1].split()
            assert len(p)==72
            n=int(p[0])
            assert n==len(trace) and n in clock
            trace.append(Sample(n,*clock[n],bool(int(p[3])),
                                [tuple(map(float,p[i:i+3])) for i in range(6,len(p),3)]))
    assert len(trace)==len(clock) and trace
    return trace


def check_pose(trace):
    head=core=shield=floor=math.inf
    for frame in trace:
        a=frame.points
        pelvis,skull=a[1],a[3]
        hilt,tip,boss,normal=a[18:]
        if frame.action==12:
            # During an inverted roll even the head pivot clears the floor.
            assert skull[2]>23., (frame.k,skull)
        if not frame.shown or frame.action==12:
            continue
        assert abs(math.dist(hilt,tip)-81.45)<.08, frame.k
        centre=lerp(a[4],a[7],.5)
        head=min(head,segment(skull,hilt,tip))
        floor=min(floor,tip[2])
        # A conservative 2 cm sample along the full edge against a torso
        # capsule and the plane of the 56 cm round shield.
        for j in range(42):
            point=lerp(hilt,tip,j/41.)
            core=min(core,segment(point,pelvis,centre))
            v=subtract(point,boss)
            depth=dot(v,normal)
            radius=math.sqrt(max(0.,dot(v,v)-depth**2))
            shield=min(shield,math.hypot(max(0.,radius-28.),depth))
    assert head>17 and core>16 and shield>7.5 and floor>=2.9, (head,core,shield,floor)
    print(f'PASS {len(trace)} poses, blade clearances in cm against head {head:.1f}, '
          f'torso axis {core:.1f}, shield plane {shield:.1f}, floor {floor:.1f}')


def check_phrase(trace):
    # Use the timestamps of the pose actually applied to the visible mesh.
    # The input and targeting clocks can be one simulation tick further on.
    edge=[]
    for n,t in enumerate((.066,.092,.138,.28),1):
        rows=[r for r in trace if r.action==n]
        start=rows[0].start
        hit=min((r for r in rows if r.start==start),key=lambda r:abs(r.age-t))
        assert abs(hit.age-t)<.018
        assert hit.shown and hit.points[19][1]>100, (n,hit.k,hit.points[19])
        edge.append(start+t)
    assert all(abs(b-a-60/146)<.019 for a,b in zip(edge,edge[1:])),edge
    print('PASS four-cut rhythm 146 BPM, visible contacts in seconds',
          ' '.join(f'{t-edge[0]+.066:.3f}' for t in edge))


def check_leap(trace):
    leap=[r for r in trace if r.action==8]
    turns=[f for f in leap if .332<=f.age<=.847]
    angles=[math.atan2(dz,dy) for _,dy,dz in (subtract(f.points[19],f.points[18]) for f in turns)]
    rotation=sum(math.remainder(b-a,math.tau) for a,b in zip(angles,angles[1:]))/math.tau
    assert -3.15<rotation<-2.83,rotation
    crosses=[]
    for a,b in zip(turns,turns[1:]):
        z0,z1=a.points[19][2],b.points[19][2]
        if z0>=150>z1:
            crosses.append(a.age+(b.age-a.age)*(z0-150)/(z0-z1))
            axis=subtract(b.points[3],b.points[1])
            assert abs(axis[2])<math.hypot(*axis)*.4,axis
            assert min(b.points[j][2] for j in (12,13,16,17))>72
    assert len(crosses)==3,crosses
    assert all(abs(t-(.42+i*60/353))<.023 for i,t in enumerate(crosses)),crosses
    assert all(abs(b-a-60/353)<.012 for a,b in zip(crosses,crosses[1:])),crosses
    land=[f for f in leap if .94<f.age<1.005]
    assert len(land)>=3
    assert all(f.points[1][2]<68 and max(f.points[j][2] for j in (13,17))<8 for f in land)
    print(f'PASS reversed B-twist {abs(rotation):.2f} measured turns, 353 BPM downstrokes',
          ' '.join(f'{t:.3f}' for t in crosses),'and two-foot landing')


if __name__=='__main__':
    for path in sys.argv[1:]:
        rows=poses(Path(path).read_text(errors='replace'))
        check_pose(rows)
        if any(f.action==8 for f in rows) and any(f.action==4 for f in rows):
            check_phrase(rows)
        if any(f.action==8 for f in rows):
            check_leap(rows)
