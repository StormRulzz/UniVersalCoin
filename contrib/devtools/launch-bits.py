#!/usr/bin/env python3
# Copyright (c) 2026 The UniVersalCoin developers
# Distributed under the MIT software license.
"""Compact nBits for consensus.nASERTAnchorBits from an expected launch hashrate.

    python3 contrib/devtools/launch-bits.py 50PH       # 50 PH/s
    python3 contrib/devtools/launch-bits.py 2.5E       # 2.5 EH/s

One block every 120 s at hashrate H needs a target of about 2^256 / (H * 120).
Err low: too easy costs a short, bounded catch-up; too hard slows blocks for
about 12 hours per doubling of the error.
"""
import sys

SPACING = 120
POW_LIMIT = (1 << 224) - 1  # mainnet powLimit 00000000ffff...ff
UNITS = {'': 1, 'K': 1e3, 'M': 1e6, 'G': 1e9, 'T': 1e12, 'P': 1e15, 'E': 1e18, 'Z': 1e21}


def parse(s):
    s = s.upper().rstrip('/S').rstrip('H')
    unit = s[-1] if s and s[-1] in UNITS and not s[-1].isdigit() else ''
    return float(s[:len(s) - len(unit)]) * UNITS[unit]


def compact(target):
    size = (target.bit_length() + 7) // 8
    mant = target >> (8 * (size - 3)) if size > 3 else target << (8 * (3 - size))
    if mant & 0x800000:  # keep the sign bit clear
        mant >>= 8
        size += 1
    return (size << 24) | mant


def expand(bits):
    size, mant = bits >> 24, bits & 0x7fffff
    return mant >> (8 * (3 - size)) if size <= 3 else mant << (8 * (size - 3))


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    h = parse(sys.argv[1])
    target = min((1 << 256) // int(h * SPACING), POW_LIMIT)
    bits = compact(target)
    implied = (1 << 256) / (expand(bits) + 1) / SPACING
    print(f"expected hashrate : {h:.4g} H/s")
    print(f"nASERTAnchorBits  : 0x{bits:08x}")
    print(f"difficulty        : {POW_LIMIT / expand(bits):.6g}")
    print(f"hashrate for 2 min: {implied:.4g} H/s")
