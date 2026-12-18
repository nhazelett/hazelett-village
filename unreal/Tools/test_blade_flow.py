"""A guest's buffered buttons, action timing on every machine and a host restart."""
import argparse
import json
import time

from test_thorns import Battle


def proof(count):
    game=Battle(count,story=False)
    game.seed([(-84,1699,90),(-3668,-385,0),(-4126,-461,0),(647,145,90),
               (-587,317,0),(-532,-330,0),(700,365,0),(-70,-735,0)])
    data=json.loads(game.save.read_bytes())
    for seat in (2,3):
        data['players'][f'local-{seat}']['area']='whisperwood'
    data['whisperwood']=dict(v=1)
    for i in (1,2):
        data['whisperwood'][f'thornling_0{i}']=dict(x_cm=-3110,y_cm=-360,health=0,pattern=0,regrow_seconds=175.)
    game.save.write_text(json.dumps(data))
    guest=lambda op,num:game.blade(2,lambda s:s.action==num,seconds=4,op=op)
    try:
        game.start(['-BladeFlow'])
        game.agree(6,True)
        game.consensus(0,0,0)
        for move in range(1,5):
            guest('tap',move)
        guest('sample',0)
        for seat,(_,log) in game.children.items():
            # Verify the guest through the observers' actual replicated state,
            # including the host and everyone who stayed in the village.
            records={}
            for line in log.read_bytes().splitlines():
                if b'BLADE_OBSERVE ' not in line:
                    continue
                witness,actor,action,start,energy=map(float,line.split(b'BLADE_OBSERVE ')[1].split())
                assert witness==seat
                if actor!=2:
                    assert action==0 and energy==100
                    continue
                if action in (1,2,3,4):
                    records[int(action)]=(start,energy)
            assert sorted(records)==[1,2,3,4],(seat,records)
            beats=[]
            for i,contact in enumerate((.066,.092,.138,.28),1):
                start,energy=records[i]
                assert energy==100-5*i,(seat,records)
                beats.append(start+contact)
            assert all(abs(b-a-60/146)<.055 for a,b in zip(beats,beats[1:])),(seat,beats)
        print(f'PASS guest four-cut chain and exact stamina costs observed by {count} processes',flush=True)

        # Send both edges of the guard before the first contact, on the same
        # input tick. It has to survive the cut and then lower itself.
        time.sleep(.45)
        before=len(game.actors('sword_attack'))
        guest('cutguard',11)
        guest('sample',0)
        assert len(game.actors('sword_attack'))==before+1
        assert len(game.actors('guard_raised'))==len(game.actors('guard_lowered'))==1
        guest('cutroll',12)
        guest('sample',0)
        assert len(game.actors('player_dodged'))==1
        assert len(game.actors('sword_attack'))==before+2
        print('PASS queued shield tap and dodge, single activation after each cut',flush=True)

        game.blade(2,lambda s:s.stamina==100)
        guest('press',6)
        snapshot=game.checkpoint()
        actor=snapshot['players']['local-2']
        assert actor['area']=='whisperwood'
        assert actor['vitals']=={'v':1,'health':100,'stamina':88},actor['vitals']
        game.close(2)
        game.wait(1,lambda s:s.woods==4)
        game.launch(2,['-BladeFlow'])
        guest_state=game.blade(2,lambda s:s.health==100 and s.action==0,70)
        assert not guest_state.response
        game.agree(6)
        game.do(2,'release')
        game.blade(2,lambda s:s.stamina==100)
        assert len(game.actors('sword_attack'))==before+3
        assert game.actors('sword_attack')[-1]['details']['action']=='heavy'
        print('PASS saved 88 stamina mid-swing, rejoined without a held or buffered strike',flush=True)
        game.checkpoint()
        game.stop()
        game.start()
        game.agree(6,True)
        game.consensus(0,0,0)
        assert game.blade(2,op='sample').action==0
        assert all(game.blade(i,op='sample').health==100 for i in game.children)
        assert len(game.actors('sword_attack'))==before+3
        assert not game.actors('sword_hit')
        print(f'PASS {count} restarted in the correct areas with no ghost hits',flush=True)
    finally:
        game.stop()
    game.check_logs()


def live_leap(count):
    """Hold attack from a running guest. One real opponent, one still regrowing."""
    game=Battle(count,story=False)
    game.seed([(-84,1699,90),(-3910,-312,0),(-4560,-461,0),(647,145,90),
               (-587,317,0),(-532,-330,0),(700,365,0),(-70,-735,0)])
    data=json.loads(game.save.read_bytes())
    for seat in (2,3):
        data['players'][f'local-{seat}']['area']='whisperwood'
    data['whisperwood']=dict(v=1,
        thornling_01=dict(x_cm=-3175,y_cm=-312,health=35,pattern=0,regrow_seconds=0.),
        thornling_02=dict(x_cm=-2820,y_cm=-78,health=0,pattern=0,regrow_seconds=175.))
    game.save.write_text(json.dumps(data))
    try:
        game.start()
        game.agree(6,True)
        game.consensus(0,35,0)
        game.blade(2,lambda s:s.lock==1,op='focus')
        start=game.blade(2,op='run')
        game.blade(2,lambda s:s.x>start.x+90,op='walk .79 0')
        game.blade(2,lambda s:s.action==8,seconds=3,op='press')
        game.do(2,'release')
        game.do(2,'slow')
        game.blade(2,lambda s:s.action==0 and s.a==5,seconds=4)
        hits=game.actors('sword_hit')
        assert len(hits)==3 and len(game.actors('sword_attack'))==1,hits
        assert all(e['actor']=='local-2' and e['target']=='thornling_01' and
            e['details']['action']=='spinning_leap' and e['details']['amount']==10 for e in hits)
        game.consensus(0,5,0)
        assert game.checkpoint()['whisperwood']['thornling_01']['health']==5
        print(f'PASS {count} observers agree on three 10-point downstrokes from a guest, 5 HP left',flush=True)
        game.stop()
        game.start()
        game.agree(6,True)
        game.consensus(0,5,0)
        assert game.actors('sword_hit')==hits
        print('PASS partially injured Thornling resumes without a repeated hit on restart',flush=True)
    finally:
        game.stop()
    game.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--seats',type=int,choices=(4,8),default=4)
    seats=parser.parse_args().seats
    proof(seats)
    live_leap(seats)
