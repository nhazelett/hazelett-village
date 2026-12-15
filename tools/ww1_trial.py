"""Follow the authored path in stages. Only movement and respawn requests are staged."""
from st4b_trial import *

def fight(name,key):
    prefix='whisperwood-'+name
    (out/'record').write_text(key)
    kills=set()
    for i in range(95):
        rows=expect()
        for retry in range(5):
            if not any(r['down'] for r in rows.values()):break
            print('Using lit gate',flush=True)
            send('recover')
            rows=expect()
        assert not any(r['down'] for r in rows.values()),'recovery stalled'
        foes={k:v for k,v in rows[1]['foes'].items() if k.startswith(prefix)}
        if not foes:
            (out/'record').write_text('')
            print("Cleared",name,len(kills),flush=True)
            assert kills
            return
        foe=min(foes,key=lambda k:(k=='whisperwood-grove-0',foes[k][0]))
        kills.add(foe)
        print("Engage",foe,foes[foe][0],flush=True)
        send('close',id=foe)
        send('hit',party,id=foe,taps=4 if len(party)==1 else 2)
    raise AssertionError(foes)

def route():
    send('party',xy=[0,6])
    send('measure',place='village')
    send('party',xy=[-241,39],radius=.85)
    send('stone')
    expect(stone_lit=True,wall=False)
    snap('21-gate')
    for key,zone,points in [
            ('22','gate',[[-244,30],[-244,21]]),
            ('23','hollow',[[-251,1],[-262,-10],[-260,-23]]),
            ('24','ridge',[[-270,-41],[-281,-47]]),
            ('25','grove',[[-270,-52],[-257,-53],[-240,-55]])]:
        (out/'record').write_text(key+'-a-trail')
        for point in points:send('party',xy=point)
        if zone=='ridge':
            (out/'record').write_text('')
            send('measure',place='ridge')
        if zone=='gate':
            count=len(expect()[1]['foes'])
            print('Population',count,flush=True)
            assert count==(11 if len(party)==1 else 16)
        snap(key+'-b-'+zone)
        fight(zone,key+'-c-action')
    assert not expect()[1]['foes']
    send('age',seconds=271)
    time.sleep(.6)
    assert not expect()[1]['foes']
    send('party',xy=[-224,-65])
    snap('26-lights',[-222,1.2,-68],[-217,.35,-73])
    send('party',xy=[-217,-73],radius=.9)
    snap('27-shrine-arrival')
    snap('27-shrine-front',[-218.6,2.1,-74.6],[-214,2,-77])
    snap('27-shrine-side',[-210,2.3,-73],[-214,2,-77])
    (out/'record').write_text('28-return')
    for point in [[-224,-65],[-232,-56],[-253,-54],[-283,-51],[-260,-30],[-252,0],[-244,14],[-244,37]]:
        send('party',xy=point)
    snap('29-returned')
    assert not expect()[1]['foes']
    send('age',seconds=72)
    time.sleep(1)
    assert len(expect()[1]['foes'])==11
    for line in (out/'player-1.log').read_text(errors='replace').splitlines():
        if line.startswith('FRAME_MS'):print(line)
    print('PASS gate to shrine and back, occupied hold and empty reset',len(party))
def run():
    if os.environ.get("SOLO"):party[:]=[1]
    start(5)
    x,z=expect()[1]['forge']
    send('party',xy=[x-4,z+1],radius=1.8)
    send('help',party,task='lesson-gift')
    send('next',party)
    route()
    g.stop()
if __name__=='__main__':execute(run)
