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
    check_legs(trace)


def check_legs(trace):
    # Trace the full weapon, including the grip behind the guard. A
    # rising knee can miss the blade and still strike the pommel.
    blade=rim=toes=math.inf
    for f in trace:
        a=f.points
        base,point,boss,normal=a[18:22]
        pommel=lerp(base,point,-13.55/81.45)
        toes=min(toes,a[13][2],a[17][2])
        for j in (10,11,12,14,15,16):
            for n in range(23):
                near=lerp(a[j],a[j+1],n/22)
                blade=min(blade,segment(near,pommel,point))
                v=subtract(near,boss)
                depth=dot(v,normal)
                radius=math.sqrt(max(0.,dot(v,v)-depth**2))
                rim=min(rim,math.hypot(max(0.,radius-28.),depth))
    assert blade>13 and rim>11 and toes>1., (blade,rim,toes)
    print(f'PASS pommel to point and shield clear of leg axes by {blade:.1f} and {rim:.1f} cm')
    # Check the actual joint centres after blending and retargeting. A
    # planted sole alone can hide a shortened thigh during the dash.
    spread=0.
    for i in (4,5,7,8,10,11,14,15):
        values=[math.dist(f.points[i],f.points[i+1]) for f in trace]
        assert min(values)>18 and max(values)-min(values)<.08, (i,min(values),max(values))
        spread=max(spread,max(values)-min(values))
    elbows=[min(segment(f.points[i],f.points[1],f.points[2]) for f in trace) for i in (5,8)]
    assert min(elbows)>20.,elbows
    print(f'PASS limb length variation {spread:.3f} cm, elbow distances from torso axis '
          f'{elbows[0]:.1f} and {elbows[1]:.1f} cm')
    roll=[f for f in trace if f.action==12]
    if not roll:
        return
    support=[f for f in roll if .185<=f.age<=.275]
    assert support
    bank=max(f.points[7][2]-f.points[4][2] for f in support)
    clearance=min(f.points[3][2]-min(f.points[j][2] for j in (4,5)) for f in support)
    assert bank>22 and clearance>8, (bank,clearance)
    print(f'PASS roll on right arm, head above support by {clearance:.1f} cm')


def check_grips(text,trace,stances=False):
    # The arm can meet its aim marker even if two morphs were added
    # together or the former mesh kept its gathering pose.
    hands=[s.split('SWORD_HAND ')[1].split() for s in text.splitlines() if 'SWORD_HAND ' in s]
    assert len(hands)==len(trace) and hands
    pose,shield=hands[0][1:3]
    assert pose in ('BladeGrip','CraftGrip') and shield in ('OakBar','RoundGuard')
    fixed=tuple(map(float,hands[0][8:12]))
    slip=0.
    for f,values in zip(trace,hands,strict=True):
        assert len(values)==19 and int(values[0])==f.k and values[1:3]==[pose,shield]
        tool,sword,*relative=map(float,values[3:])
        assert (tool,sword)==((0.,1.) if pose=='BladeGrip' else (1.,0.)), (f.k,tool,sword)
        assert all(map(math.isfinite,relative))
        for start in (3,10):
            assert abs(math.hypot(*relative[start:start+4])-1.)<1.e-5, f.k
        # The centre and shaft alone do not catch a crossguard that spins
        # inside the fingers. Compare hand orientation in sword space.
        current=relative[3:7]
        cosine=abs(dot(current,fixed))/(math.hypot(*fixed)*math.hypot(*current))
        change=2*math.degrees(math.acos(min(1.,cosine)))
        assert change<.05, (f.k,change)
        slip=max(slip,change)
    print(f'PASS {len(hands)} frames, {pose} with {shield}, single grip, crossguard drift {slip:.4f} degrees')
    rows=[tuple(map(float,s.split('SWORD_GRIP ')[1].split()))
          for s in text.splitlines() if 'SWORD_GRIP ' in s]
    assert len(rows)==len(trace)
    for f,row in zip(trace,rows,strict=True):
        assert len(row)==11 and all(map(math.isfinite,row)), (f.k,row)
        k,r,axis,bend,l,bar,wrist,rim,pommel,shown,curl=row
        assert f.k==k and f.shown and shown==1 and curl==1, row
        assert max(r,l)<.035 and bend<=(51.05 if f.action==12 else 38.05) and wrist<=29.05, row
        assert max(axis,bar)<1., row
        assert rim>1.5 and pommel>3., row
    worst=max(max(row[1],row[4]) for row in rows)
    angle=max(max(row[2],row[5]) for row in rows)
    print(f'PASS both weapons visible, closed hands, maximum handle offset {worst:.4f} cm and {angle:.2f} degrees, '
          f'minimum rim {min(row[7] for row in rows):.1f} cm and pommel {min(row[8] for row in rows):.1f} cm')
    if not stances:
        return
    assert len(trace)>=692
    # Keep the point up through both the quiet and alert stances.
    steady=[]
    for a,b in [(15,145),(185,213),(250,280),(665,691)]:
        for f in trace[a:b+1]:
            point=f.points[19][2]
            assert point>145 and point>f.points[18][2]+35., (f.k,point)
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


