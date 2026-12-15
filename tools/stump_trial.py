"""Run the actual game, stage travel and use the existing attack controls."""
from st3_trial import *

KEY='whisperwood-stump'
def check():
    if os.getenv('SOLO'):party[:]=[1]
    start(5)
    assert expect()[1]['oak']==-1
    x,z=expect()[1]['forge']
    send('party',xy=[x-4,z+1],radius=1.8)
    send('help',party,task='lesson-gift')
    send('next',party)
    send('party',xy=[-241,39])
    send('stone')
    if len(party)==1:send('practice_save')
    # Keep the party outside the previous camp's notice before the first swing.
    send('party',xy=[-218,-87.5] if len(party)>1 else [-218,-72],radius=.15)
    if len(party)>1:
        send('oak',[2])
        expect(oak=-1)
    send('oak')
    expect(oak=480,preview=True)
    if len(party)==1:send('practice_save')
    snap('01-front',[-218,2.25,-72.5],[-218,2,-80])
    snap('02-side',[-211,2.75,-80],[-218,2,-80])
    (out/'record').write_text('03-battle')
    start_time=time.monotonic()
    last=480
    split=False
    for i in range(80):
        rows=expect()
        if rows[1]['oak']<=0:break
        if any(row['down'] for row in rows.values()):
            print('Respawn',flush=True)
            send('recover')
        send('close',id=KEY)
        send('hit',party,id=KEY,taps=4)
        hp=max(0,expect()[1]['oak'])
        print('Oak',round(time.monotonic()-start_time,2),round(hp,2),flush=True)
        assert hp<=last
        last=hp
        if hp<=240 and not split:
            split=True
            snap('04-split',[-221.5,2.6,-73.9],[-218,1.6,-80])
            (out/'record').write_text('05-battle')
    assert last==0 and split
    time.sleep(2.4)
    snap('06-fallen')
    g.stop()
    for i in party:g.launch(i)
    expect(day=5,peers=len(party),oak=-1)
    expect(preview=True)
    send('oak')
    expect(preview=False)
    send('oak')
    expect(oak=480,preview=True)
    send('oak')
    expect(oak=-1)
    for log in out.glob("player-*.log"):
        assert not any(line.startswith(("ERROR:","SCRIPT ERROR:")) for line in log.read_text(errors="replace").splitlines()), log.name
    print('PASS mobile fight, save, restart and preview replay',len(party),flush=True)
    g.stop()
if __name__=='__main__':execute(check)
