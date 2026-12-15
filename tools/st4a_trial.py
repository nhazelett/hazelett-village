from st3_trial import *
os.environ["TRIAL_GATES"]="on"
def lesson():
    send("party",xy=[0,0],radius=4.1)
    send("help",party,task="lesson-gift")
    time.sleep(1)
    expect(scene='Tobin')
    snap('01-sword')
    h=expect()[1]
    assert sorted(h['blades'].values())==['Ash','Fern','Juniper','Rowan'],h['blades']
    print('Etched',h['blades'])
    send('next',party)
    x,z=h['forge']
    send('party',xy=[x-6,z+4])
    snap('02-post-front',[x-4,1.8,z+5],[x-4,1,z+1])
    snap('02-post-side',[x-.8,1.8,z+1],[x-4,1,z+1])
    snap('03-rack',[x+9,3,z+4],[x+2.5,1.4,z])
    for _ in range(6):
        send("strike_post")
        print('practice',expect()[1]['practice'])
        if expect()[1]['step']==1:break
    expect(step=1)
    send('move',xy=[-10,73.6])
    snap('04-marker-front',[-10,3,78],[-10,1,72])
    snap('04-marker-side',[-5,3,72],[-10,1,72])
    send('help',task='lesson-prints')
    expect(guide=True)
    snap('05-pip',[-7,2.6,76],[-10,1.4,73.6])
    expect(scene='Mayor')
    snap('06-mayor')
    send('next',party)
    expect(scene='Wren')
    snap('07-wren')
    send('next',party)
    send('age',seconds=12)
    snap('08-prints',[-10,3.4,74],[-18,0,72])
    for x in [-14,-18,-20,-21,-22,-23,-24,-25]:
        send('move',xy=[x,72])
        print("Lesson",x,expect()[1]['track'])
    expect(step=2)
    snap('09-hare',[-26,1.6,74],[-30,.32,72])
def run():
    start(4)
    lesson()
    g.stop()
    for i in party:g.launch(i)
    rows=expect(day=4,peers=4,step=2)
    assert all(len(r["blades"])==4 for r in rows.values())
    print('PASS restart')
    g.stop()
if __name__=='__main__':execute(run)