def check_boss(text,trace,answers,shot):
    # In these rehearsals both shells are centred 50 cm above their local
    # pivots. Their outer thorns are roughly 30 to 35 cm from the centre.
    shells=[tuple(map(float,s.split('SWORD_SHELL ')[1].split()))
            for s in text.splitlines() if 'SWORD_SHELL ' in s]
    discs={int(d[0]):tuple(map(float,d[1:])) for s in text.splitlines() if 'SWORD_BOSS ' in s
           for d in [s.split('SWORD_BOSS ')[1].split()]}
    distances=[]
    for row,target in zip(answers,shells,strict=True):
        k=int(row[0])
        if trace[k].age>.18:
            continue  # Second beat uses the sword.
        location=discs[k][:3]
        delta=subtract(target,location)
        depth=dot(delta,discs[k][3:])
        radial=math.sqrt(max(0.,dot(delta,delta)-depth**2))
        closest=math.hypot(max(0.,radial-28.),depth)
        assert depth>17. and 20.<closest<36.,(k,depth,radial,closest)
        distances.append(closest)
    assert len(distances)==(2 if shot<=6 else 1)
    print(f'PASS {len(distances)} shield jabs in range, centre to nearest shield surface '
          f'{min(distances):.1f} to {max(distances):.1f} cm')


def check_power(text,trace,shot,steady):
    views=view_samples(text,trace)
    assert f'SWORD_CAMERA steady={int(steady)}' in text
    if steady:
        # SWORD_VIEW measures offsets from the ordinary framing, including the ascent.
        assert all(abs(side)<.02 and abs(lens)<.02 and abs(up)<.02 and abs(distance)<.02
                   for *_,distance,side,up,lens in views)
        print('PASS F7 input retained normal framing with no impact offsets')
    contacts=[r for r in views if r[4]==0.]
    if shot in (3,4,7,8):
        # One confirmed slam, including a double hit. Count rendered
        # samples, allowing a frame for where the hit falls within a tick.
        k,=[int(v[0]) for v in contacts if v[3]==6]
        held=[f for f in trace[k:k+30] if f.action==6 and abs(f.age-.72)<.00001]
        assert 26<=len(held)<=27 and held[0].k==k and held[-1].k==k+len(held)-1
        assert max(math.dist(f.points[19],held[0].points[19]) for f in held)<.2
        # The first moving frame can be less than a millisecond
        # past the hold when the plunge starts on a buffered link.
        assert .72001<trace[k+len(held)].age<.738
        print(f'PASS {len(held)} frames of blade contact and a clean release')
    if shot<=2 or shot in (17,18,21,22):
        assert not contacts and all(abs(r[6])<.02 and abs(r[8])<.02 for r in views)
        print('PASS no camera kick on a missed attack or empty landing')
    elif shot<=4:
        by_move={int(v[3]):v for v in contacts}
        assert 4 in by_move and 6 in by_move
        if not steady:
            light=by_move[2]
            wide,slam=by_move[4],by_move[6]
            assert abs(light[6])<3. and abs(light[8])<1.
            assert wide[6]<-8. and wide[8]<-2.8 and slam[6]>6 and slam[8]<-3.75
            assert abs(wide[5])<24. and abs(slam[6])<7. and abs(slam[8])<4.
            k=int(slam[0])
            drift=[v[5:] for v in views[k:k+43]]
            assert len(drift)==43 and min(r[1] for r in drift)<-18.
            assert max(r[2] for r in drift)>12.
            assert max(r[3] for r in drift)>.1
            assert len(views)>k+45 and all(abs(v)<.02 for r in views[k+43:k+48] for v in r[5:])
            print('PASS distinct sweep, heavy recoil, camera drift during contact and clean release')
    elif shot<=6 or shot in (15,16):
        answers=[v for v in contacts if v[3]==9]
        assert len(answers)>=2
        check_boss(text,trace,answers,shot)
        if not steady:
            assert all(-2.5<r[8]<-2.2 for r in answers)
            print('PASS both counter hits register below the heavy impact')
    elif shot<=8:
        flight=[r for r in contacts if r[3]==8]
        assert len(flight)==3 and all(abs(r[6])<.02 and abs(r[8])<.02 for r in flight)
        print('PASS three air strikes, no repeated camera jolt in the twist')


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


