"""Run into a live Thornling with the normal guest controls."""
import argparse
import json
from test_thorns import Battle


def check(lag, render):
    g=Battle(4,render=render,story=False)
    g.seed([(-4565,120,0),(-4544,-312,0),(587,240,90),(647,145,90)])
    data=json.loads(g.save.read_bytes())
    for n in (1,2):
        data['players'][f'local-{n}']['area']='whisperwood'
    data['whisperwood']=dict(v=1,
        thornling_01=dict(x_cm=-3175,y_cm=-312,health=35,pattern=0,regrow_seconds=0.),
        thornling_02=dict(x_cm=-2820,y_cm=-78,health=0,pattern=0,regrow_seconds=175.))
    g.save.write_text(json.dumps(data))
    flags=['-BladeFlow']
    if lag:
        flags.extend([f'-PktLag={lag}', '-PktLagVariance=4'])
    try:
        g.start(flags)
        g.agree(3,True)
        g.consensus(0,35,0)
        g.blade(2,lambda x:x.lock==1,op='focus')
        # Hold forward as the Thornling runs at us. The earlier
        # blows may miss, depending on when the host hears the taps.
        g.blade(2,lambda s:s.ax-s.x<=1025.,op='walk 2.40 0')
        for move in (1,2,3,4):
            g.blade(2,lambda s:s.action==move,op='tap',seconds=3)
        g.blade(2,lambda s:s.action==0)
        events=g.actors('sword_hit')
        print('Hits',[(r['details']['action'],r['details']['amount']) for r in events],flush=True)
        assert [r['details']['action'] for r in g.actors('sword_attack')]==[f'light_{m}' for m in range(1,5)]
        assert all(r['actor']=='local-2' and r['target']=='thornling_01' for r in events)
        assert sum(r['details']['action']=='light_4' for r in events)==1
        amounts={'light_1':10,'light_2':10,'light_3':12,'light_4':14}
        assert all(r['details']['amount']==amounts[r['details']['action']] for r in events)
        hp=max(0,35-sum(r['details']['amount'] for r in events))
        g.consensus(0,hp,0)
        print('PASS moving fourth cut hit once, four seats agree',hp,'HP',flush=True)
        stamp=set()
        for seat,(_,log) in g.children.items():
            samples=[list(map(float,l.split('BLADE_FOOT ')[-1].split()))
                     for l in log.read_text(errors='replace').splitlines() if 'BLADE_FOOT ' in l]
            assert samples and all(who==seat and player==2 and action==4 for who,player,action,*rest in samples)
            kicks=[r for r in samples if r[5]>=r[4]]
            assert kicks,seat
            stamp.update((q[4],q[5]) for q in kicks)
            # Use the host clock for identity. The local pawn can
            # predict past the plant before the correction arrives.
            back=max(a[6]-b[6] for i,a in enumerate(samples) for b in samples[i:])
            assert 28.<back<169.,(seat,samples)
            print('Seat',seat,len(kicks),'samples after plant, visible return',round(back,1),'cm',flush=True)
        assert len(stamp)==1 and all(.27<=t-a<.40 for a,t in stamp),stamp
        checkpoint=g.checkpoint()
        assert checkpoint['whisperwood']['thornling_01']['health']==hp
        g.stop()
        before=g.actors('sword_hit')
        g.start(['-BladeFlow'])
        g.agree(3,True)
        for seat in g.children:
            g.blade(seat,lambda s:s.a==hp and s.action==0,op='sample')
            assert 'BLADE_FOOT ' not in g.children[seat][1].read_text(errors='replace')
        assert before==g.actors('sword_hit')
        print('PASS four seats reloaded without repeating the cut or the kick')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--lag-ms',type=int,choices=(0,15,30,45),default=0)
    p.add_argument('--render',type=int,choices=(0,2),default=0)
    args=p.parse_args()
    check(args.lag_ms,args.render)
