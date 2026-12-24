"""Review the sword inputs in a private Unreal Development game."""
from pathlib import Path
import argparse
import json
import math
import re
import subprocess
from statistics import median
import wave

from play import ROOT, SHIPPING, launch_prefix
from test_trail import Trail
from check_sword_motion import (check_boot_floor, check_finish, check_grips, check_leap, check_links,
                                check_phrase, check_pose, check_power, check_return_cut,
                                check_shield, check_stride, poses)

MOVES = ['light_1', 'light_2', 'light_3', 'light_4',
         'light_1', 'light_2', 'pause_thrust', 'heavy', 'dash_cut', 'spinning_leap']


def on_trail(f,j):
    # Feet and tool markers are in the character mesh, with Y forward.
    # The rehearsal takes run on the same flat trail.
    x,y,z=f.points[j]
    phi=math.radians(f.yaw)
    px,py,_=f.points[0]
    return px+y*math.cos(phi)+x*math.sin(phi),py+y*math.sin(phi)-x*math.cos(phi),z


def check_kick(text,samples,soles,hits,shot):
    pushes=[list(map(float,s.split())) for s in re.findall(r'SWORD_KICK ([^\r\n]+)',text)]
    assert len(pushes)==int(bool(hits)),pushes
    if not pushes:
        return
    seat,target,start,gap,yaw,x,y=pushes[0]
    assert seat==1 and target in (1,2)
    assert any(h['target']==f'thornling_0{int(target)}' for h in hits)
    if shot==42:
        assert len(hits)==2 and target==2
    run=[s for s in samples if s.action==4]
    assert .28-1e-5<=start-run[0].start<.30
    plant=min(run,key=lambda s:abs(s.start+s.age-start))
    assert abs(plant.start+plant.age-start)<.019
    dx,dy=math.cos(math.radians(yaw)),math.sin(math.radians(yaw))

    def rear(s):
        px,py,_=s.points[0]
        return (x-px)*dx+(y-py)*dy

    def boot(s):
        # Bone positions are in mesh coordinates. Project the right toe
        # onto the actual direction of contact, including off-axis hits.
        a,b,z=s.points[13]
        phi=math.radians(yaw-s.yaw)
        return b*math.cos(phi)-a*math.sin(phi),z

    assert abs(rear(plant))<2.
    following=samples[run[-1].k+1]
    back=max(rear(f) for f in run if f.k>=plant.k)
    if shot==40:
        assert following.action==11 and following.k-plant.k<7
        assert back<15.,back
        # Interrupt the extended leg. Measure the visible bones in
        # the world even when the host turns toward a second target.
        def travel(j):
            return max(math.dist(on_trail(a,j),on_trail(b,j))
                       for a,b in zip(samples[following.k-1:following.k+8],samples[following.k:following.k+9]))

        assert max(travel(12),travel(16))<36.,(travel(12),travel(16))
        assert travel(19)<113. and travel(20)<64.,(travel(19),travel(20))
        print(f'PASS guard transition, peak boot {max(travel(12),travel(16)):.1f} cm, '
              f'tip {travel(19):.1f} cm, rim centre {travel(20):.1f} cm')
        print('PASS guard stopped return movement')
        return
    # The boot follows world time through the short sword hit pause.
    contact=[f for f in run if 3<=f.k-plant.k<=8]
    assert len(contact)>=3
    extent=max(boot(f)[0] for f in contact)
    sole=max(boot(f)[1] for f in contact)
    assert extent>39. and sole>37.,(extent,sole)
    if shot==39:
        assert following.action==8 and following.k-plant.k<10
        assert 6.<back<47.,back
        print('PASS airborne link interrupted the return')
        return
    assert 79.<back<89.,back
    peak=max(f.points[1][2] for f in run if f.k>=plant.k)
    assert peak-plant.points[1][2]>19.,(peak,plant.points[1])
    assert min(min(foot) for f in run if f.k>=plant.k+15 for foot in soles[f.k])<4.
    print(f'PASS one {back:.1f} cm push from target {int(target)}, front toe '
          f'{extent:.1f} cm forward at a height of {sole:.1f} cm')