def check_return_cut(trace):
    # Shots 5, 6 and 27 cross the foe. Turn the visible body back to
    # face the target during the roll, before planting for the counter.
    begin=next(f.k for f in trace if f.action==10)
    before,first=trace[begin-1:begin+1]
    assert begin>0 and before.action==12 and abs(first.age)<.001
    def turn(a,b):
        return (b-a+180.)%360.-180.
    def facing(frame):
        line=subtract(frame.points[7],frame.points[4])
        return frame.yaw+math.degrees(math.atan2(line[1],line[0]))
    def boot(frame,j):
        angle=math.radians(frame.yaw-90.)
        c,s=math.cos(angle),math.sin(angle)
        x,y,z=frame.points[j]
        a,b,h=frame.points[0]
        return a+c*x-s*y,b+s*x+c*y,h+z
    tuck=next(f for f in trace[:begin] if f.action==12 and .21<=f.age<=.26)
    recovery=trace[tuck.k:begin+1]
    spin=[turn(a.yaw,b.yaw) for a,b in zip(recovery,recovery[1:])]
    assert 175.<abs(sum(spin))<185. and sum(map(abs,spin))<186.,spin
    assert max(map(abs,spin))<20. and abs(spin[-1])<1.,spin
    plant=max(math.dist(boot(before,j),boot(first,j)) for j in (12,16))
    assert plant<.3,plant
    contact=next(f for f in trace[begin:] if f.age>=.13)
    frames=trace[begin-1:contact.k+1]
    change=[turn(facing(a),facing(b)) for a,b in zip(frames,frames[1:])]
    peak=max(map(abs,change))
    assert abs(change[0])<4. and peak<26. and -85.<sum(change)<-55.,change
    assert contact.action==10 and contact.points[19][1]>140
    print(f'PASS roll into counter, boot shift {plant:.2f} cm at turn, peak shoulder step {peak:.1f} degrees')


def check_links(trace):
    # These takes are evaluated at 60 Hz. Include the frame across a move
    # boundary and the frames after a hit pause. A grip can be perfectly
    # centred while the arm flips or the palm spins around the handle.
    def change(a,b,i,j):
        u=subtract(a.points[i],a.points[j])
        v=subtract(b.points[i],b.points[j])
        # The two bone samples live in different local spaces on a
        # target change. Measure the visible angle in a common space.
        yaw=math.radians(b.yaw-a.yaw)
        c,s=math.cos(yaw),math.sin(yaw)
        v=(c*v[0]-s*v[1],s*v[0]+c*v[1],v[2])
        cosine=dot(u,v)/math.sqrt(dot(u,u)*dot(v,v))
        return math.degrees(math.acos(max(-1.,min(1.,cosine))))
    pairs=[(a,b) for a,b in zip(trace,trace[1:]) if 1<=b.action<=10]
    worst=[]
    for i,j,limit in [(4,5,80),(5,6,70),(6,18,64),(7,8,72),(8,9,70),(18,19,72)]:
        angle,k=max((change(a,b,i,j),b.k) for a,b in pairs)
        assert angle<limit,(i,j,k,angle)
        worst.append(round(angle))
    print('PASS arm, palm, shield arm and edge frame changes in degrees',*worst)
    for start in {b.start for a,b in pairs if a.action==6 and b.action==1}:
        rise=[f for f in trace if f.action==1 and f.start==start]
        contact=min(rise,key=lambda f:abs(f.age-.066))
        assert contact.points[19][1]>110 and 65<contact.points[19][2]<120
        assert max(f.points[19][2] for f in rise if .12<f.age<.25)>209
        assert max(change(a,b,18,19) for a,b in pairs if b.action==1 and b.start==start)<54
        print('PASS Skybreak links into a rising cut from the low finish')


