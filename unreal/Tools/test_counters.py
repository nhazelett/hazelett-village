"""Reactive sword proof using only cues seen by a remote player."""
import argparse
import json
import time
from test_thorns import Battle
from test_skills import ranks, BOOK


def launch(group,reply):
    """Press and hold while the guest is still countering."""
    leap=group.blade(2,lambda s:s.action==8,seconds=2,op='press')
    group.do(2,'release')
    group.blade(2,lambda s:s.clock>=leap.clock+.31)
    group.blade(2,lambda s:s.action==6,seconds=2,op='press')
    group.do(2,'release')
    group.blade(2,lambda s:s.action==0,seconds=4)
    names=[r['details']['action'] for r in group.actors('sword_attack')]
    assert names[-3:]==[reply,'spinning_leap','heavy'],names
    for seat,(_,log) in group.children.items():
        actions=[]
        links={}
        for line in log.read_bytes().splitlines():
            if b'BLADE_LINK ' in line:
                who,n,prior,act,start=map(float,line.split(b'BLADE_LINK ')[1].split())
                assert who==seat
                if n==2:
                    links[start]=(prior,act)
            if b'BLADE_OBSERVE ' in line:
                who,n,act,start,_=map(float,line.split(b'BLADE_OBSERVE ')[1].split())
                if n==2 and act and (not actions or actions[-1][1]!=start):
                    assert who==seat
                    actions.append((int(act),start))
        assert [m for m,t in actions[-3:]]==[9 if reply=='riposte' else 10,8,6],(seat,actions)
        assert links[actions[-2][1]]==(actions[-3][0],8)
        assert links[actions[-1][1]]==(8,6)
        assert abs(actions[-1][1]-actions[-2][1]-1.156)<.055,(seat,actions)
    print(f'PASS {len(group.children)} peers saw guest {reply} into twist and rolling dive',flush=True)


