"""Verify all captions in a local Unreal build without logging the script."""
import argparse
from pathlib import Path

import test_trail
from play import ROOT
from prepare_package import RETIRED, captions, fingerprint, opening_cues


def check_words(group, expected, problem=0):
    for seat in group.children:
        request = group.send(seat,'captions')
        group.wait(seat)
        label = f'CAPTION_SAMPLE {seat} {request} '
        log = group.children[seat][1].read_text(errors='replace')
        count, value, error = map(int, log.rsplit(label,1)[1].splitlines()[0].split())
        assert (count, value) == (41, fingerprint(expected)), f'Check captions at seat {seat}'
        assert error == (problem if seat==1 else 0), (seat, error)


def check(count, retired=None):
    data = (ROOT/'Homecoming.txt').read_bytes()
    assert data == (ROOT/'World/Homecoming.recovery').read_bytes()
    assert fingerprint(data) != RETIRED
    cues = opening_cues(Path(__file__).resolve().parents[1]/'Source/Village/CampDialogue.cpp')
    for number, (words, (start, end, _)) in enumerate(zip(captions(data), cues),1):
        assert len(words)<=17*(end-start), f'Check pace at caption {number}'
    print('PASS 41 captions within reading time. Working and recovery copies match')
    test_trail.PORT = 17915
    group = test_trail.Trail(count)
    script = group.path/'Homecoming.txt'

    def watching(take):
        for seat in group.children:
            group.wait(seat,lambda s:s.take==take and s.story and s.lines==41)

    def skip(take):
        for seat in group.children:
            group.do(seat,'skip')
        for seat in group.children:
            group.wait(seat,lambda s:s.take==take and not s.story)

    try:
        group.start()
        watching(1)
        assert not script.exists()
        check_words(group,data)
        group.do(1,'save')
        group.stop()
        group.start()
        watching(1)
        check_words(group,data)
        skip(1)
        group.do(1,'key R down')
        watching(2)
        group.do(1,'key R up')
        check_words(group,data)
        skip(2)
        print(f'PASS {count} peers read the packaged 41 captions at launch, mid-scene reload and replay')
        # A damaged edit must not replace the last complete draft.
        script.write_bytes(b'01 | Interrupted.')
        group.do(1,'replay')
        watching(3)
        check_words(group,data,2)
        skip(3)
        if retired:
            old = retired.read_bytes()
            assert fingerprint(old)==RETIRED
            script.write_bytes(old)
            group.stop()
            group.start()
            group.do(1,'replay')
            watching(4)
            check_words(group,data,-2)
            skip(4)
            print(f'PASS {count} peers rejected the retired export after restart and replay')
        assert captions((group.path/'Homecoming.last-good').read_bytes())==captions(data)
        print(f'PASS {count} peers retained all 41 captions through a partial save')
    finally:
        group.stop()
    group.check_logs()


if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--retired',type=Path)
    args = parser.parse_args()
    check(args.count,args.retired)