def check_locked_roll(text,samples,soles,shot):
    def change(a,b):
        return (b-a+180.)%360.-180.

    def shoulders(f):
        x,y,_=(b-a for a,b in zip(f.points[4],f.points[7]))
        return f.yaw+math.degrees(math.atan2(y,x))

    track=[list(map(float,s.split())) for s in re.findall(r'SWORD_TRACK ([^\r\n]+)',text)]
    assert len(track)==len(samples)
    enter=next(f.k for f in samples if f.action==12)-1
    leave=next(f.k for f in samples[enter+2:] if f.action!=12)
    assert all(t[1]==1 for t in track[enter:leave+2])
    dx,dy=(track[leave][j]-track[enter][j] for j in (2,3))
    run=math.hypot(dx,dy)
    assert 357.<run<370. and {35:-dy,36:dy,37:-dx}[shot]>353.,(dx,dy)
    path=samples[enter-1:leave+2]
    peak=max(abs(change(a.yaw,b.yaw)) for a,b in zip(path,path[1:]))
    assert peak<31.,peak
    assert abs(change(samples[leave].yaw,track[leave][4]))<4.
    # The early and late shoulder line is upright. The direction
    # of this projection is ill-defined in the middle of the roll.
    edges=[enter,enter+1,leave-2,leave-1,leave,leave+1]
    snap=max(abs(change(shoulders(samples[k-1]),shoulders(samples[k]))) for k in edges)
    assert snap<26.,snap

    def jump(j):
        return max(math.dist(on_trail(samples[k-1],j),on_trail(samples[k],j)) for k in edges)

    heel=max(jump(12),jump(16))
    point=jump(19)
    assert heel<29. and point<54.,(heel,point)
    print(f'PASS largest ankle and point steps across roll boundaries {heel:.1f} and {point:.1f} cm')

    # Check the ankle in world space while the boot bears weight.
    # Land on one foot, step out, then settle into the guard.
    near=12 if shot==35 else 16
    def slide(j,start,stop):
        points=[on_trail(f,j)[:2] for f in path if f.action==12 and start<=f.age<=stop]
        assert len(points)>=2
        return max(math.dist(a,b) for a in points for b in points)

    first=slide(near,.381,.421)
    second=slide(28-near,.449,.497)
    last=slide(near,.531,.584)
    assert first<5. and second<5. and last<9.,(first,second,last)
    print(f'PASS ankle travel on the three plants {first:.1f}, {second:.1f}, {last:.1f} cm')

    landing=[f for f in path if f.action==12 and .355<=f.age<=.535]
    assert any(min(min(side) for side in soles[f.k])<2. for f in landing)
    split=max(math.dist(f.points[12],f.points[16]) for f in path if f.action==12 and .112<=f.age<=.209)
    assert split>37.,split
    print(f'PASS locked roll {run:.1f} cm, {peak:.1f} degrees at most per frame, '
          f'{snap:.1f} at the shoulders on entry or exit, boots {split:.1f} cm apart')


def check_retreat(samples):
    # Resolve the evaluated ankle in world space. A planted boot
    # points against travel even on a side step with a raised shield.
    def sole(f,j):
        theta=math.radians(f.yaw-90)
        c,s=math.cos(theta),math.sin(theta)
        x,y,_=f.points[j]
        X,Y,_=f.points[0]
        return X+c*x-s*y,Y+s*x+c*y

    assert len(samples)==396
    for lo,hi in ((44,74),(100,141),(227,242),(252,304)):
        frames=samples[lo:hi+1]
        shift=[]
        for a,b in zip(frames,frames[1:]):
            assert 5.7<math.dist(a.points[0][:2],b.points[0][:2])<7.4
            assert math.dist(a.points[12],a.points[16])>16.,a.k
            for j in (12,16):
                if a.points[j][2]<12.75:
                    shift.append(math.dist(sole(a,j),sole(b,j)))
        assert len(shift)>=6,(lo,len(shift))
        assert median(shift)<2.25 and max(shift)<7.,(lo,shift)
        print(f'PASS stride {lo}-{hi}, low boot travel in cm, median {median(shift):.2f}, peak {max(shift):.2f}')


def check_framing(text,count):
    rows=[s.split() for s in re.findall(r'SWORD_BOUNDS ([^\r\n]+)',text)]
    assert len(rows)==count
    for k,row in enumerate(rows):
        assert len(row)==11 and int(row[0])==k
        assert all(.02<float(v)<.98 for v in row[1:]),row
    print('PASS head, toes, hand and sword tip inside the camera throughout the chain')


