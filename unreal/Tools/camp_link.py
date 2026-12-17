"""Local-only impairment fixture. One independent UDP path per test guest."""
from collections import deque
import math
from random import Random
import select
import socket
from threading import Event, Thread
import time


class CampLink:
    def __init__(self, seat):
        self.host = ('127.0.0.1', 17891)
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(('127.0.0.1', 0))
        self.address = '127.0.0.1:%d' % self.sock.getsockname()[1]
        self.guest = None
        self.done = Event()
        self.start = time.monotonic()
        self.queues = [deque(), deque()]
        self.seen = [0, 0]
        self.dropped = [0, 0]
        self.random = Random(3471 + seat)
        self.drop_at = [self.random.randrange(50) for _ in range(2)]
        self.thread = Thread(target=self.pump, daemon=True)
        self.thread.start()

    def schedule(self, now, payload, address):
        direction = int(address == self.host)
        if not direction:
            if self.guest is None:
                self.guest = address
            if address != self.guest:
                return
        target = self.guest if direction else self.host
        if target is None:
            return
        index = self.seen[direction]
        self.seen[direction] += 1
        # Lose one randomly selected packet per block of 50 in each direction.
        if index == self.drop_at[direction]:
            self.dropped[direction] += 1
            self.drop_at[direction] = (index // 50 + 1) * 50 + self.random.randrange(50)
            return
        # Correlated jitter keeps one-way delay in [50,100] ms with no deliberate reordering.
        delay = .075 + .020 * math.sin((now-self.start)*3) + self.random.uniform(-.005, .005)
        queue = self.queues[direction]
        due = max(now + delay, queue[-1][0] if queue else now)
        queue.append((due, payload, target))

    def pump(self):
        while not self.done.is_set():
            now = time.monotonic()
            wait = .01
            for queue in self.queues:
                while queue and queue[0][0] <= now:
                    _, payload, target = queue.popleft()
                    try:
                        self.sock.sendto(payload, target)
                    except ConnectionResetError:
                        pass  # One endpoint has shut down.
                if queue:
                    wait = min(wait, queue[0][0] - now)
            if select.select([self.sock], [], [], wait)[0]:
                try:
                    self.schedule(time.monotonic(), *self.sock.recvfrom(65535))
                except ConnectionResetError:
                    continue

    def close(self):
        self.done.set()
        self.thread.join()
        self.sock.close()
