"""Run from repo root in a disposable CI checkout. Instrument only the runner copy."""
from collections import Counter
from pathlib import Path
import os
import re
import subprocess

def insert(path, anchor, line):
    file = Path("game") / path
    src = file.read_text()
    assert src.count(anchor) == 1, anchor
    indent = anchor[:len(anchor) - len(anchor.lstrip())]
    file.write_text(src.replace(anchor, indent + line + "\n" + anchor))

wire = "tests/network/loopback_steam.gd"
insert(wire, "\treturn {\"result\": 1 if _wire.put_packet",
       'if bytes.size() >= 3 and bytes.decode_u16(1) == 1: print("NET2 tx ", socket, " ", bytes.slice(3).hex_encode().sha256_text(), " ", Time.get_ticks_msec(), " ", _wire.get_unique_id(), " ", int(_wire.get_peer(socket).get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)))')
insert(wire, "\t\t_sequence += 1",
       'if data.size() >= 3 and data.decode_u16(1) == 1: print("NET2 rx ", socket, " ", data.slice(3).hex_encode().sha256_text(), " ", Time.get_ticks_msec(), " ", _wire.get_unique_id())')
insert(wire, "\t_wire.set_target_peer(socket)",
       'if bytes.size() > 1200: print("NET2 large ", socket, " ", bytes.size(), " ", Time.get_ticks_msec())')
insert("network/internet_shim.gd", "\t\t\t\tcontinue\n\t\t\t# A lost reliable",
       'if channel == 1: print("NET2 drop ", id, " ", data.hex_encode().sha256_text(), " ", now)')
insert("network/net_transport.gd", "\t\tvar received_at := Time.get_ticks_msec()",
       'print("NET2 loading ", _local_peer, " ", Time.get_ticks_msec())')
insert("network/net_transport.gd", "\t\t_client_joined_at = Time.get_ticks_msec()",
       'print("NET2 ready ", _local_peer, " ", Time.get_ticks_msec())')
insert("network/link_stats.gd", "\tmissing += gap",
       'if gap > 0: print("NET2 gap ", multiplayer_id(), " ", _last_sequence, "->", data[0], " send_ms=", data[1]-_remote_stamp, " receive_ms=", now-_arrived)'.replace("multiplayer_id()", 'OS.get_process_id()'))

def run(label):
    path = Path("proof", label).resolve()
    path.mkdir()
    env = dict(os.environ, HV_TEST_PLAYERS="4", HV_TEST_STEAM_WIRE="1", HV_TEST_OUTPUT=str(path))
    log = path / "console.txt"
    with log.open("w") as stream:
        result = subprocess.run(["godot", "--headless", "--path", "game", "--script",
                                 "res://tests/network/run_session.gd", "--", "--internet-shim=150"],
                                env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=260)
    first, rest = [0, 0], [0, 0]
    for file in sorted(path.glob("*/instance-*.log")):
        seen = set()
        for peer, got, lost in re.findall(r"Network peer=(\d+) .*?received=(\d+) missing=(\d+)",
                                           file.read_text().split("Probe converged")[0]):
            bucket = rest if peer in seen else first
            bucket[0] += int(lost)
            bucket[1] += int(got) + int(lost)
            seen.add(peer)
        print(file.name, *[l for l in file.read_text().split("Probe converged")[0].splitlines()
                           if "Network peer=" in l], sep="\n")
    data = log.read_text()
    for line in data.splitlines():
        if line.startswith(("NET2 loading", "NET2 ready", "Four-player shim", "NET2 large", "SCRIPT ERROR", "ERROR")) or (
                line.startswith("NET2 gap") and "->" in line and
                (lambda x: int(x[1])-int(x[0]) > 2)(line.split()[3].split("->"))):
            print(line)
    packets = re.findall(r"NET2 (tx|rx|drop) (\d+) (\w+) (\d+)", data)
    for kind in ("tx", "rx", "drop"):
        print(kind, Counter(s for k,s,_,_ in packets if k == kind))
    # Direct the hashes by source and target. Limit the diagnostic to the
    # first 200 sends each way on the original three links so deliberate
    # disconnects cannot be mistaken for loss. The gate still uses all
    # measured intervals in verify_internet_logs().
    incoming = Counter((s,d,h) for s,h,d in re.findall(r"NET2 rx (\d+) (\w+) \d+ (\d+)",data))
    counts, missing, throttled = Counter(), Counter(), Counter()
    for d,h,t,s,level in re.findall(r"NET2 tx (\d+) (\w+) (\d+) (\d+) (\d+)",data):
        key = (s,d)
        if counts[key] >= 200:
            continue
        counts[key] += 1
        if int(level)<32:
            throttled[key] += 1
        if incoming[s,d,h]:
            incoming[s,d,h] -= 1
        else:
            missing[key] += 1
    for key,n in counts.items():
        if n == 200:
            print("NET2 WIRE", label, *key, "count",n,"reduced",throttled[key],"missing",missing[key])
    if result.returncode == 0:
        assert sum(n==200 for n in counts.values())==6
    def rate(pair):
        return f"{pair[0]}/{pair[1]} ({100*pair[0]/pair[1]:.2f}%)" if pair[1] else "n/a"
    print("NET2 RESULT",label, rate(first), rate(rest), rate([sum(p) for p in zip(first, rest)]),
          "PASS" if not result.returncode else "FAIL")
    print(data[-800:])
    return result.returncode

# One diagnostic control records the ENet statistic with default throttling.
# The original ten baseline rows are in run 49057076132.
if os.environ.get("PAIR") == "1":
    file = Path("game") / wire
    fixed = file.read_text()
    assert fixed.count("throttle_configure(5000, 2, 0)") == 1
    file.write_text(fixed.replace("throttle_configure(5000, 2, 0)", "throttle_configure(5000, 2, 2)"))
    try:
        run("control")
    finally:
        file.write_text(fixed)
raise SystemExit(run("after"))
