"""Two rendered viewpoints on one real Skybreak, with other players at camp."""
import argparse
import json
import math

from test_thorns import Battle


def samples(path, key):
    return [tuple(map(float,s.split(key)[1].split())) for s in path.read_text(errors='replace').splitlines()
            if key in s]


def press_camera(group, seat, choice):
    group.do(seat,'f7down')
    group.do(seat,'f7up')
    folder=group.path/'Preferences'
    path=folder/f'SwordCamera-{seat}.txt'
    assert path.read_text()==choice
    assert list(folder.glob('SwordCamera-*.txt'))==[path]


def check(count, attacker, lag):
    group=Battle(count,render=2,story=False)
    group.seed([(-4585,-115,0),(-4504,132,0),(587,240,90),(647,145,90),
                (-587,317,0),(-532,-330,0),(700,365,0),(-70,-735,0)])
    seed=json.loads(group.save.read_bytes())
    for n in (1,2):
        seed['players'][f'local-{n}']['area']='whisperwood'
    seed['whisperwood']=dict(v=1,
        thornling_01=dict(x_cm=-3175,y_cm=-312,health=35,pattern=0,regrow_seconds=0.),
        thornling_02=dict(x_cm=-2820,y_cm=-78,health=0,pattern=0,regrow_seconds=175.))
    group.save.write_text(json.dumps(seed))
    flags=['-BladeWeight']
    if lag:
        flags.extend([f'-PktLag={lag}', '-PktLagVariance=4'])
    try:
        group.start(flags)
        group.agree(3,True)
        group.consensus(0,35,0)
        group.blade(attacker,lambda b:b.lock==1,op='focus')
        group.blade(attacker,lambda b:b.action==12,op='roll')
        group.blade(attacker,lambda b:b.action==0 and math.hypot(b.x-b.ax,b.y-b.ay)<507.)
        group.blade(attacker,lambda b:b.action==6,op='press')
        group.do(attacker,'release')
        group.consensus(0,11,0)
        group.blade(attacker,lambda b:b.action==0)
        data=group.checkpoint()
        assert data['whisperwood']['thornling_01']['health']==11
        hit,=group.actors('sword_hit')
        assert hit['actor']==f'local-{attacker}' and hit['details']['action']=='heavy'
        for n in range(1,count+1):
            log=group.children[n][1]
            cuts=samples(log,'SWORD_CLEAVE ')
            view=samples(log,'SWORD_LOCAL ')
            stop=samples(log,'SWORD_STOP ')
            lead=samples(log,'SWORD_LEAD ')
            if n!=attacker or n==1:
                assert not lead,(n,lead)
            elif lag>=30:
                for button in (5,1):
                    first=next(r for r in lead if r[1]==button)
                    seat,_,age,dt,strength=first
                    assert seat==n and 0<=age<=dt+.001 and 0<strength<=1,first
                print('PASS only the guest prepared the roll and sword within one local animation tick')
            if n>2:
                assert not cuts and not view and not stop
                continue
            assert cuts and all(action==6 and 0<=age<.507 for action,age in cuts)
            assert len(stop)>=2 and all(r[0]==6 for r in stop),stop
            assert min(r[1] for r in stop)<-.32 and any(-.055<=r[1]<=0 for r in stop),stop
            assert all(dist<.01 and crown<.01 for _,t,dist,crown in stop if t<=0),stop
            assert any(t>.035 and dist>5 for _,t,dist,_ in stop),stop
            assert samples(log,'SWORD_PREF ')==[(n,0)]
            assert view and all(r[0]==n for r in view)
            if n==attacker:
                assert min(r[1] for r in view)<-20 and min(r[4] for r in view)<-3.
                assert any(r[2]<-1 for r in view)
                assert all(abs(v)<.02 for v in view[-1][1:])
            else:
                assert all(abs(v)<.02 for r in view for v in r[1:])
        print(f'PASS both renders saw the heavy strike, only player {attacker} felt recoil, '
              f'{count-2} campers unaffected',flush=True)
        print('PASS the target and health marker pause together and release on both renders',flush=True)
        press_camera(group,attacker,'Steady')
        group.stop()
        group.start(flags)
        group.agree(3,True)
        group.consensus(0,11,0)
        assert len(group.actors('sword_hit'))==1
        for n,(_,log) in group.children.items():
            assert not samples(log,'SWORD_CLEAVE ')
            assert not samples(log,'SWORD_STOP ')
            if n<=2:
                view=samples(log,'SWORD_LOCAL ')
                assert view and all(abs(value)<.02 for row in view[:4] for value in row[1:])
                assert samples(log,'SWORD_PREF ')==[(n,int(n==attacker))]
        press_camera(group,attacker,'Impact')
        print('PASS only the selected player restored steady mode and could toggle impact back on',flush=True)
        print('PASS all players restarted with 11 HP on the target and no repeat hit or flash',flush=True)
    finally:
        group.stop()
    group.check_logs()
    if lag:
        for path in group.logs:
            log=path.read_text(errors='replace')
            assert f'PktLag set to {lag}' in log and 'PktLagVariance set to 4' in log
        print(f'PASS all {count} players with {lag} ms each way and 4 ms variation before and after restart')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--seats',type=int,choices=(4,8),default=4)
    parser.add_argument('--attacker',type=int,choices=(1,2),default=2)
    parser.add_argument('--lag-ms',type=int,choices=(0,15,30,45),default=0)
    args=parser.parse_args()
    check(args.seats,args.attacker,args.lag_ms)
