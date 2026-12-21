"""Use the actual title through two private saves and a mid-line restart."""
import argparse

from test_lessons import page, press, start
from test_skills import saved
from test_solo import Profile, standalone
from test_story import agree


class ThroughTitle(Profile):
    def destination(self, seat):
        assert seat==1
        return ['-ProfileProof', f'-MenuProof={self.name[-1]}'], False


def check(render):
    g=ThroughTitle('Camper1',render)
    try:
        for n in (1,2,1,2):
            g.select(f'Camper{n}')
            before=g.save.is_file()
            other=g.save.parent.parent/f'camper-{3-n}'/'world.json'
            previous=other.read_bytes() if other.exists() else None
            g.start()
            agree(g,'meet_bramble',day=1,wood=0)
            if before:
                page(g,kind='speech',mission='first_fire',line=n-1)
            else:
                start(g,'first_fire')
                if n==2:
                    press(g,'space')
                    page(g,kind='speech',mission='first_fire',line=1)
            g.stop()
            info=saved(g)
            assert list(info['players'])==['local-1'] and info['players']['local-1']['name']==g.name
            assert len(g.actors('conversation_started'))==1
            assert not g.actors('briefing_heard') and not g.actors('mission_started')
            assert not (g.path/'world.json').exists()
            assert previous==(other.read_bytes() if other.exists() else None)
            text=g.logs[-1].read_text(errors='replace')
            standalone(text)
            assert text.index('CAMP_MENU ready')<text.index('SOLO_MENU locked')<text.index('CAMP_PLAY ready')
        print('PASS two players entered through Play solo, resumed different lines, both hosting and joining locked')
        print('PASS no listeners and the other village stayed byte-identical')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--render',type=int,choices=(0,1),default=0)
    check(parser.parse_args().render)
