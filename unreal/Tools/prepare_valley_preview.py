"""Prepare optional post-tutorial previews from two isolated test_solo runs.

Set CAMP_PACKAGE to the Development package's Village folder. Pass test_solo's
Willow and River world.json paths, in that order. Production saves, settings and
existing previews are never replaced. Test fixtures are local, never committed.
"""
import argparse
import json
import math
from pathlib import Path

from test_hunt import field
from test_lessons import page
from test_valley import position, start
from test_visits import Visits, rename, SWORDS


def dress_guest(g):
    # Both tutorial runs start in the default shirt. Give the second
    # example a distinct silhouette so it is clear which window is whose.
    path=g.homes['River']
    assert not g.children and g.path in path.parents and path not in g.originals
    guest=g.home('River')
    guest['players']['local-1']['look']=dict(model='village_09',outfit='homespun_04',handkerchief=True)
    path.write_text(json.dumps(guest),encoding='utf-8')


def prepare(worlds):
    g=Visits(worlds)
    assert g.names==['Willow','River']
    package=g.path.parents[2]
    if not (package/'Binaries/Win64/Village.exe').is_file() or g.path.parent.name!='Tests':
        raise ValueError('Select a packaged Development build with CAMP_PACKAGE')
    demos=[g.path.parent/'2026122197',g.path.parent/'2026122196']
    if any(p.exists() for p in demos):
        raise FileExistsError('This package already has a preview')
    prepared={}
    try:
        dress_guest(g)
        for name,sword in zip(g.names,SWORDS):
            g.play([name],False)
            outfit=g.home(name)['players']['local-1']['look']
            start(g)
            assert page(g,1).ready
            if field(g,1).players[1].name!=sword:rename(g,1,sword)
            g.checkpoint()
            g.stop()
            assert len(g.home(name)['players'])==1
            assert g.home(name)['players']['local-1']['look']==outfit
            prepared[demos[0]/'Worlds'/g.save.parent.name/'world.json']=g.save.read_bytes()

        # The single-player walk begins facing the open wagon road, without
        # using a portal or changing anything about the two visiting profiles.
        g.play(['Willow'],False)
        position(g,{1:(0.,2500.,93.,90.)})
        start(g)
        here=g.do(1,'look -9 90')
        assert abs(here.y-2500.)<10 and abs(here.x)<10 and here.ground
        g.checkpoint()
        g.stop()
        doc=g.home('Willow')
        assert abs(doc['players']['local-1']['yaw']+math.pi*.5)<.1
        prepared[demos[1]/'Worlds'/g.save.parent.name/'world.json']=g.save.read_bytes()
    finally:
        g.stop()
    g.inspect()
    for path,data in prepared.items():
        path.parent.mkdir(parents=True,exist_ok=False)
        with path.open('xb') as out:out.write(data)
        assert path.read_bytes()==data
    print('PASS separate six-day visitors, two named swords, solo start facing the road, original saves unchanged')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',action='append',type=Path,required=True)
    args=parser.parse_args()
    prepare(args.world)