def check_fall(text,samples):
    # In this encounter the fighter can lose. A downed camper puts
    # both weapons away on the host frame that health reaches zero.
    before,marker,after=text.partition('Camp player_downed slot=1 ')
    count=before.count('SWORD_FRAME ')
    assert marker and 0<count<len(samples)
    check_pose(samples[:count])
    check_grips(before,samples[:count])
    grips=[s.split('SWORD_GRIP ')[1].split() for s in after.splitlines() if 'SWORD_GRIP ' in s]
    hands=[s.split('SWORD_HAND ')[1].split() for s in after.splitlines() if 'SWORD_HAND ' in s]
    for f,g,h in zip(samples[count:],grips,hands,strict=True):
        assert int(g[0])==int(h[0])==f.k and not f.shown and f.action==0
        assert float(g[9])==float(g[10])==float(h[3])==float(h[4])==0.
    print(f'PASS downed at frame {count}, both weapons put away through end of take')


def check_stump_damage(text):
    # These takes begin with an undamaged tree. Compare the health
    # actually shown with the pieces still attached on that exact tick.
    def trace(name):
        return [list(map(float,line.split())) for line in re.findall(name+r' ([^\r\n]+)',text)]

    before=0
    topology=set()
    last=0.
    expected=[]
    times=[]
    for pose,row in zip(trace('STUMP_POSE'),trace('STUMP_COST'),strict=True):
        assert all(map(math.isfinite,row)),row
        cost,count,vertices,t,size=row
        assert cost>=0. and size>=0. and 0.<=last<=t<=1.,row
        life=pose[2]
        lost=sum(life<=limit for limit in (150,100,50))
        assert count==lost and count>=before,(life,row)
        if count!=before:
            expected.append([life,before,count,pose[0]])
        if t>0.:
            assert life==0 and vertices>0.,row
            topology.add(vertices)
        else:
            assert vertices==0.,row
        if pose[1] in (1,2,3,4,5):
            times.append(cost)
        last,before=t,count
    assert len(topology)<=1 and times,topology
    assert trace('STUMP_SHED')==expected,expected
    falls=trace('STUMP_FALL')
    assert len(falls)==int(last>=.236) and all(.236<=t<=.245 for _,t in falls),falls
    print(f'PASS {int(before)} plates off in {len(expected)} breaks, {len(falls)} bursts, '
          f'active roots p95 {sorted(times)[int(.95*len(times))]:.3f} ms')


def check_stump_camera(text,active):
    # Include the actual spring-arm collision correction in the test.
    # A smooth yaw can still hide a one-frame push through the branches.
    def samples(label,width):
        data=[list(map(float,line.split())) for line in re.findall(label+r' ([^\r\n]+)',text)]
        assert all(len(r)==width and r[0]==k and all(map(math.isfinite,r)) for k,r in enumerate(data))
        return data
    eyes=samples('SWORD_EYE',8)
    body=samples('SWORD_BOUNDS',11)
    assert len(eyes)==len(body) and max(active)<len(eyes)
    for k in active:
        assert all(.01<x<.99 for x in body[k][1:]),(k,body[k])
    # Allow the cut out of the skippable entrance. Check every
    # consecutive pair in the fight, including the roll underneath.
    pairs=[(eyes[a],eyes[b]) for a,b in zip(active[3:],active[4:]) if b==a+1]
    worst=max((math.dist(a[1:4],b[1:4]),int(b[0])) for a,b in pairs)
    turn=max(abs((b[4]-a[4]+180.)%360.-180.) for a,b in pairs)
    assert worst[0]<90. and turn<3.,(worst,turn)
    print(f'PASS player in frame, largest camera step {worst[0]:.1f} cm, yaw {turn:.2f} degrees')