def check_boot_floor(text,trace):
    # Rest-space points under the heel, the shared bend, the ball and the
    # curved tip. The fourth value is the fraction driven by the toe joint.
    small=((17.75,-9.45,-1.8,0.),(10.16,9.48,-1.8,.84),
           (10.71,12.31,-1.79,1.),(17.06,16.95,-1.01,1.))
    large=((22.44,-12.14,-2.,0.),(27.67,9.42,-2.,.594),
           (13.81,14.09,-1.99,1.),(19.97,19.72,-1.12,1.))
    rows=[]
    for line in text.splitlines():
        if 'SWORD_SOLE ' not in line:
            continue
        k,portrait,*maps=map(float,line.split('SWORD_SOLE ')[1].split())
        assert k==len(rows) and len(maps)==16 and portrait in (0.,1.)
        assert all(map(math.isfinite,maps))
        pair=[]
        for sign,start in ((-1,0),(1,8)):
            heel,toe=maps[start:start+4],maps[start+4:start+8]
            heights=[]
            for x,y,z,w in (small if portrait else large):
                p=(sign*x,y,z,1.)
                heights.append(dot(p,heel)*(1.-w)+dot(p,toe)*w)
            pair.append(heights)
        rows.append(pair)
    assert len(rows)==len(trace)
    lowest=min((min(foot),k) for k,pair in enumerate(rows) for foot in pair)
    assert lowest[0]>-.15,lowest
    print(f'PASS {len(rows)} poses, lowest boot sample {lowest[0]:.2f} cm relative to the trail')
    return rows


