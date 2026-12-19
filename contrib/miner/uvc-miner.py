#!/usr/bin/env python3
"""UniVersalCoin CPU miner (solo, through the node's merged-mining RPCs).

Gets work with createauxblock, builds a minimal parent block that commits to
it, searches nonces on several CPU threads (auxgrind.c) and submits a found
block with submitauxblock. The node checks everything, so a bad result is
simply rejected.

  python3 contrib/miner/uvc-miner.py --address uvc1q...              (mainnet)
  python3 contrib/miner/uvc-miner.py --address tuvc1q... --testnet

Reads the node's RPC cookie from ~/.universalcoin (use --datadir to change),
so it must run as the same user as the node. Ctrl+C stops it.
"""
import argparse
import base64
import hashlib
import json
import os
import struct
import subprocess
import sys
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
GRIND = os.path.join(HERE, "auxgrind")
CHUNK = 1 << 26  # nonces per grinder call (a few seconds on a desktop CPU)


def sha256d(b):
    return hashlib.sha256(hashlib.sha256(b).digest()).digest()


class Rpc:
    def __init__(self, datadir, testnet, port):
        sub = "testnet3" if testnet else ""
        self.cookie = os.path.join(datadir, sub, ".cookie")
        self.url = f"http://127.0.0.1:{port}/"

    def __call__(self, method, *params):
        with open(self.cookie) as f:
            auth = base64.b64encode(f.read().strip().encode()).decode()
        req = urllib.request.Request(self.url, json.dumps({"jsonrpc": "1.0", "id": "m", "method": method, "params": list(params)}).encode(),
                                     {"Authorization": "Basic " + auth, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                res = json.load(r)
        except urllib.error.HTTPError as e:
            res = json.load(e)
        if res.get("error"):
            raise RuntimeError(f"{method}: {res['error'].get('message')}")
        return res["result"]


def parent_coinbase(block_hash_hex):
    """Coinbase of the parent block: merged-mining marker, the UVC block hash
    as the aux merkle root (bytes in the order createauxblock prints them),
    tree size 1, merkle nonce 0."""
    script = b"\xfa\xbe" + b"mm" + bytes.fromhex(block_hash_hex) + struct.pack("<I", 1) + struct.pack("<I", 0)
    vin = b"\x01" + b"\0" * 32 + b"\xff" * 4 + bytes([len(script)]) + script + b"\xff" * 4
    return struct.pack("<i", 1) + vin + b"\x00" + b"\0" * 4  # one input, no outputs, locktime 0


def auxpow_hex(coinbase, header80):
    parent_hash = sha256d(header80)
    out = coinbase + parent_hash          # CMerkleTx: tx + hashBlock
    out += b"\x00" + b"\0" * 4            # empty coinbase merkle branch, index 0
    out += b"\x00" + b"\0" * 4            # empty aux (chain) merkle branch, index 0
    out += header80                       # parent block header
    return out.hex()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--address", required=True, help="your UVC address for the block rewards")
    ap.add_argument("--threads", type=int, default=max(1, (os.cpu_count() or 2) - 2), help="CPU threads (default: all but 2)")
    ap.add_argument("--testnet", action="store_true")
    ap.add_argument("--datadir", default=os.path.expanduser("~/.universalcoin"))
    ap.add_argument("--rpcport", type=int)
    a = ap.parse_args()

    if not os.path.exists(GRIND) or os.path.getmtime(GRIND) < os.path.getmtime(GRIND + ".c"):
        print("Compiling auxgrind...")
        subprocess.run(["gcc", "-O3", "-march=native", "-Wno-deprecated-declarations", "-pthread",
                        "-o", GRIND, GRIND + ".c", "-lcrypto"], check=True)

    rpc = Rpc(a.datadir, a.testnet, a.rpcport or (19732 if a.testnet else 9732))
    info = rpc("getblockchaininfo")
    print(f"Mining {info['chain']} at height {info['blocks']} with {a.threads} threads -> {a.address}")
    rpc("validateaddress", a.address)["isvalid"] or sys.exit("that address is not valid for this network")

    found_blocks, hashes, t0 = 0, 0, time.time()
    extranonce = int.from_bytes(os.urandom(4), "little")
    while True:
        try:
            work = rpc("createauxblock", a.address)
        except RuntimeError as e:
            print(f"waiting: {e}")
            time.sleep(10)
            continue
        target = bytes.fromhex(work["_target"])[::-1].hex()  # _target is little-endian
        coinbase = parent_coinbase(work["hash"])
        merkle = sha256d(coinbase)
        fetched = time.time()
        solved = False
        while not solved and time.time() - fetched < 60:
            extranonce = (extranonce + 1) & 0xffffffff
            # The parent block is never published, so its prev-hash field is free:
            # it carries the extranonce, giving a fresh nonce space each round.
            prev = struct.pack("<I", extranonce) + b"\0" * 28
            base = struct.pack("<i", 1) + prev + merkle + struct.pack("<III", int(time.time()), 0, 0)
            for first in range(0, 1 << 32, CHUNK):
                out = subprocess.run([GRIND, base.hex(), target, str(a.threads), str(first), str(CHUNK)],
                                     check=True, capture_output=True, text=True).stdout.split()
                hashes += int(out[-1])
                if out[0] == "found":
                    header = base[:76] + struct.pack("<I", int(out[1]))
                    ok = rpc("submitauxblock", work["hash"], auxpow_hex(coinbase, header))
                    h = rpc("getblockcount")
                    if ok:
                        found_blocks += 1
                    print(f"{time.strftime('%H:%M:%S')}  {'BLOCK FOUND' if ok else 'rejected (stale)'}  height {h}  "
                          f"({work['coinbasevalue'] / 1e8:g} UVC)  total found: {found_blocks}", flush=True)
                    solved = True
                    break
                if rpc("getbestblockhash") != work["previousblockhash"]:
                    break  # someone else found the next block: get new work
                if time.time() - fetched >= 60:
                    break  # refresh work every minute (new transactions, time)
            else:
                continue
            break
        rate = hashes / max(1e-9, time.time() - t0)
        print(f"{time.strftime('%H:%M:%S')}  {rate / 1e6:.1f} MH/s  height {rpc('getblockcount')}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nstopped")
