"""Press F8 through Slate on a rendered host and guest. Requires Pillow."""
import argparse
from datetime import datetime
import hashlib
import json
import math
import time

from PIL import Image, ImageChops, ImageStat

from test_story import agree
from test_trail import Trail, same_place

NOTE = 'Private \u2014 caf\u00e9\nSecond line'
OPTIONS = ['-ReportProof']


def key(g, seat, op):
    return g.do(seat, 'report ' + op)


def check_state(g, seat, **expected):
    end = time.monotonic() + 4
    while True:
        key(g, seat, 'state')
        text = g.children[seat][1].read_text(errors='replace')
        line = text.rsplit('REPORT_STATE ', 1)[-1].splitlines()[0]
        state = {k: int(v) for k, v in (pair.split('=') for pair in line.split())}
        if all(state[k] == v for k, v in expected.items()):
            return state
        assert time.monotonic() < end, (seat, expected, state)


def receipt(g, *order):
    end = time.monotonic() + 4
    while True:
        rows = [row for row in g.events() if row['verb'] == 'playtest_report_saved']
        if len(rows) >= len(order):
            break
        assert time.monotonic() < end, 'missing receipt'
        time.sleep(.1)
    assert [row['actor'] for row in rows] == [f'local-{seat}' for seat in order]
    for row in rows:
        assert row['v'] == 1 and row['game_day'] == 4 and row['target'] == 'hazelett'
        assert set(row['details']) <= {'name', 'slot', 'look', 'color', 'area'}


def shot(g, seat):
    g.shot(seat)
    return g.path/f'view-{seat}-{g.pending[seat]}.png'


def verify(folder, seat, count, at, priority, before, dialog):
    assert {p.name for p in folder.iterdir()} == {'note.txt', 'log.txt', 'info.json', 'screenshot.png'}
    info = json.loads((folder/'info.json').read_bytes())
    assert info['note'].replace('\r\n', '\n') == NOTE == (folder/'note.txt').read_text(encoding='utf-8')
    assert info['priority'] == priority and priority in folder.name
    assert info['role'] == ('guest' if seat > 1 else 'host')
    assert info['executable_utc'] and info['instance'] == seat
    assert info['players'] == count and info['slot'] == seat and info['display_name']
    assert info['version'] and info['scene'] and info['time_utc'] and info['built']
    assert datetime.fromisoformat(info['time_utc']).tzinfo
    assert (info['area'], info['day'], info['step'], info['mission']) == ('village', 4, 'take_sword', 'swords')
    assert not info['downed'] and not info['in_combat'] and not info['opening']
    assert math.dist(info['position'], [at.y/100, at.z/100, -at.x/100]) < .06
    log = (folder/'log.txt').read_text(encoding='utf-8')
    assert 'CAMP_PLAY ready' in log and 0 < len(log.splitlines()) <= 600
    assert all(x not in log for x in ('Second line', 'abslog=', ':/', ':\\'))
    with Image.open(folder/'screenshot.png') as png:
        assert png.format == 'PNG' and png.size == (1280, 720)
        saved = png.convert('RGB')
        assert max(ImageStat.Stat(saved).stddev) > 12
    # The fire, sky and characters can move. The image must still resemble
    # the moment before F8 more than the darkened editor with its text box.
    def delta(path):
        with Image.open(path) as image:
            diff = ImageChops.difference(saved, image.convert('RGB'))
            return sum(ImageStat.Stat(diff).mean)
    assert delta(before) < delta(dialog) * .65, (delta(before), delta(dialog))


