"""Verify that a returning guest keeps the host's logs together."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from camp_link import CampLink
import play
import session_logs


class ClearingTest(unittest.TestCase):
    def test_wood_kit(self):
        data=json.loads((Path(__file__).resolve().parents[1]/'World/wood.json').read_bytes())
        village=data['village']
        self.assertEqual((village['center'],village['radius']),([0,0],64))
        self.assertEqual(data['bonfire'],dict(center=[0,0],radius=20))
        self.assertEqual([row['bounds'] for row in village['lots']],[[-3,-3,3,3],[-13,-13,-5,-7]])
        keys='floor wall doorway door window fence stairs roof ridge pillar lantern flat_roof'.split()
        prices=[2,2,2,1,2,1,3,2,1,1,1,2]
        self.assertEqual([(row['id'],row['wood'],row['stone']) for row in data['pieces'][:12]],
                         [(key,wood,int(key=='lantern')) for key,wood in zip(keys,prices)])

        self.assertEqual(data['carving_kit'],dict(wood=2,stone=1))
        self.assertEqual([row['id'] for row in data['pieces']],
                         [prefix+key for prefix in ('','timber_','stone_') for key in keys])
        for row in data['pieces']:
            self.assertTrue(row['label'])
            self.assertGreater(row['wood']+row['stone'],0)

    def test_stable_ids_and_sectors(self):
        data=json.loads((Path(__file__).resolve().parents[1]/'World/clearing.json').read_bytes())
        self.assertEqual(data['format'],1)
        self.assertEqual((data['regrow_seconds'],data['pickup_seconds']),(1200,600))
        cells={tuple(row['cell']):row for row in data['sectors']}
        self.assertEqual(set(cells),{(x,z) for x in range(-3,4) for z in range(-3,4)})
        self.assertEqual(len({row['number'] for row in cells.values()}),49)
        self.assertEqual(cells[0,0]['name'],'Campfire Clearing')
        self.assertEqual(cells[0,-1]['name'],'Pinehollow')
        objects={item['id']:item for item in data['objects']}
        self.assertEqual(len(objects),len(data['objects']))
        self.assertLessEqual(len(objects),192)
        self.assertEqual(objects['stockpile-01']['kind'],'crate')
        self.assertEqual(objects['hearth-01']['pos'],[0,0,0])
        for key,item in objects.items():
            self.assertRegex(key,r'^[a-z0-9_-]{1,80}$')
            x,y,z=item['pos']
            self.assertEqual(y,0)
            self.assertLessEqual(max(abs(x),abs(z)),109.5)
            self.assertIn(((x+16)//32,(z+16)//32),cells)
            self.assertGreater(item.get('scale',1),0)
        # Keep the 8-player network test lane clear of replicated solids.
        for item in objects.values():
            if item['kind'] not in ('pine','boulder'):
                continue
            x,y,z=item['pos']
            if 1.6<x<16:
                radius=(.32 if item['kind']=='pine' else .76)*item.get('scale',1)
                self.assertGreater(abs(z-1.523),radius+.4,item['id'])


class SessionTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.saved = Path(tmp.name)/"Saved"
        self.logs = self.saved/'Logs'

    def test_impaired_link(self):
        # No network traffic. Drive the scheduler with synthetic datagrams.
        link = CampLink(2)
        link.close()
        guest = ('127.0.0.1', 24567)
        for i in range(200):
            now = link.start + i * .02
            for address in (guest, link.host):
                link.schedule(now, i, address)
        self.assertEqual(link.seen, [200, 200])
        self.assertEqual(link.dropped, [4, 4])
        for queue, target in zip(link.queues, [link.host, guest]):
            delays = [due - link.start - i * .02 for due, i, _ in queue]
            self.assertGreaterEqual(min(delays), .05)
            self.assertLessEqual(max(delays), .10)
            self.assertGreater(max(delays)-min(delays), .03)
            self.assertTrue(all(peer == target for _, _, peer in queue))
            self.assertEqual(list(queue), sorted(queue))
        link.schedule(link.start + 5, 200, ('127.0.0.1', 34567))
        self.assertEqual(link.seen, [200, 200])

    def test_impaired_requires_test_world(self):
        with self.assertRaises(ValueError):
            play.run(4, None, impaired=True)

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
