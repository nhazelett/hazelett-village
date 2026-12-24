"""Practice cuts and running attacks in an already cleared, isolated glade."""
import json
import time

from test_thorns import Battle


def check():
    g = Battle(4, story=False)
    g.seed([(-84,1699,90), (-3530,-321,0), (479,530,0), (647,145,90)])
    world = json.loads(g.save.read_bytes())
    world['players']['local-2']['area'] = 'whisperwood'
    world['whisperwood'] = dict(v=1)
    for i in (1, 2):
        world['whisperwood'][f'thornling_0{i}'] = dict(x_cm=-3110, y_cm=-360, health=0,
                                                     pattern=0, regrow_seconds=175.)
    g.save.write_text(json.dumps(world))
    try:
        g.start(['-BladeFlow'])
        g.agree(2, True)
        g.consensus(0,0,0)
        act = lambda cmd, action: g.blade(2,lambda s:s.action==action,seconds=4,op=cmd)
        for a in range(1, 5):
            act('tap',a)
            time.sleep(.12)
        g.blade(2,lambda s:s.action==0)
        act('tap',1)
        time.sleep(.15)
        act('tap',2)
        g.blade(2,lambda s:s.action==0)
        time.sleep(.27)
        act('tap',5)
        g.blade(2,lambda s:s.action==0)
        print('PASS all four guest cuts and delayed thrust, no hits on defeated targets',flush=True)
        start = g.blade(2,op='run')
        g.do(2,'walk 1.05 0')
        g.blade(2,lambda s:s.x>start.x+110)
        act('tap',7)
        g.blade(2,lambda s:s.action==0)
        g.do(2,'walk 1.27 180')
        time.sleep(.43)
        act('press',8)
        g.do(2,'release')
        g.do(2,'slow')
        g.blade(2,lambda s:s.action==0 and s.stamina==100)
        attacks = g.actors('sword_attack')
        assert [r['details']['action'] for r in attacks]==[
            'light_1','light_2','light_3','light_4','light_1','light_2','pause_thrust','dash_cut','spinning_leap']
        assert all(e['actor']=='local-2' for e in attacks)
        assert not g.actors('sword_hit') and not g.actors('foe_attack')
        print('PASS running tap and hold selected dash cut and spinning leap',flush=True)
        # Let a guest queue during the descent into an empty clearing.
        # Every observer must see the next cut on the shorter miss link.
        act('press',6)
        g.do(2,'release')
        time.sleep(.60)
        act('tap',1)
        g.blade(2,lambda s:s.action==0 and s.stamina==100)
        assert not g.actors('sword_hit')
        assert [e['details']['action'] for e in g.actors('sword_attack')[len(attacks):]]==['heavy','light_1']
        for seat,(_,log) in g.children.items():
            observed={}
            for line in log.read_bytes().splitlines():
                if b'BLADE_OBSERVE ' in line:
                    who,actor,move,start,_=map(float,line.split(b'BLADE_OBSERVE ')[1].split())
                    assert who==seat
                    if actor==2 and move in (6,1):
                        observed[move]=start
            assert abs(observed[1]-observed[6]-.86)<.055,(seat,observed)
        print('PASS missed heavy into a buffered cut in 0.86 s on all four peers',flush=True)
        # Start a new sequence from a walk. A second hold in the
        # twist commits the dive, and one tap answers the empty slam.
        g.do(2,'look -9 180')
        before=len(g.actors('sword_attack'))
        for i in range(1,4):
            act('tap',i)
        # Press through the sweep instead of waiting a full extra
        # client round trip for its animation before starting to hold.
        g.do(2,'tap')
        leap=act('press',8)
        g.do(2,'release')
        g.blade(2,lambda s:s.clock>leap.clock+.29)
        slam=act('press',6)
        g.do(2,'release')
        g.blade(2,lambda s:s.clock>slam.clock+.59)
        act('tap',1)
        g.blade(2,lambda s:s.action==0 and s.stamina==100)
        assert not g.actors('sword_hit')
        assert [e['details']['action'] for e in g.actors('sword_attack')[before:]]==[
            'light_1','light_2','light_3','light_4','spinning_leap','heavy','light_1']
        observed=None
        for seat,(_,log) in g.children.items():
            links={}
            for line in log.read_bytes().splitlines():
                if b'BLADE_LINK ' not in line:
                    continue
                who,actor,prev,move,start=map(float,line.split(b'BLADE_LINK ')[1].split())
                assert who==seat and actor==2
                links[prev,move]=start
            last=[links[p] for p in ((3,4),(4,8),(8,6),(6,1))]
            for a,b,dt in zip(last,last[1:],(.402,1.156,.86)):
                assert abs(b-a-dt)<.055,(seat,last)
            assert observed is None or last==observed,(seat,last,observed)
            observed=last
        print('PASS 4 peers saw the same fourth cut, launch, flip and rising cut',flush=True)
        # Start a hold near the end of the sweep. Its quarter-second
        # threshold falls after the full animation has finished.
        g.do(2,'look -9 0')
        for cut in range(1,5):
            sweep=act('tap',cut)
        g.blade(2,lambda s:s.clock>=sweep.clock+.36 and s.action==4)
        late=act('press',8)
        g.do(2,'release')
        assert late.clock-sweep.clock>=.59
        g.blade(2,lambda s:s.action==0 and s.stamina==100)
        assert not g.actors('sword_hit')
        print('PASS late hold completed after the sweep and still launched',flush=True)
        for i in range(5):
            action=act('roll',12)
            assert action.stamina>=100-18*(i+1),action
            # Turn during each roll. Waiting until the next one gives
            # stamina time to refill and tests a different input sequence.
            g.do(2,'look -9 '+str(180*((i+1)%2)))
            rested=g.blade(2,lambda s:s.action==0)
        assert 10<=rested.stamina<18, rested
        g.do(2,'roll')
        time.sleep(.13)
        refused=g.blade(2,op='sample')
        assert refused.stamina>=rested.stamina and refused.action==0,refused
        assert len(g.actors('player_dodged'))==5
        g.blade(2,lambda s:s.stamina==100)
        print('PASS six roll requests, five paid rolls, stamina rejection and refill',flush=True)
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    check()