def check(count):
    g = Trail(count, min(count, 2), story=False)
    reports = g.path/'Reports'
    writer = min(2, count)
    try:
        g.start([*OPTIONS, '-StoryDay=4'])
        agree(g, 'take_sword', day=4)
        for cancel in ['escape', 'open']:
            key(g, writer, 'open')
            check_state(g, writer, open=1, cursor=1, focus=1, move=0)
            key(g, writer, 'type')
            key(g, writer, cancel)
            check_state(g, writer, open=0, cursor=0, move=1, journal=0)
        assert not reports.exists()
        receipt(g)
        print('PASS Esc and F8 cancel discarded drafts, no files or receipts')

        before = shot(g, writer)
        at = key(g, writer, 'open')
        check_state(g, writer, open=1, focus=1, length=0)
        key(g, writer, 'repeat')
        key(g, writer, 'type')
        key(g, writer, 'important')
        state = check_state(g, writer, open=1, focus=1, journal=0, move=0)
        assert state['length'] >= len(NOTE), state
        dialog = shot(g, writer)
        if count > 1:
            check_state(g, 1, open=0, cursor=0, move=1)
            start = g.do(1, 'sample')
            g.do(1, 'walk .46 70', lambda s: math.hypot(s.x-start.x, s.y-start.y) > 28)
        same_place(at, g.do(writer, 'sample'))
        agree(g, 'take_sword', day=4)
        print(f'PASS {count} campers, F8 repeat ignored, keyboard and movement isolated while typing')

        # A file where the report root should be forces the real write to fail.
        reports.write_bytes(b'occupied')
        key(g, writer, 'save')
        check_state(g, writer, open=1, length=state['length'])
        receipt(g)
        assert reports.read_bytes() == b'occupied'
        reports.unlink()
        key(g, writer, 'save')
        check_state(g, writer, open=0, cursor=0, move=1)
        receipt(g, writer)
        first, = reports.iterdir()
        verify(first, writer, count, at, 'Important', before, dialog)
        key(g, writer, 'journal')
        check_state(g, writer, journal=1)
        key(g, writer, 'journal')
        check_state(g, writer, journal=0)
        print('PASS failed save kept draft, Ctrl+Enter retry, priority, Unicode, multiline, original frame, controls restored')

        key(g, 1, 'escape')
        check_state(g, 1, menu=1, cursor=1, move=0)
        before = shot(g, 1)
        at = key(g, 1, 'open')
        check_state(g, 1, menu=1, focus=1, length=0)
        key(g, 1, 'type')
        dialog = shot(g, 1)
        key(g, 1, 'click')
        check_state(g, 1, open=0, menu=1, cursor=1, move=0)
        receipt(g, writer, 1)
        second, = set(reports.iterdir()) - {first}
        verify(second, 1, count, at, 'Normal', before, dialog)
        key(g, 1, 'escape')
        check_state(g, 1, menu=0, move=1, cursor=0)
        print('PASS host saved by button, camp menu in PNG, Esc menu restored and resumed')

        def hashes():
            return {p: hashlib.sha256(p.read_bytes()).digest() for p in reports.glob('*/*')}
        originals = hashes()
        g.stop()
        g.start(OPTIONS)
        agree(g, 'take_sword', day=4)
        receipt(g, writer, 1)
        key(g, writer, 'open')
        check_state(g, writer, open=1, focus=1, length=0)
        key(g, writer, 'escape')
        check_state(g, writer, move=1, cursor=0)
        if count == 1:
            from test_lessons import page, start
            start(g, 'swords')
            check_state(g, 1, open=0, menu=0, cursor=1, move=0)
            key(g, 1, 'open')
            check_state(g, 1, open=1, focus=1)
            key(g, 1, 'type')
            key(g, 1, 'space')
            key(g, 1, 'escape')
            check_state(g, 1, open=0, menu=0, cursor=1, move=0)
            page(g, kind='speech', mission='swords', line=0)
            key(g, 1, 'space')
            page(g, kind='speech', line=1)
            key(g, 1, 'escape')
            check_state(g, 1, menu=0, move=1, cursor=0)
            assert [e['target'] for e in g.events() if e['verb']=='briefing_heard'] == ['swords']
            receipt(g, writer, 1)
            print('PASS F8 and typing kept the same line, Space continued and Esc skipped without pausing')
        g.stop()
        assert hashes() == originals and len(originals) == 8
        for path in [g.save, g.path/'events.jsonl', *g.logs]:
            assert b'Second line' not in path.read_bytes(), path.name
        g.check_logs()
        print(f'PASS {count} players restarted, identical files, fresh editor, two receipts, no note in save, events or logs')
    finally:
        g.stop()


def opening(count):
    """A guest starts watching before the late ClientRestart has settled."""
    g = Trail(count, min(count, 2), story=True)
    try:
        g.start(OPTIONS)
        g.agree(0)
        for seat in range(g.render, 0, -1):
            g.do(seat, 'sample', lambda s: s.story and s.lines == 41)
            for moment in ('before', 'during', 'after'):
                if moment == 'during':
                    key(g, seat, 'open')
                if moment == 'after':
                    key(g, seat, 'escape')
                editing = int(moment == 'during')
                check_state(g, seat, move=0, open=editing, cursor=editing)
                first = key(g, seat, 'startwalk')
                time.sleep(.4)
                key(g, seat, 'stopwalk')
                time.sleep(.3)
                last = g.do(seat, 'sample')
                assert last.story
                same_place(first, last)
            g.do(seat, 'skip', lambda s: not s.story)
            check_state(g, seat, move=1, cursor=0, open=0)
            first = key(g, seat, 'startwalk')
            time.sleep(.4)
            last = key(g, seat, 'stopwalk')
            assert math.dist(first[7:9], last[7:9]) > 24
        g.stop()
        g.check_logs()
        print(f'PASS {count} players, held W blocked before, during and after F8 in Homecoming, restored after skipping')
    finally:
        g.stop()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('players', type=int, choices=(1, 4, 8))
    parser.add_argument('--opening', action='store_true', help='Check held keys in the illustrated Homecoming sequence')
    args = parser.parse_args()
    (opening if args.opening else check)(args.players)
