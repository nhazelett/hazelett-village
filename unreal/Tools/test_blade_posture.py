"""Watch another player's sword, shield and closed grips in a rendered session."""
import argparse
import json
import time

from test_thorns import Battle


def proof(count):
    game=Battle(count,render=2,story=False)
    game.seed([(-3990,-336,0),(-3530,-312,0),(587,240,90),(647,145,90),
               (-587,317,0),(-532,-330,0),(700,365,0),(-70,-735,0)])
    world=json.loads(game.save.read_bytes())
    for seat in (1,2):
        world['players'][f'local-{seat}']['area']='whisperwood'
    world['whisperwood']=dict(v=1,
        thornling_01=dict(x_cm=-3175,y_cm=-312,health=0,pattern=0,regrow_seconds=166.),
        thornling_02=dict(x_cm=-2820,y_cm=-78,health=0,pattern=0,regrow_seconds=172.))
    game.save.write_text(json.dumps(world))
    flags=['-BladePosture']

    def carries(view,subject=2):
        result=[]
        for line in game.children[view][1].read_bytes().splitlines():
            if b'BLADE_CARRY ' not in line:
                continue
            fields=line.split(b'BLADE_CARRY ')[1].split()
            if len(fields)!=8:
                continue
            viewer,slot,wood,action,parts,tip,boss,curl=map(float,fields)
            assert viewer==view
            if slot==subject:
                result.append((wood,action,parts,tip,boss,curl))
        return result

    def see(action,high=None,after=(0,0)):
        for view,cut in zip((1,2),after,strict=True):
            end=time.monotonic()+10
            while time.monotonic()<end:
                rows=carries(view)[cut:]
                if any(wood and a==action and parts==2 and curl>.99 and
                       (high is None or (tip>146 and boss>90 if high else tip<80))
                       for wood,a,parts,tip,boss,curl in rows):
                    break
                time.sleep(.05)
            else:
                raise AssertionError((view,action,high,rows[-5:]))

    try:
        game.start(flags)
        game.agree(3,True)
        game.consensus(0,0,0)
        see(0,False)
        for view in (1,2):
            for slot in (3,4):
                camp=carries(view,slot)
                assert camp and all(not r[0] and not r[2] for r in camp),camp[-4:]
        print(f'PASS {count} players, host and guest see the low blade, village hands empty',flush=True)
        game.blade(2,lambda s:s.action==11,op='guard')
        see(11,True)
        game.shot(1)
        game.shot(2)
        game.blade(2,lambda s:s.action==0,op='lower')
        see(0,True)
        game.blade(2,lambda s:s.action==12,op='roll')
        see(12)
        for view in (1,2):
            rolled=[r for r in carries(view) if r[1]==12]
            assert rolled and all(r[2]==2 and r[5]>.99 for r in rolled),rolled
        print('PASS both renders followed the raised guard, ready position and armed roll',flush=True)
        game.blade(2,lambda s:s.action==0)
        game.blade(2,lambda s:s.action==1,op='tap')
        see(1)
        cut=[len(carries(i)) for i in (1,2)]
        see(0,False,cut)
        game.blade(2,lambda s:s.action==11,op='guard')
        see(11,True,cut)
        saved=game.checkpoint()['players']['local-2']
        assert saved['area']=='whisperwood' and saved['vitals']['health']==100
        game.close(2)
        game.wait(1,lambda s:s.woods==1)
        first=len(carries(1))
        game.launch(2,flags)
        game.agree(3)
        assert game.blade(2,op='sample').action==0
        see(0,False,(first,0))
        assert len(game.actors('guard_raised'))==2
        assert len(game.actors('sword_attack'))==len(game.actors('player_dodged'))==1
        assert not game.actors('sword_hit')
        print('PASS guest saved during guard, rejoined with a low carry and no phantom buttons',flush=True)
    finally:
        game.stop()
    game.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--seats',type=int,choices=(4,8),default=4)
    proof(parser.parse_args().seats)
