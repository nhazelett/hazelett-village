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
    yaw: float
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
            trace.append(Sample(n,*clock[n],bool(int(p[3])),float(p[4]),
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
        assert frame.shown, frame.k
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
    check_roll(trace)


def check_roll(trace):
    roll=[f for f in trace if f.action==12]
    if not roll:
        return
    blade=rim=toes=math.inf
    for f in roll:
        a=f.points
        base,point,boss,normal=a[18:22]
        toes=min(toes,a[13][2],a[17][2])
        for j in (10,11,12,14,15,16):
            for n in range(23):
                near=lerp(a[j],a[j+1],n/22)
                blade=min(blade,segment(near,base,point))
                v=subtract(near,boss)
                depth=dot(v,normal)
                radius=math.sqrt(max(0.,dot(v,v)-depth**2))
                rim=min(rim,math.hypot(max(0.,radius-28.),depth))
    assert blade>13 and rim>11 and toes>1., (blade,rim,toes)
    support=[f for f in roll if .185<=f.age<=.275]
    assert support
    bank=max(f.points[7][2]-f.points[4][2] for f in support)
    clearance=min(f.points[3][2]-min(f.points[j][2] for j in (4,5)) for f in support)
    assert bank>22 and clearance>8, (bank,clearance)
    print(f'PASS roll on right arm, head above support by {clearance:.1f} cm, '
          f'blade and rim clear of leg axes by {blade:.1f} and {rim:.1f} cm')


def check_grips(text,trace,stances=False):
    rows=[tuple(map(float,s.split('SWORD_GRIP ')[1].split()))
          for s in text.splitlines() if 'SWORD_GRIP ' in s]
    assert len(rows)==len(trace)
    for f,row in zip(trace,rows,strict=True):
        assert len(row)==11 and all(map(math.isfinite,row)), (f.k,row)
        k,r,axis,bend,l,bar,wrist,rim,pommel,shown,curl=row
        assert f.k==k and f.shown and shown==1 and curl==1, row
        assert max(r,l)<.035 and bend<=51.05 and wrist<=35.05, row
        assert max(axis,bar)<1., row
        assert rim>1.5 and pommel>3., row
    worst=max(max(row[1],row[4]) for row in rows)
    angle=max(max(row[2],row[5]) for row in rows)
    print(f'PASS both weapons visible, closed hands, maximum handle offset {worst:.4f} cm and {angle:.2f} degrees, '
          f'minimum rim {min(row[7] for row in rows):.1f} cm and pommel {min(row[8] for row in rows):.1f} cm')
    if not stances:
        return
    assert len(trace)>=692
    # The carry, braced block, alert recovery and return to rest.
    steady=[]
    for a,b,low in [(15,145,True),(185,213,False),(250,280,False),(665,691,True)]:
        for f in trace[a:b+1]:
            point=f.points[19][2]
            assert point<80 if low else point>145, (f.k,point)
            grip=rows[f.k]
            assert max(grip[3],grip[6])<=35.05, grip
            steady.append(max(grip[3],grip[6]))
    shift=trace[152:182]
    for a,b in zip(shift,shift[1:]):
        # This is a stationary block. Check the root before the local feet.
        assert a.yaw==b.yaw and math.dist(a.points[0],b.points[0])<.05, b.k
        assert min(math.dist(a.points[j],b.points[j]) for j in (12,16))<.05, b.k
    heights=[max(f.points[j][2] for f in shift)-shift[0].points[j][2] for j in (12,16)]
    assert min(heights)>4 and shift[-1].points[16][1]-shift[-1].points[12][1]>50, heights
    print(f'PASS carry, block and ready, maximum wrist bend {max(steady):.1f} degrees, '
          f'one planted boot, steps {heights[0]:.1f} and {heights[1]:.1f} cm')


def view_samples(text,trace):
    rows=[tuple(map(float,s.split('SWORD_VIEW ')[1].split()))
          for s in text.splitlines() if 'SWORD_VIEW ' in s]
    assert len(rows)==len(trace)
    assert all(len(r)==9 and r[0]==k and all(map(math.isfinite,r)) for k,r in enumerate(rows))
    return rows


def check_shield(text,trace,block,steady):
    views=view_samples(text,trace)
    k=next(i for i,r in enumerate(views) if r[2]<.05)
    # Compare rendered poses and camera travel to the instant of contact
    # announced by the host. Do not assume a fixed enemy approach time.
    assert k>15 and k+28<len(trace)
    before=trace[k-1].points
    assert trace[k-1].action==11 and before[20][1]>58
    after=[f.points for f in trace[k:k+26]]
    for a,b in zip(after,after[1:]):
        assert math.dist(a[0],b[0])<.1
        assert min(math.dist(a[j],b[j]) for j in (12,16))<.1
    if block:
        assert all(math.dist(a[j],before[j])<.15 for a in after for j in (12,16))
        give=before[20][1]-min(a[20][1] for a in after)
        sink=before[1][2]-min(a[1][2] for a in after)
        assert give>21 and sink>11 and min(a[1][1] for a in after)<-10
        assert after[-1][20][1]>62 and after[-1][1][2]>before[1][2]-3
        print(f'PASS both feet planted, shield gave {give:.1f} cm and hips sank {sink:.1f} cm before recovery')
    else:
        span=max(a[20][0] for a in after)-min(a[20][0] for a in after)
        rise=max(a[20][2] for a in after)-min(a[20][2] for a in after)
        assert span>83 and rise>41 and min(a[20][1] for a in after)<-11
        assert after[-1][18][2]>118 and after[-1][19][1]>60
        print(f'PASS parry swept {span:.1f} cm across and {rise:.1f} cm up then held the counter')
    offsets=[r[5:] for r in views[k:k+27]]
    assert all(abs(v)<.02 for row in offsets[-5:] for v in row)
    if steady:
        assert all(abs(v)<.02 for r in views for v in r[5:])
    elif block:
        assert max(r[0] for r in offsets)>13 and max(r[3] for r in offsets)>.7
    else:
        assert min(r[0] for r in offsets)<-22 and min(r[3] for r in offsets)<-3.
    mode='steady' if steady else 'impact'
    print(f'PASS {mode} camera settled before the counter')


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
        text=Path(path).read_text(errors='replace')
        rows=poses(text)
        check_pose(rows)
        check_grips(text,rows,len(rows)==696 and any(f.action==12 for f in rows))
        if any(f.action==8 for f in rows) and any(f.action==4 for f in rows):
            check_phrase(rows)
        if any(f.action==8 for f in rows):
            check_leap(rows)
