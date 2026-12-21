"""Verify that a returning guest keeps the host's logs together."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import play
import session_logs
import prepare_package
import test_trail


class SessionTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.saved = Path(tmp.name)/"Saved"
        self.logs = self.saved/'Logs'

    def test_trail_reader_busy(self):
        with patch.object(test_trail, 'ROOT', self.saved.parent):
            group = test_trail.Trail(4)
        group.send(2, 'sample')
        original = Path.replace
        attempts = []

        def reader_busy(src, dest):
            attempts.append(src.read_text())
            self.assertEqual(dest.read_text(), '1 sample')
            if len(attempts)<3:
                raise PermissionError('reader still open')
            return original(src, dest)

        with patch.object(Path, 'replace', reader_busy):
            self.assertEqual(group.send(2, 'guard'), 2)
        self.assertEqual(attempts, ['2 guard']*3)
        self.assertEqual(group.signal(2).read_text(), '2 guard')

    def test_hearth_route(self):
        from types import SimpleNamespace
        import test_welcome as day
        # Two successive inputs used to send a guest back and forth while
        # the other three stood between the fire and the stockpile.
        poses = [(43.4,172.9), (97.6,-140.5), (172.9,388.3), (396.8,152.3)]
        group = SimpleNamespace(children=range(1,5), wait=lambda i:
                                SimpleNamespace(x=poses[i-1][0], y=poses[i-1][1]))
        points = dict(pile=(-30,265), lane_a=(324,-265), lane_b=(352,266),
                      lane_c=(-246,677), lane_d=(265,1440))
        with patch.object(day,'POINTS',points), patch.object(day,'SCENERY',[]):
            for start in (poses[1],(139.3,-57.0)):
                next_point = day.route(group,2,start,points['pile'],227)
                self.assertGreater(next_point[1],start[1])

    def test_opening_pace(self):
        source = Path(__file__).resolve().parents[1]/'Source/Village/CampDialogue.cpp'
        cues = prepare_package.opening_cues(source)
        # Exercise the longer edits without publishing the host's script.
        lengths = [26,5,23,39,32,31,61,31,37,53,62,45,73,60,15,28,7,17,33,58,22,
                   70,59,44,26,65,21,52,45,27,23,31,63,40,33,60,51,22,52,18,48]
        self.assertEqual(len(cues), len(lengths))
        previous = 0.
        for number, (start, end, _) in enumerate(cues, 1):
            with self.subTest(line=number):
                self.assertGreaterEqual(start, previous)
                self.assertGreater(end, start)
                self.assertLessEqual(lengths[number-1], 17*(end-start))
            previous = end
        self.assertEqual(cues[16][:3], (60.79, 62.06, 'Baxter'))
        self.assertEqual(cues[32][2], 'Barnaby')
        self.assertGreaterEqual(cues[32][1]-cues[32][0], 4.)
        self.assertLessEqual(previous, 126.8)  # The fade back to camp begins here.

    @staticmethod
    def sample_script():
        return ('# A private rehearsal.\n'+'\n'.join(
            '29  1:32  Mayor Hale  | [pause]' if i==29 else f'{i:02d} | Cue {i}.'
            for i in range(1,42))).encode('utf-8-sig')

    def test_script_upgrade(self):
        project, village = self.saved.parent/'Source', self.saved.parent/'Village'
        project.mkdir()
        village.mkdir()
        source, script = project/'Homecoming.txt', village/'Homecoming.txt'
        backup = village/'World/Homecoming.recovery'
        old = self.sample_script()
        new = old.replace(b'Cue 4.', b'Down the lane.').replace(b'[pause]', b'Another note.')
        source.write_bytes(new)
        script.write_bytes(old.replace(b'\n',b'\r\n'))
        with patch.object(prepare_package,'RETIRED',prepare_package.fingerprint(old)):
            prepare_package.install_script(village,project)
            self.assertEqual(script.read_bytes(), new)
            self.assertEqual(backup.read_bytes(), new)
            script.unlink()
            source.unlink()
            prepare_package.install_script(village,project)
            self.assertEqual(script.read_bytes(), new)
            backup.unlink()
            script.write_bytes(old)
            with self.assertRaises(ValueError):
                prepare_package.install_script(village,project)
            self.assertEqual(script.read_bytes(), old)
        source.write_bytes(new)
        mine = new.replace(b'Cue 1.',b'More edits.')
        script.write_bytes(mine)
        prepare_package.install_script(village,project)
        self.assertEqual(script.read_bytes(), mine)
        self.assertEqual(source.read_bytes(), new)
        self.assertEqual(backup.read_bytes(), mine)
        for bad in (old[:120],old.replace(b'12 |', b'13 |'),old.replace(b'Cue 3.', b''),
                    old.replace(b'Cue 9.',b'a'*113),old.replace(b'Cue 2.', b'A | B')):
            with self.assertRaises(ValueError):
                prepare_package.fingerprint(bad)

    def test_family_launcher(self):
        folder = self.saved.parent/'Windows'
        project = folder/'Village'
        binary = project/'Binaries/Win64/Village-Win64-Shipping.exe'
        binary.parent.mkdir(parents=True)
        binary.touch()
        (folder/'Village.exe').touch()
        draft = self.saved.parent/'private.txt'
        draft.write_bytes(self.sample_script())
        prepare_package.prepare(folder, draft)
        script = project/'Homecoming.txt'
        lines = script.read_text(encoding='utf-8-sig').splitlines()
        labels = [line[:2] for line in lines if line and not line.startswith('#')]
        self.assertEqual(labels, [f'{i:02d}' for i in range(1,42)])
        pause, = (line for line in lines if line.startswith('29 '))
        self.assertEqual(pause.split('|')[-1].strip(), '[pause]')
        self.assertIn('Mayor Hale', pause)
        self.assertIn('1:32', pause)
        edited = script.read_bytes().replace(b'[pause]', 'Keep the notes.\u2026'.encode('utf-8'))
        draft.write_bytes(edited)
        script.unlink()
        prepare_package.prepare(folder, draft)
        self.assertEqual(script.read_bytes(), edited)
        self.assertEqual(draft.read_bytes(), edited)
        script.write_text('My draft', encoding='utf-8')
        prepare_package.prepare(folder, draft)
        self.assertEqual(script.read_text(encoding='utf-8'), 'My draft')
        reports = (folder/'Open-Reports.cmd').read_text()
        self.assertIn(r'%LOCALAPPDATA%\Hazelett Village\Reports', reports)
        self.assertIn('explorer.exe "%reports%"', reports)
        menu = (folder/'Play-Campfire.cmd').read_text()
        self.assertIn('-UserDir="%~dp0Village"', menu)
        self.assertIn('-MULTIHOME=127.0.0.1', menu)
        with patch.object(play, 'ROOT', project), patch.object(play, 'SHIPPING', binary), \
                patch.object(play, 'PROJECT', project/'Village.uproject'), \
                patch.object(play, 'BINARY', binary.with_name('Village.exe')), \
                patch.object(play.subprocess, 'Popen') as launch, patch.object(play, 'wait_for') as wait:
            play.run(4, None)
            self.assertEqual(launch.call_count, 4)
            self.assertEqual(wait.call_args.args[2], 'CAMP_MENU ready')
            session = None
            for seat, call in enumerate(launch.call_args_list, 1):
                args = call.args[0]
                self.assertEqual(Path(args[0]), binary)
                self.assertIn(f'-CampSeat={seat}', args)
                self.assertIn(f'-UserDir={project}', args)
                self.assertIn('-MULTIHOME=127.0.0.1', args)
                self.assertFalse(any('?Slot=' in x for x in args))
                number = next(x.split('=',1)[1] for x in args if x.startswith('-CampSession='))
                self.assertTrue(number.isdecimal())
                if session is None:
                    session = number
                self.assertEqual(number, session)
            (project/'Saved/Logs'/session/'instance-1.log').touch()
            play.run(4, None, join=3)
            args = launch.call_args.args[0]
            self.assertIn('-CampSeat=3', args)
            self.assertIn(f'-CampSession={session}', args)
            self.assertTrue(any(x.startswith('-CampReturn=') for x in args))
            with self.assertRaises(SystemExit):
                play.run(4, 7)
        binary.with_name('Village.exe').touch()
        with self.assertRaises(SystemExit):
            prepare_package.prepare(folder)

    def test_matched_fittings(self):
        for mode, choices in [('a',(7,10,11,14,15,18,19,22)), ('b',(8,9,12,13,16,17,20,21))]:
            self.assertEqual(play.wardrobe_choices(8, mode),choices)
            players, events = {}, []
            for slot, choice in enumerate(choices,1):
                code=play.FITTINGS[slot-1]
                look=dict(outfit='homespun_01', model='portrait_07' if choice%2 else 'village_09',
                          handkerchief=False, bottom=code, boots=code)
                key=f'local-{slot}'
                players[key]=dict(look=look)
                events.append(dict(verb='player_card_changed', actor=key, details=dict(look=look.copy())))
            play.check_wardrobe(dict(players=players),events,8,pairs=mode)
            players['local-3']['look']['boots']='region_17'
            with self.assertRaises(RuntimeError):
                play.check_wardrobe(dict(players=players),events,8,pairs=mode)

    def test_wardrobe_evidence(self):
        outfits = [
            dict(model='village_09', outfit='homespun_04', handkerchief=True),
            dict(model='portrait_07', outfit='homespun_04', handkerchief=True),
            dict(model='portrait_07', outfit='homespun_04', handkerchief=False),
            dict(model='village_09', outfit='homespun_04', handkerchief=False),
        ]
        roster = {f'local-{n}': {'look': look} for n, look in enumerate(outfits, 1)}
        world = dict(players=roster)
        changes = [dict(verb='player_card_changed', actor=k, details=dict(look=v['look']))
                   for k, v in roster.items()]
        play.check_wardrobe(world, changes, 4)
        play.check_wardrobe(world, [], 4, backup=True)
        for bad in (changes[:-1], changes+changes[:1], changes[:3]+changes[:1]):
            with self.assertRaises(RuntimeError):
                play.check_wardrobe(world, bad, 4)
        with self.assertRaises(RuntimeError):
            play.check_wardrobe(world, changes, 4, backup=True)
        roster['local-3']['look'] = outfits[1]
        with self.assertRaises(RuntimeError):
            play.check_wardrobe(world, changes, 4)

    def test_requires_host(self):
        with self.assertRaises(SystemExit):
            play.session_folder(self.logs, join=3)

    def test_return_and_archive(self):
        host = play.session_folder(self.logs)
        for i in range(1,5):
            (host / f'instance-{i}.log').write_bytes(b'original')
        test = play.session_folder(self.logs, test=11)
        (test/'instance-1.log').write_bytes(b'unrelated test')
        events = self.saved/'Worlds/campfire/events.jsonl'
        events.parent.mkdir(parents=True)
        events.write_bytes(b'live')
        other = self.saved/'Tests/11/events.jsonl'
        other.parent.mkdir(parents=True)
        other.write_bytes(b'test')
        with patch.object(play,'ROOT', self.saved.parent), patch.object(play,'editor',return_value='editor'), \
                patch.object(play.subprocess,'Popen') as launch:
            play.run(4,None,join=3)
            argv = launch.call_args.args[0]
            self.assertIn('-CampSeat=3', argv)
            self.assertFalse(any('?Slot=' in arg or '?listen' in arg or '127.0.0.1:' in arg for arg in argv))
            rejoined = Path(next(arg.split('=',1)[1] for arg in argv if arg.startswith('-abslog=')))
        self.assertEqual(rejoined.parent, host)
        self.assertTrue(rejoined.name.startswith('instance-3-rejoin-'))
        rejoined.write_bytes(b'returned')
        # Make ordering deterministic even on a filesystem with coarse timestamps.
        session_logs.os.utime(test/'instance-1.log', (1,1))
        with patch.object(session_logs,'ROOT', self.saved), patch.object(session_logs.os,'startfile',create=True) as show:
            session_logs.collect()
            show.assert_called_once_with(host)
        with ZipFile(next(host.glob('Campfire-*.zip'))) as bundle:
            self.assertEqual(len(bundle.namelist()),6)
            self.assertEqual(bundle.read('instance-3.log'),b'original')
            self.assertEqual(bundle.read(rejoined.name),b'returned')
            self.assertEqual(bundle.read('events.jsonl'),b'live')


if __name__ == '__main__':
    unittest.main()
