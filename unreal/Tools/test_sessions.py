"""Verify that a returning guest keeps the host's logs together."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import play
import session_logs


class SessionTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.saved = Path(tmp.name)/"Saved"
        self.logs = self.saved/'Logs'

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
