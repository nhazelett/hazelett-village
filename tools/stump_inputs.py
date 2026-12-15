"""Play the Stump on foot with repeated clicks or defensive inputs."""
from st3_trial import *
def check():
    party[:]=[1]
    start(5)
    x,z=expect()[1]['forge']
    send('party',xy=[x-4,z+1],radius=1.8)
    send('help',party,task='lesson-gift')
    send('next',party)
    send('party',xy=[-241,39])
    send('stone')
    send('party',xy=[-218,-87.7],radius=0)
    send('oak')
    expect(oak=480,preview=True)
    snap('01-front',[-218,1.95,-74.1],[-218,1.3,-80])
    snap('02-side',[-211.6,2.1,-80],[-218,1.3,-80])
    (out/'record').write_text('03-battle')
    send('party',xy=[-218,-86],radius=0)
    send('duel_stump',defend=not bool(os.getenv("MASH")))
    time.sleep(2.1)
    (out/'record').write_text('')
    g.stop()
    log=(out/'player-1.log').read_text(errors='replace')
    assert not any(line.startswith(('ERROR:', 'SCRIPT ERROR:')) for line in log.splitlines())
    print(next(line for line in log.splitlines() if line.startswith('DUEL')))
if __name__=='__main__':execute(check)