def check(count, render, lag=0, follow=None):
    group = Battle(count, render, story=False)
    group.seed([(-84,1699,90), (-4585,-115,0), (-4504,132,0), (570,620,90),
                (-587,317,0), (-532,-330,0), (700,365,0), (-70,-735,0)])
    world = json.loads(group.save.read_bytes())
    for n in (2, 3):
        world['players'][f'local-{n}']['area'] = 'whisperwood'
    group.save.write_text(json.dumps(world))
    blade = group.blade
    extras=[f'-PktLag={lag}', '-PktLagVariance=4'] if lag else []
    if follow:
        extras.append('-BladeFlow')
    elif render:
        extras.append('-CounterTrace')
    try:
        group.start(extras)
        group.agree(6, True)
        group.consensus(0)
        before = blade(2, lambda s: s.lock == 1, op='focus')
        started = blade(2, lambda s: s.action==12 and s.stamina==82, op='roll')
        landed = blade(2, lambda s: s.action==0)
        travel = landed.x-before.x
        assert started.health==100 and 300 < travel < 418, (before, landed)
        print(f'PASS guest roll moved {travel:.0f} cm, cost 18 stamina',flush=True)
        receipt = blade(2, lambda s:s.response==9, op='parrygold')
        assert receipt.health==100 and receipt.phase==5, receipt
        group.do(2, 'lower')
        blade(2, lambda s:s.action==9, op='tap')
        if follow=='parry':
            launch(group,'riposte')
            return
        group.shot(2)
        blade(2, lambda s:s.a==0)
        group.consensus(0, 0, 35)
        assert len(group.actors('sword_parried'))==1
        print('PASS guest parry staggered gold and two riposte contacts defeated only the first Thornling',flush=True)
        blade(2, lambda s:s.response==10, op='dodgered')
        blade(2, lambda s:s.action==10, op='tap')
        if follow=='roll':
            assert group.actors('perfect_dodge')
            launch(group,'dodge_counter')
            return
        assert group.actors('perfect_dodge')
        group.shot(2)
        wounded = blade(2, lambda s: s.b==19)
        group.consensus(0, 0, 19)
        print('PASS guest dodged the red spin and landed a counter on the surviving Thornling',flush=True)
        data = group.checkpoint()
        assert data['whisperwood']['thornling_02']['health']==19
        awards = [e['verb'] for e in group.events() if e['actor']=='local-2' and e['verb'] in BOOK['actions']]
        assert set(awards)=={'sword_hit','sword_parried','perfect_dodge'}
        expected = sum(BOOK['actions'][verb]['units'] * BOOK['xp']['normal'] for verb in awards)
        assert data['players']['local-2']['skills']['sword']==dict(xp=expected, level=1)
        group.stop()
        saved = json.loads(group.save.read_bytes())['players']['local-2']['vitals']['health']
        assert 0<saved<=wounded.health
        group.start(extras)
        group.agree(6,True)
        group.consensus(0,0,19)
        for players in ranks(group).values():
            assert players[2]['sword']==dict(level=1, xp=expected)
            assert all(p['sword']['xp']==0 for i,p in players.items() if i!=2)
        print(f'PASS {count} peers kept {expected} Sword XP from actual hits, parry and dodge only')
        rejoined = blade(2)
        assert rejoined.health==saved, (rejoined, saved)
        assert not rejoined.lock and not rejoined.response and not rejoined.action, rejoined
        print('PASS reload kept a wounded foe, a defeated foe and guest health while the party reconnected',flush=True)
        blade(3, lambda s:s.lock==2, op='focus')
        group.do(3, 'walk 1.33 -23')
        blade(3,lambda s: s.x>-4200)
        for n in range(14):
            if not blade(3, op='tap').b:
                break
            time.sleep(.15)
        group.consensus(0,0,0)
        defeated = group.actors('thornling_defeated')
        assert [r['actor'] for r in defeated]==['local-2','local-3']
        assert [r['target'] for r in defeated]==['thornling_01','thornling_02']
        assert all(r['details']['area']=='whisperwood' for r in group.actors('sword_hit'))
        print(f'PASS two guests shared the encounter across a restart while host stayed at camp, {count} peers agreed',flush=True)
    finally:
        group.stop()
        if follow:
            group.check_logs()
            if lag:
                for path in group.logs:
                    text=path.read_text(errors='replace')
                    assert f'PktLag set to {lag}' in text and 'PktLagVariance set to 4' in text
    group.check_logs()
    if render:
        # Guest two rolled through the second attack. Both guests in
        # the wood see the same counter, but only guest two owns it. The
        # host stayed at camp. No one sees it replay on restart.
        assert len(group.logs)==2*count
        for i,path in enumerate(group.logs):
            seat=i%count+1
            text=path.read_text(errors='replace').splitlines()
            cues=[s.split('COUNTER_SLIP ')[1] for s in text if 'COUNTER_SLIP ' in s]
            mesh=[int(s.split('COUNTER_MESH ')[1]) for s in text if 'COUNTER_MESH ' in s]
            if i<count and seat in (2,3) and seat<=render:
                assert cues==[f'2 2 {int(seat==2)}'] and max(mesh,default=0)==44,(path.name,cues,mesh)
            else:
                assert not cues and not mesh,(path.name,cues,mesh)
        print('PASS counter strokes confined to rendered forest views, none after rejoin')
    if lag:
        for path in group.logs:
            log=path.read_text(errors='replace')
            assert f'PktLag set to {lag}' in log and 'PktLagVariance set to 4' in log
        guest=group.logs[1].read_text(errors='replace')
        cues=[s.split('BLADE_CUE ')[1] for s in guest.splitlines() if 'BLADE_CUE ' in s]
        assert len(cues)==2 and 'spin=0' in cues[0] and 'spin=1' in cues[1], cues
        assert all(0.<float(s.split('lead=')[1])<=.14 for s in cues), cues
        print(f'PASS {count} players, {lag} ms per direction plus 4 ms variation, both remote cues, parry and dodge')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('count',type=int,choices=(4,8))
    p.add_argument('--render',type=int,default=0)
    p.add_argument('--lag-ms',type=int,default=0,choices=(0,15,30,45))
    p.add_argument('--launch',choices=('parry','roll'))
    args=p.parse_args()
    check(args.count,args.render,args.lag_ms,args.launch)