def check_finish(text,trace,soles):
    # Contact from the evaluated pose, including the local hit pause.
    # A completed swing must travel out of the line of attack before
    # it can fold back into the next windup.
    grips=[tuple(map(float,s.split('SWORD_GRIP ')[1].split()))
           for s in text.splitlines() if 'SWORD_GRIP ' in s]
    peak=max(grips[f.k][3] for f in trace if 1<=f.action<=10)
    assert peak<=38.05,peak
    bar=max(r[6] for r in grips)
    assert bar<=29.05 and min(p.points[j][2] for p in trace for j in (13,17))>1.
    print(f'PASS sword wrist at most {peak:.1f} degrees in the attack poses, shield wrist {bar:.1f}')
    metal=[tuple(map(float,row.split('SWORD_EDGE ')[1].split()))
           for row in text.splitlines() if 'SWORD_EDGE ' in row]
    assert len(metal)==len(trace) and all(k==row[0] for k,row in enumerate(metal))
    cutting=[]
    ends=[]
    for move,when,finish in ((1,.066,.21),(2,.092,.255),(3,.138,.25),(4,.28,.414),
                             (6,.72,.976),(7,.12,.245)):
        rows=[f for f in trace if f.action==move]
        assert rows,move
        first=[f for f in rows if f.start==rows[0].start]
        assert first[-1].age>=finish-.018
        hit=min(first,key=lambda f:abs(f.age-when))
        # Sample the world-space arc across contact. Ignore motion along the
        # shaft. Either sharpened edge may lead, the broad face may not.
        step=subtract(metal[hit.k+1][1:4],metal[hit.k-1][1:4])
        sharp=abs(dot(step,metal[hit.k][4:7]))
        flat=abs(dot(step,metal[hit.k][7:10]))
        error=math.degrees(math.atan2(flat,sharp))
        assert sharp>1. and error<30., (move,hit.k,sharp,error)
        cutting.append(round(error))
        exit_pose=min(first,key=lambda f:abs(f.age-finish))
        def direction(pose):
            return subtract(pose.points[19],pose.points[18])
        u,v=direction(hit),direction(exit_pose)
        travel=math.degrees(math.acos(max(-1.,min(1.,dot(u,v)/math.sqrt(dot(u,u)*dot(v,v))))))
        ends.append((move,round(travel),round(math.dist(hit.points[19],exit_pose.points[19]))))
    for (move,arc,distance),minimum in zip(ends,[115,118,51,124,64,122],strict=True):
        assert arc>=minimum and distance>100,(move,arc,distance)
    print('PASS follow-through angles for four cuts, Skybreak and dash in degrees',*(v[1] for v in ends))
    print('PASS leading edge at contact, degrees off the cutting plane',*cutting)
    # Measure soles only in stationary recoveries. The character can
    # already be moving into another input one tick before it is visible.
    settled=0
    for move,plant in [(1,.114),(2,.152),(3,.20),(4,.334),(5,.27),(6,.748),(7,.178),(8,1.227),(9,.33),(10,.21)]:
        pairs=[(a,b) for a,b in zip(trace,trace[1:]) if a.action==b.action==move
               and a.age>=plant and a.yaw==b.yaw and math.dist(a.points[0],b.points[0])<.05]
        if not pairs:
            continue
        worst=max((min(math.dist(a.points[j],b.points[j]) for j in (12,16)),a.k) for a,b in pairs)
        any_leg=max((max(math.dist(a.points[j],b.points[j]) for j in (12,16)),a.k) for a,b in pairs)
        assert worst[0]<.12 and any_leg[0]<13.,(move,worst,any_leg)
        settled+=len(pairs)
    assert settled>=160,settled
    print(f'PASS a planted boot through {settled} stationary recovery intervals, no single-frame reset')
    # Compare the leading ankle, driving ankle and rear toe during
    # extension, then check that the heel comes down before the step.
    supports=[]
    for move,start,end,down in [(5,.28,.32,.38),(6,.76,.85,.95)]:
        frames=[f for f in trace if f.action==move]
        drive=[f for f in frames if start<=f.age<=end]
        assert len(drive)>=2,move
        for f in drive:
            p=f.points
            assert 5.<p[16][2]-p[12][2]<8. and 4.<p[17][2]<7.5,(move,f.k,p[16],p[17])
            assert math.dist(p[12],drive[0].points[12])<.12
            lead,rear=soles[f.k]
            assert abs(lead[0])<.4 and abs(lead[2])<.4,(move,f.k,lead)
            assert rear[0]>8. and abs(rear[2])<.55 and rear[3]>.35,(move,f.k,rear)
            supports.extend((min(lead),min(rear)))
        flat=min(frames,key=lambda f:abs(f.age-down))
        assert abs(flat.age-down)<.018 and abs(flat.points[16][2]-flat.points[12][2])<.5
        assert abs(soles[flat.k][1][0])<.4 and abs(soles[flat.k][1][2])<.4
    assert min(supports)>-.15 and max(supports)<.4,supports
    print(f'PASS boot contact under load {min(supports):.2f} to {max(supports):.2f} cm, bent forefoot and heel release')
    print('PASS planted lead boot, rear heel drive and release on thrust and Skybreak')


def check_stride(samples,chain=False):
    # Use actual per-frame capsule travel and both evaluated ankles.
    # A moving root with both boots in one fixed pose is still skating.
    assert len(samples)==(416 if chain else 306)
    if chain:
        samples=samples[:next(f.k for f in samples if f.action==8)]
    assert min(f.points[19][2] for f in samples[:20])>145.
    stride=[]
    for move in range(1,5):
        cut=[f for f in samples if f.action==move]
        assert len(cut)>12
        pairs=list(zip(cut,cut[1:]))
        travel=[math.dist(a.points[0],b.points[0]) for a,b in pairs]
        stride.append(min(travel))
        assert min(travel)>5.5 and max(travel)<7.5,(move,min(travel),max(travel))
        locked=0
        for a,b in pairs:
            shift=max(math.dist(a.points[j],b.points[j]) for j in (12,16))
            locked=locked+1 if shift<.35 else 0
            assert locked<=2,(move,a.k)
        for j in (12,16):
            sweep=[f.points[j][1] for f in cut]
            assert max(sweep)-min(sweep)>25.,(move,j,min(sweep),max(sweep))
    print('PASS alternating feet and uninterrupted travel, minimum cm per frame',*(round(d,2) for d in stride))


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


