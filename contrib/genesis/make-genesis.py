#!/usr/bin/env python3
"""Make (or check) a UniVersalCoin genesis block.

Builds the genesis exactly as src/kernel/chainparams.cpp does
(CreateUVCGenesisBlock: Bitcoin's coinbase scriptSig with your message,
one OP_RETURN output of 7.5 UVC, version 1), then grinds a nonce with grind.c.

  Make a new one (launch day):
    make-genesis.py --msg "UniVersalCoin <date>: <headline>" --time <unix time> --bits 1d00ffff

  Check an existing one without grinding:
    make-genesis.py --msg "..." --time 1797527434 --bits 1d00ffff --nonce 828128585

Prints the values and the two chainparams.cpp lines to paste in.
"""
import argparse
import hashlib
import os
import struct
import subprocess
import sys

REWARD = 750_000_000  # 7.5 UVC in satoshi-sized units


def sha256d(b):
    return hashlib.sha256(hashlib.sha256(b).digest()).digest()


def push(b):
    if len(b) < 0x4c:
        return bytes([len(b)]) + b
    if len(b) <= 0xff:
        return b"\x4c" + bytes([len(b)]) + b
    raise ValueError("message too long")


def coinbase(msg):
    # Same scriptSig as Bitcoin's CreateGenesisBlock: 486604799 (0x1d00ffff), 4, message
    script_sig = push(bytes.fromhex("ffff001d")) + push(b"\x04") + push(msg.encode())
    out_script = b"\x6a"  # OP_RETURN: the genesis reward can never be spent
    tx = struct.pack("<i", 1) + b"\x01" + b"\0" * 32 + b"\xff\xff\xff\xff"
    tx += bytes([len(script_sig)]) + script_sig + b"\xff\xff\xff\xff"
    tx += b"\x01" + struct.pack("<q", REWARD) + bytes([len(out_script)]) + out_script
    tx += struct.pack("<I", 0)
    return tx


def target_from_bits(bits):
    exp, mant = bits >> 24, bits & 0x007fffff
    return mant << (8 * (exp - 3)) if exp > 3 else mant >> (8 * (3 - exp))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--msg", required=True)
    ap.add_argument("--time", type=int, required=True)
    ap.add_argument("--bits", required=True, help="compact target in hex, e.g. 1d00ffff")
    ap.add_argument("--nonce", type=int, help="check this nonce instead of grinding")
    a = ap.parse_args()

    bits = int(a.bits, 16)
    target = target_from_bits(bits)
    merkle = sha256d(coinbase(a.msg))
    hdr76 = struct.pack("<i", 1) + b"\0" * 32 + merkle + struct.pack("<II", a.time, bits)

    if a.nonce is not None:
        t, nonce = a.time, a.nonce
        h = sha256d(hdr76 + struct.pack("<I", nonce))[::-1].hex()
        if int(h, 16) > target:
            sys.exit(f"nonce {nonce} does not meet the target: hash {h}")
    else:
        here = os.path.dirname(os.path.abspath(__file__))
        exe = os.path.join(here, "grind")
        if not os.path.exists(exe) or os.path.getmtime(exe) < os.path.getmtime(os.path.join(here, "grind.c")):
            subprocess.run(["gcc", "-O3", "-march=native", "-Wno-deprecated-declarations", "-o", exe, os.path.join(here, "grind.c"), "-lcrypto"], check=True)
        print("Grinding (minimum mainnet difficulty takes about 4 billion hashes on average)...", file=sys.stderr)
        out = subprocess.run([exe, hdr76.hex(), f"{target:064x}"], check=True, capture_output=True, text=True).stdout
        f = dict(kv.split("=") for kv in out.split())
        t, nonce, h = int(f["time"]), int(f["nonce"]), f["hash"]
        if t != a.time:
            print(f"note: nonce space ran out, time moved to {t}", file=sys.stderr)
            hdr76 = hdr76[:68] + struct.pack("<I", t) + hdr76[72:]
        assert sha256d(hdr76 + struct.pack("<I", nonce))[::-1].hex() == h

    m = merkle[::-1].hex()
    print(f"message : {a.msg}")
    print(f"time    : {t}")
    print(f"bits    : 0x{bits:08x}")
    print(f"nonce   : {nonce}")
    print(f"hash    : {h}")
    print(f"merkle  : {m}")
    print()
    print(f'        genesis = CreateUVCGenesisBlock("{a.msg}", {t}, {nonce}, 0x{bits:08x}, 1, 750\'000\'000);')
    print(f'        assert(consensus.hashGenesisBlock == uint256{{"{h}"}});')
    print(f'        assert(genesis.hashMerkleRoot == uint256{{"{m}"}});')


if __name__ == "__main__":
    main()