def check_stump(text,count):
    # Require actual screen positions. A health bar alone can stay in
    # frame while a roll sends a whole arm off the bottom of the screen.
    parts=('crown','face','base','club','lash','right shoulder','left shoulder')
    frame=shown=0
    active=[]
    down=count
    decisions=[]
    strikes=[]
    topology=set()
    for line in text.splitlines():
        if 'SWORD_FRAME ' in line:
            frame+=1
            if frame==count:
                break
        if 'Camp player_downed slot=1 ' in line:
            down=frame
        if 'Camp foe_attack slot=1' in line:
            decisions.append(frame)
        if 'STUMP_POSE ' not in line:
            continue
        row=list(map(float,line.partition('STUMP_POSE ')[2].split()))
        assert len(row)==11+2*len(parts) and all(map(math.isfinite,row)),(frame,row)
        _,phase,life,red,beat,reach,side,z,goal,height,vertices,*bounds=row
        if phase not in (1,2,3,4,5) or life<=0 or frame>down:
            continue
        shown+=1
        topology.add(vertices)
        active.append(frame)
        for name,x,y in zip(parts,bounds[::2],bounds[1::2]):
            assert .015<x<.985 and .015<y<.985,(frame,name,x,y)
        if phase==3 and abs(beat)<=.5/60:
            # A club drops a palm past the blocking line. The end
            # of the red root passes across the lane at full reach.
            assert abs(reach-(247 if red else goal))<3 and abs(side)<33,(frame,row[:10])
            assert abs(z-height)<14,(frame,row[:10])
            strikes.append(frame)
    assert shown and len(topology)==1 and min(topology)>0, (shown,topology)
    assert decisions and all(any(abs(i-k)<=1 for k in strikes) for i in decisions),(strikes,decisions)
    check_stump_camera(text,active)
    print(f'PASS seven Old Stump landmarks over {shown} frames and {len(decisions)} contacts')


def check_score(text,won,forest_only):
    # Count rendered frames between the host's events and the listener.
    # The component can tick before or after the enemy this frame.
    k=0
    bars=[]
    for row in text.splitlines():
        if 'SWORD_FRAME ' in row:
            k+=1
        for mark in ('Camp boss_rose ','Camp boss_defeated ','STUMP_MUSIC start=',
                     'STUMP_MUSIC end','TRAIL_MUSIC track='):
            if mark in row:
                bars.append((mark.strip(),k,row.partition(mark)[2].split(' ')[0]))
    cue=[(i,name) for key,i,name in bars if key=='STUMP_MUSIC start=']
    starts=[i for key,i,name in bars if key=='Camp boss_rose']
    ends=[i for key,i,name in bars if key=='STUMP_MUSIC end']
    finish=[i for key,i,name in bars if key=='Camp boss_defeated']
    assert len(starts)==len(cue)==1 and len(ends)<=1,bars
    frame,track=cue[0]
    assert abs(frame-starts[0])<=1,bars
    assert track in ('WhisperC','StumpScore') and (track=='WhisperC' or not forest_only),bars
    if won:
        assert len(finish)==len(ends)==1 and abs(ends[0]-finish[0])<=1,bars
    stop=ends[0] if ends else k
    assert not any(frame<=i<stop for key,i,name in bars if key=='TRAIL_MUSIC track='),bars
    if ends:
        later=[i-stop for key,i,name in bars if key=='TRAIL_MUSIC track=' and i>=stop]
        if k-stop>=232:
            assert len(later)==1 and 226<=later[0]<=230,bars
    print(f'PASS {track} at rise {frame}, end {ends}, no forest restart over fight')