def check_leap(trace,bonus=None,running=False):
    leap=[r for r in trace if r.action==8]
    turns=[f for f in leap if .317<=f.age<=1.126]
    angles=[math.atan2(dz,dy) for _,dy,dz in (subtract(f.points[19],f.points[18]) for f in turns)]
    rotation=-sum(math.remainder(b-a,math.tau) for a,b in zip(angles,angles[1:]))/math.tau
    if bonus is None:
        bonus=round(rotation)-3
    assert 0<=bonus<=2 and abs(rotation-3-bonus)<.17,rotation
    # Measure the blade descending past the hips, independently of the
    # path through the air. The first and last entries are near the trail.
    crosses=[]
    for a,b in zip(turns,turns[1:]):
        z0,z1=(f.points[19][2]-f.points[1][2]+106. for f in (a,b))
        if z0>=0>z1:
            crosses.append(a.age+(b.age-a.age)*z0/(z0-z1))
            axis=subtract(b.points[3],b.points[1])
            assert abs(axis[2])<math.hypot(*axis)*.4,axis
            assert min(b.points[j][2] for j in (12,13,16,17))>72
    beats=[.4,.72,1.04]
    expected=sorted(beats+[.56,.88][:bonus])
    assert len(crosses)==3+bonus,crosses
    assert all(abs(t-m)<.023 for t,m in zip(crosses,expected,strict=True)),crosses
    assert abs(crosses[-1]-crosses[0]-.64)<.014,crosses
    hits=[min(leap,key=lambda f:abs(f.age-t)) for t in beats]
    assert all(33.<f.points[19][2]<180. for f in hits[::2])
    assert min(hits[1].points[j][2] for j in (1,12,13,16,17,19))>350.
    land=[f for f in leap if 1.216<f.age<1.278]
    dive=[f for f in trace if f.action==6 and 1.14<f.start-leap[0].start<1.18]
    if dive:
        assert 1.13<leap[-1].age<1.16 and dive[0].k==leap[-1].k+1
        assert min(f.points[j][2] for f in [leap[-1],dive[0]] for j in (13,17))>7.
        assert max(f.points[1][2] for f in dive)>524.
        tucked=[f for f in dive if f.points[3][2]<f.points[1][2]-30.]
        assert len(tucked)>=3 and min(f.points[3][2] for f in tucked)>248.
        tip=min(dive,key=lambda f:abs(f.age-.72))
        assert abs(tip.age-.72)<.017 and tip.points[19][1]>122
        print(f'PASS {3+bonus} turns into a forward somersault and plunge without touching ground')
    elif running:
        assert len(land)>=3
        # Forward held on both sides of the landing, including the
        # transition from a tucked leg to the normal running gait.
        steps=[f for f in leap if 1.17<=f.age<=1.59]
        travel=[math.dist(a.points[0],b.points[0]) for a,b in zip(steps,steps[1:])]
        assert len(steps)>=24 and min(travel)>5.5 and max(travel)<7.5,travel
        for j in (12,16):
            boot=[f.points[j][1] for f in steps if f.age>1.23]
            assert max(boot)-min(boot)>26,boot
        print(f'PASS moving landing, minimum {min(travel):.2f} cm per frame')
    else:
        assert len(land)>=3
        assert all(f.points[1][2]<68 and max(f.points[j][2] for j in (13,17))<8 for f in land)
        print('PASS two-foot landing')
    print(f'PASS reversed B-twist {rotation:.2f} turns, three beats at 187.5 BPM, passes at',
          ' '.join(f'{t:.3f}' for t in crosses))


if __name__=='__main__':
    for path in sys.argv[1:]:
        text=Path(path).read_text(errors='replace')
        rows=poses(text)
        check_pose(rows)
        soles=check_boot_floor(text,rows)
        check_grips(text,rows,len(rows)==696 and any(f.action==12 for f in rows))
        if any(f.action==8 for f in rows):
            check_links(rows)
        if any(f'-SwordStudy={shot} ' in text for shot in (17,18)):
            check_phrase(rows)
            check_stride(rows)
        elif any(f'-SwordStudy={shot} ' in text for shot in (1,2)):
            check_phrase(rows)
            check_finish(text,rows,soles)
        for start in sorted({f.start for f in rows if f.action==8}):
            current=[f for f in rows if f.start==start or (f.action==6 and 1.14<f.start-start<1.18)]
            check_leap(current,running='-SwordStudy=18 ' in text)
