"""Check an in-progress Stump reopens with the same health across late arrivals."""
from st3_trial import *
def check():
    start(5)
    x,z=expect()[1]['forge']
    send('party',xy=[x-4,z+1],radius=1.8)
    send('help',party,task='lesson-gift')
    send('next',party)
    send('oak')
    expect(preview=True,oak=480)
    send('party',xy=[-218,-74],radius=.5)
    time.sleep(1.9)
    positions=[row["oak_at"] for row in expect().values()]
    print("Four views after pursuit",positions,flush=True)
    assert all(-78.5<z<-75 for x,z in positions)
    assert max(z for x,z in positions)-min(z for x,z in positions)<.35
    send('close',id='whisperwood-stump')
    send('hit',party,id='whisperwood-stump',taps=2)
    send('party',xy=[-218,-70])
    hp=expect()[1]['oak']
    assert 0<hp<480,hp
    print('All four landed at',hp,flush=True)
    expect(oak=hp)
    g.stop()
    for i in party:g.launch(i)
    expect(day=5,oak=hp,peers=4,preview=True)
    for i in range(5,9):g.launch(i)
    expect(day=5,peers=8,oak=hp,preview=True)
    time.sleep(1)
    positions=[row["oak_at"] for row in expect().values()]
    print("Eight views back at home",positions,flush=True)
    assert all(abs(x+218)<.2 and abs(z+80)<.2 for x,z in positions)
    snap('08-guests')
    send('quit',[5,6,7,8])
    expect(peers=4,oak=hp)
    send('oak')
    expect(oak=-1,preview=False)
    g.stop()
    for log in out.glob("player-*.log"):
        assert not any(line.startswith(("ERROR:","SCRIPT ERROR:")) for line in log.read_text(errors="replace").splitlines()), log.name
    print('PASS wounded save and reopen, 4 to 8 to 4, host disabled preview',hp,flush=True)
if __name__=='__main__':execute(check)