def film(args):
    rate=args.roll_rate or 60
    if args.roll_rate:
        # Sample the tuck at other frame intervals. Stop before the
        # frame-keyed attacks. The offline mixer always records at 60 Hz.
        if args.shot not in (9,11) or not args.render or args.frames or args.stop:
            raise ValueError('Use shot 9 or 11 with --render --roll-rate, without --frames or --stop')
        args.stop=399 if args.shot==9 else 470
    command = launch_prefix()
    if Path(command[0]) == SHIPPING:
        raise ValueError('Use a Development build')
    if args.frames and (not args.frames.is_dir() or any(args.frames.iterdir())):
        raise ValueError('Use an empty scratch frames directory')
    if args.frames and not args.render:
        raise ValueError('Use --render to export a sequence')
    group = Trail(1, story=False)
    place=((-3750,-426,0) if args.shot in (38,39,40,41,43) else
           (-3380,-312,0) if args.shot in (35,36,37) else (-3090,-100,0) if args.shot in (30,31) else
           (-3380,-312,0) if args.shot in (28,29) else (-3750,-426,0) if args.shot in (26,27,32) else (-4145,-289,0) if args.shot>=17 else (-3380,-312,0) if args.shot>=13 else (-4010,-426,0) if args.shot>=11 else (-3500,-442,0) if args.shot>=9 else (-3790,-132,-23) if args.shot<=2
           else (-4145,-289,0) if args.shot>=7 else (-3750,-426,0))
    group.seed([place])
    world = json.loads(group.save.read_bytes())
    look = dict(model='portrait_07' if args.body == 1 else 'village_09',
                outfit='homespun_04' if args.overalls else 'homespun_01', handkerchief=args.overalls)
    world['players']['local-1'].update(area='whisperwood', look=look)
    # The empty glade uses the same save as a party returning after the fight.
    if args.shot in (19,20,23,33,34):
        if not args.stump or not args.hud:
            raise ValueError('Use --hud and --stump with a Day 8 test world')
        # Read only an isolated rehearsal checkpoint. Always play a new copy.
        base=group.path.parent.resolve()
        origin=(base/str(args.stump)/'world.json').resolve()
        if origin.parent.parent!=base or origin.parent.name!=str(args.stump):
            raise ValueError('Expected a test world')
        world=json.loads(origin.read_bytes())
        assert world['story']['day']==8 and world['whisperwood']['thornling_01']['old_stump']
        me=world['players']['local-1']
        assert me['area']=='whisperwood'
        me.update(position=[9.6,.93,7.35],yaw=0,look=look)
        print('Starting Sword',me['skills']['sword']['level'])
    elif 13<=args.shot<=16 or args.shot in (28,29,35,36,37,43,44):
        world['whisperwood']=dict(v=1,
            thornling_01=dict(x_cm=-3175,y_cm=-312,health=35,pattern=0,regrow_seconds=0.),
            thornling_02=dict(x_cm=-2820,y_cm=-78,health=0,pattern=0,regrow_seconds=175.))
    elif args.shot <= 2 or 9<=args.shot<=25 or args.shot in (30,31,41):
        encounter = dict(v=1)
        for i, p in enumerate([(-3175, -312), (-2820, -78)], 1):
            encounter[f'thornling_0{i}'] = dict(x_cm=p[0], y_cm=p[1], health=0, pattern=0, regrow_seconds=175.)
        world['whisperwood'] = encounter
    elif args.shot in (5,6,26,27):
        # A lunge followed by a spin, through the normal enemy state machine.
        world['whisperwood'] = dict(v=1,
            thornling_01=dict(x_cm=-3175, y_cm=-312, health=35, pattern=0, regrow_seconds=0.),
            thornling_02=dict(x_cm=-2820, y_cm=-78, health=35, pattern=2, regrow_seconds=0.))
    if args.sword is not None:
        if args.shot not in (1,2,17,18,19,20,21,22,23,33,34):
            raise ValueError('Use the empty trail or stump for a rank comparison')
        from test_skills import BASE
        world['players']['local-1']['skills']=dict(world['players']['local-1'].get('skills',BASE),
                                                    sword=dict(level=args.sword,xp=0))
    group.save.write_text(json.dumps(world))
    log = group.path/'sword.log'
    options = ['-game','-NoLiveCoding','-NoSteam','-NoSplash','-NoMessaging','-unattended',
               '-MULTIHOME=127.0.0.1','-port=17923',f'-CampTest={group.path.name}', '-FORCELOGFLUSH',
               f'-abslog={log}', '-TrailPeers', '-UseFixedTimeStep', f'-FPS={rate}', f'-SwordStudy={args.shot}']
    if args.stop:
        options.append(f'-SwordStop={args.stop}')
    if args.render:
        options += ['-windowed', f'-ResX={args.width}', f'-ResY={args.width*9//16}', '-RenderOffscreen',
                    '-NonRealtimeAudio', '-AudioMixer', '-ini:Engine:[Audio]:UnfocusedVolumeMultiplier=1.0',
                    '-SwordTrace']
        if not args.hud:
            options.append('-SwordCamera')
        if args.detail:
            options.append('-SwordDetail='+('1' if args.detail=='grip' else '2'))
        if args.bare:
            options.append('-SwordBare')
        if args.steady:
            options.append('-SwordSteady')
        if args.forest_score_only:
            options.append('-ForestScoreOnly')
        if args.frames:
            options.append(f'-SwordFrames={args.frames.resolve()}')
    else:
        options += ['-nullrhi','-nosound','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache']
    subprocess.run([*command,'/Engine/Maps/Entry?listen?Slot=1',*options],cwd=ROOT,check=True,timeout=620,
                   creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    group.logs.append(log)
    group.check_logs()
    text = log.read_text(errors='replace')
    result = re.search(r'SWORD_REVIEW frames=(\d+) look=(\d+) health=(\d+) pack=(\d+),(\d+) bytes=(\d+)', text)
    assert result, 'No complete rehearsal'
    count, look_id, hp, first, second, size = map(int,result.groups())
    assert look_id == args.body + 2*args.overalls
    print(f'PASS shot {args.shot}, {count} frames at {rate} Hz, look {look_id}, HP {hp}, Thornlings {first}/{second}')
    # The final second runs solely to flush the mixer. Validate the full
    # log, then compare events through the frame of the health snapshot.
    rows = group.events()
    data = (group.path/'events.jsonl').read_bytes()
    assert 0 < size <= len(data) and data[size-1:size]==b'\n'
    rows = rows[:data.count(b'\n',0,size)]
    actions = [e['details']['action'] for e in rows if e['verb']=='sword_attack']
    print('Actions', *actions)
    if args.render:
        if args.shot in (3,4,17,18,21,22,30,31,32):
            assert 'SWORD_KICK ' not in text
        traces = [s.split('SWORD_FRAME ')[1].split() for s in text.splitlines() if 'SWORD_FRAME ' in s]
        assert len(traces) == count and all(int(s[0])==i for i,s in enumerate(traces)), len(traces)
        assert all(all(math.isfinite(float(v)) for v in s) for s in traces)
        print('PASS body, feet, grip and blade sampled on every frame')
        if args.shot not in (19,20,23,33,34):
            assert 'STUMP_MUSIC' not in text
        samples=poses(text)
        soles=check_boot_floor(text,samples)
        if args.roll_rate:
            coverage=.37 if args.shot==9 else .54
            assert any(f.action==12 and f.age>coverage for f in samples)
            check_pose(samples)
            check_grips(text,samples)
        if not args.stop:
            if hp==0 and args.shot in (19,20,23,33,34):
                check_fall(text,samples)
            else:
                check_pose(samples)
                check_grips(text,samples,9<=args.shot<=10)
            check_power(text,samples,args.shot,args.steady)
            if args.shot<=2:
                check_phrase(samples)
                check_finish(text,samples,soles)
            if args.shot in (5,6):
                check_return_cut(samples)
            if args.shot<=2 or 7<=args.shot<=8 or args.shot in (17,18):
                check_links(samples)
                rank=args.sword or 1
                check_leap(samples,int(rank>=5)+int(rank>=15),args.shot==18)
    if args.frames:
        files = sorted(args.frames.iterdir())
        assert len(files)==count and all(p.name==f'{i:06d}.jpg' for i,p in enumerate(files))
        with wave.open(str(group.path/'Swordplay.wav'),'rb') as wav:
            duration=wav.getnframes()/wav.getframerate()
            assert math.isclose(duration,count/60,abs_tol=.09), (duration,count/60)
        print(f'PASS {count} consecutive JPEGs, {duration:.3f} s of Unreal mixer audio')
    if not args.stop and args.shot<=2:
        assert actions==MOVES,actions
        assert not any(e['verb']=='sword_hit' for e in rows)
        assert any(e['verb']=='player_dodged' for e in rows)
        print('PASS light chain, delayed thrust, heavy, dash, leap, no false hits, guard and dodge')
    elif not args.stop and args.shot in (19,20,23,33,34):
        assert any(e['verb']=='boss_rose' for e in rows)
        assert any(e['verb']=='sword_hit' for e in rows) and first<200
        if args.render:
            check_score(text,first==0,args.forest_score_only)
            check_stump(text,count)
            check_stump_damage(text)
        if args.shot in (33,34):
            replies=[e['details']['result'] for e in rows if e['verb']=='foe_attack']
            assert replies[:3]==['blocked','parried','dodged'],replies
            assert actions[:3]==['riposte','dodge_counter','spinning_leap'],actions
            if args.shot==33:
                assert actions[3]=='heavy',actions
            else:
                assert replies[3:5]==['blocked','parried'] and 'heavy' not in actions,(actions,replies)
            print('PASS held guard, deflection, sweep roll and airborne reply to the Old Stump')
        print('PASS played the Old Stump encounter from a fresh copy')
    elif not args.stop and args.shot==32:
        assert actions==MOVES[:4]+['spinning_leap'] and hp==80
        assert first==second==0
        assert [e['details']['action'] for e in rows if e['verb']=='thornling_defeated']==['light_4','spinning_leap']
        if args.render:
            check_leap(samples)
        print('PASS same four cuts with the earlier hold, first foe down on sweep and second on leap')
    elif not args.stop and args.shot in (30,31):
        assert actions==MOVES[:4]*2 and hp==100
        assert not any(e['verb'] in ('sword_hit','foe_attack') for e in rows)
        if args.render:
            check_retreat(samples)
        print('PASS both four-cut chains, sideways and retreating')
    elif not args.stop and args.shot in (28,29):
        assert not actions and hp==100
        assert [e['details']['result'] for e in rows if e['verb']=='foe_attack']==['dodged']
        assert sum(e['verb']=='perfect_dodge' for e in rows)==int(args.shot==29)
        print('PASS one safe roll, counter',args.shot==29)
    elif not args.stop and args.shot in (26,27):
        answers=['riposte']+(['dodge_counter'] if args.shot==27 else [])
        assert actions==answers+['spinning_leap','heavy','light_1'],actions
        verbs=[r['verb'] for r in rows]
        assert verbs.count('sword_parried')==1 and verbs.count('perfect_dodge')==int(args.shot==27)
        assert first==0 and second==0 and hp>0
        if args.render:
            check_links(samples)
            check_leap(samples)
            if args.shot==27:
                check_return_cut(samples)
        print('PASS shield or roll counter into an airborne finish and rising cut')
    elif not args.stop and args.shot in (24,25):
        assert actions==['spinning_leap','heavy','light_1','heavy','light_1'],actions
        assert hp==100 and not any(e['verb']=='sword_hit' for e in rows)
        verbs=[r['verb'] for r in rows]
        assert verbs.count('guard_raised')==verbs.count('guard_lowered')==verbs.count('player_dodged')==1
        if args.render:
            check_links(samples)
            check_leap(samples)
            for k,defense in [(167,11),(281,12)]:
                assert samples[k-1].action==1 and samples[k-1].points[1][2]>115
                assert samples[k+1].action==defense
                segment=samples[k-1:k+10]
                assert max(abs(b.points[1][2]-a.points[1][2]) for a,b in zip(segment,segment[1:]))<24
                for j in (12,16):
                    assert max(abs(b.points[j][2]-a.points[j][2]) for a,b in zip(segment,segment[1:]))<23
                assert min(min(foot) for pair in soles[k+7:k+11] for foot in pair)<4.
        print('PASS launch from rest, immediate guard and roll from both rising cuts')
    elif not args.stop and args.shot in (21,22):
        assert actions==MOVES[:4]+['spinning_leap','heavy']+MOVES[:4],actions
        assert not any(e['verb'] in ('sword_hit','player_dodged') for e in rows)
        assert hp==100
        if args.render:
            check_phrase(samples)
            check_stride(samples,chain=True)
            if not args.detail:
                check_framing(text,count)
            check_links(samples)
            check_leap(samples,int((args.sword or 1)>=5)+int((args.sword or 1)>=15))
        print('PASS moving chain into twist and plunge, rising cut back into the full chain')
    elif not args.stop and 38<=args.shot<=44:
        assert actions==MOVES[:4]+(['spinning_leap'] if args.shot in (39,42,44) else []),actions
        hits=[e for e in rows if e['verb']=='sword_hit' and e['details']['action']=='light_4']
        assert bool(hits)==(args.shot!=41),hits
        if args.shot==40:
            incoming=[e['details'] for e in rows if e['verb']=='foe_attack' and e['actor']=='thornling_02']
            assert len(incoming)==1 and incoming[0]['result']=='parried' and incoming[0]['damage']==0
            print('PASS guard out of the kick parried the second attacker')
        if args.render:
            check_kick(text,samples,soles,hits,args.shot)
        print(f'PASS {len(hits)} targets in the moving sweep')
    elif not args.stop and args.shot in (35,36,37):
        assert [e['verb'] for e in rows].count('player_dodged')==1
        assert not actions and hp==100
        assert sum(e['verb']=='perfect_dodge' for e in rows)==1
        if args.render:
            check_locked_roll(text,samples,soles,args.shot)
        print('PASS dodge from lock')
    elif not args.stop and args.shot>=17:
        assert actions==MOVES[:4]+['spinning_leap'] and hp==100,actions
        assert not any(e['verb'] in ('sword_hit','player_dodged') for e in rows)
        if args.render:
            check_phrase(samples)
            check_stride(samples)
        print('PASS moving four-cut chain, sprint and hold together select the spinning leap')
    elif not args.stop and args.shot>=13:
        block=args.shot<=14
        if args.render:
            check_shield(text,samples,block,args.steady)
        assert hp==100 and second==0 and first==(35 if block else 0)
        assert actions==([] if block else ['riposte']),actions
        expected='blocked' if block else 'parried'
        assert [e['details']['result'] for e in rows if e['verb']=='foe_attack']==[expected]
        verbs=[r['verb'] for r in rows]
        assert verbs.count('guard_raised')==verbs.count('guard_lowered')==1
        assert verbs.count('sword_hit')==(0 if block else 2)
        assert verbs.count('sword_blocked' if block else 'sword_parried')==1
        print('PASS one held block, no damage or counter' if block else 'PASS one parry and delayed two-hit riposte')
    elif not args.stop and args.shot>=11:
        assert not actions and hp==100
        verbs=[r['verb'] for r in rows]
        assert verbs.count('guard_raised')==verbs.count('guard_lowered')==1
        assert verbs.count('player_dodged')==1
        print('PASS moving guard, running carry, dodge and return to ready')
    elif not args.stop and args.shot>=9:
        assert actions==MOVES[:2] and hp==100
        verbs=[r['verb'] for r in rows]
        assert verbs.count('guard_raised')==verbs.count('guard_lowered')==2
        assert verbs.count('player_dodged')==1 and 'sword_hit' not in verbs
        print('PASS carry, held guard, guard tap, roll, two cuts and recovery')
    elif not args.stop:
        defeats = [e['target'] for e in rows if e['verb']=='thornling_defeated']
        assert sorted(defeats)==['thornling_01','thornling_02'] and first==second==0
        if args.shot<=4:
            assert actions==MOVES[:4]+['heavy'] and hp==80
            assert [e['details']['action'] for e in rows if e['verb']=='thornling_defeated']==['light_4','heavy']
            print('PASS four cuts into Skybreak, one defeat from each finisher')
        elif args.shot<=6:
            assert actions==['riposte','dodge_counter','riposte'] and hp==100
            assert [e['details']['result'] for e in rows if e['verb']=='foe_attack']==['parried','dodged','parried']
            print('PASS two parries and a perfect roll, both Thornlings down without damage')
        else:
            assert actions==['spinning_leap','heavy','light_1','light_2'] and hp==80
            hits=[e['target'] for e in rows if e['verb']=='sword_hit' and e['details']['action']=='spinning_leap']
            assert hits.count('thornling_01')==3 and hits.count('thornling_02')==2,hits
            assert [e['details']['action'] for e in rows if e['verb']=='thornling_defeated']==['heavy']*2
            assert len([e for e in rows if e['verb']=='sword_hit'])==7
            print('PASS three downstrokes on the lead, two on the second, both defeated by one slam')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('shot',type=int, choices=range(1,45))
    parser.add_argument('--stump',type=int,metavar='TEST_NUMBER')
    parser.add_argument('--forest-score-only',action='store_true',help='Exercise the earlier pack without StumpScore')
    parser.add_argument('--sword',type=int,choices=(1,5,15,30))
    parser.add_argument('--body',type=int, choices=[1,2], default=1)
    parser.add_argument('--overalls',action='store_true')
    parser.add_argument('--render',action='store_true')
    parser.add_argument('--frames',type=Path)
    lens=parser.add_mutually_exclusive_group()
    lens.add_argument('--hud',action='store_true')
    lens.add_argument('--detail',choices=('grip','boots'),help='Close camera for reviewing an actual cut')
    parser.add_argument('--steady',action='store_true',help='Run with the steady F7 camera setting')
    parser.add_argument('--roll-rate',type=int,choices=[24,30,40,50,60,75,90,120,144],
                        help='Sample the tuck in shot 9 or the complete moving roll in shot 11')
    parser.add_argument('--bare',action='store_true',help='Check body and blade paths without trails or impressions')
    parser.add_argument('--width',type=int,choices=(640,960,1280,1600,1920),default=1280)
    parser.add_argument('--stop',type=int,choices=range(1,1201),metavar='FRAME')
    film(parser.parse_args())
