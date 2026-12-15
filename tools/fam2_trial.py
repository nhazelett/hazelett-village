"""Fresh private family run through both chapters, repeat visit, save and eight seats."""
from ww1_trial import *
import st3_trial, st4a_trial, st4b_trial, ww1_trial
import traceback
from contextlib import contextmanager

report=out/'steps.md'
def log(line):
    print(line,flush=True)
    with report.open('a',encoding='utf8') as f:f.write(line+'\n')

@contextmanager
def step(key):
    begin=time.monotonic()
    try:
        yield
        assert (out/(key+'.jpg')).stat().st_size>1000,key
    except Exception:
        lines=traceback.format_exc().splitlines()
        log(f"| {key} | FAIL | {time.monotonic()-begin:.1f} | {lines[-1][:200].replace('|','/')} |")
        raise
    else:
        log(f"| {key} | PASS | {time.monotonic()-begin:.1f} | |")

def verify(n,blades,site,ore):
    rows=expect(day=5,peers=n,wall=False,stone_lit=True,cleared=True,band=4,rack=True,
                blades=blades,forge=site,ore=ore,heat=ore*2,smith_level=3,gates=True)
    for seat in [1,2,3,4]:
        if seat in rows:
            r=rows[seat]
            assert r["gear"]["kind"]=="sword" and blades[r["actor"]]==r["name"]
    return rows

def family():
    os.environ.pop('TRIAL_GATES',None)
    report.write_text('| Step | Result | Seconds | Failure |\n|---|---|---:|---|\n')
    with step("08-morning"):
        st3_trial.third()
        expect(day=4,step=0)
        h=expect()[1]
        site=h['forge']
        ore=h['ore']
        assert ore==11 and len(site)==2 and h["heat"]==22
    with step("09-hare"):
        lesson()
        blades=expect()[1]['blades']
    with step("20-morning"):
        wood()
        verify(4,blades,site,ore)
    with step("29-returned"):
        send("age",seconds=75)
        time.sleep(1)
        route()
        send('party',xy=[0,4])
        g.stop()
    with step('30-restart'):
        for i in party:g.launch(i)
        verify(4,blades,site,ore)
        snap('30-restart',[site[0],3.4,site[1]+9],[site[0],2,site[1]])
    with step('31-eight'):
        send("midday")
        for i in range(5,9):g.launch(i)
        rows=verify(8,blades,site,ore)
        assert len(set(r["actor"] for r in rows.values()))==8
        print("Late arrivals",[(r["name"],r["at"]) for r in rows.values()])
        snap("31-eight",[1,6,10],[0,1,0])
    with step('32-left'):
        send('quit',[5,6,7,8])
        verify(4,blades,site,ore)
        snap('32-left',[1,6,10],[0,1,0])
    with step('33-rejoined'):
        for i in range(5,9):g.launch(i)
        verify(8,blades,site,ore)
        snap('33-rejoined')
        g.stop()
    for file in out.glob('player-*.log'):
        errors=[l for l in file.read_text(errors='replace').splitlines() if l.startswith(('ERROR:', 'SCRIPT ERROR:'))]
        if errors:print(file.name,errors[:8])
    print("FAM2 complete",flush=True)
if __name__=='__main__':execute(family)
