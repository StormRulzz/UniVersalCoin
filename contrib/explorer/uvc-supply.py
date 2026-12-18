#!/usr/bin/env python3
"""Write UniVersalCoin supply figures as plain files for listing sites.

Run by uvc-supply.timer every 10 minutes (see setup-supply.sh). Reads the
mainnet node and writes to OUT_DIR, served by nginx at /api/supply/:

  total        coins that exist now (sum of the UTXO set; the unspendable
               genesis output is not in it)
  circulating  total minus the 100,000 UVC premine while it is still locked
               (unspent and before 2027-12-18 00:00 UTC median time past)
  max          15099999.88000000, the most that can ever exist
  supply.json  all of the above with the block height and time

Usage: uvc-supply.py <out dir> <universalcoin-cli> [cli args...]
"""
import json
import os
import subprocess
import sys
import tempfile
from decimal import Decimal

PREMINE_SCRIPT = "002062590f93d0dd58e0d8946d362fd6d0c8de06345f4bfcc3020e49700cf575e40a"
PREMINE_UNLOCK = 1829088000  # 2027-12-18 00:00 UTC, compared with median time past
MAX_SUPPLY = Decimal("15099999.88")
COIN = Decimal("0.00000001")


def cli(*args):
    out = subprocess.run(CLI + list(args), check=True, capture_output=True, text=True).stdout
    return json.loads(out, parse_float=Decimal) if out.strip()[:1] in "{[" else out.strip()


def locked_premine(mtp):
    """Amount of the premine that is still locked (0 once spent or unlocked)."""
    if mtp >= PREMINE_UNLOCK:
        return Decimal(0)
    block1 = cli("getblock", cli("getblockhash", "1"), "2")
    coinbase = block1["tx"][0]
    for vout in coinbase["vout"]:
        if vout["scriptPubKey"]["hex"] == PREMINE_SCRIPT:
            utxo = cli("gettxout", coinbase["txid"], str(vout["n"]), "false")
            return Decimal(vout["value"]) if utxo else Decimal(0)
    raise SystemExit("premine output not found in block 1")


def write(path, text):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def main():
    out_dir = sys.argv[1]
    info = cli("getblockchaininfo")
    if info["chain"] != "main" and not os.environ.get("UVC_SUPPLY_ANY_CHAIN"):
        raise SystemExit("not a mainnet node")
    utxo = cli("gettxoutsetinfo", "none")
    total = Decimal(utxo["total_amount"]).quantize(COIN)
    circulating = (total - locked_premine(info["mediantime"])).quantize(COIN)
    figures = {"total": total, "circulating": circulating, "max": MAX_SUPPLY.quantize(COIN)}
    for name, value in figures.items():
        write(os.path.join(out_dir, name), f"{value}\n")
    write(os.path.join(out_dir, "supply.json"), json.dumps({
        "ticker": "UVC",
        "height": utxo["height"],
        "block_time": info["time"],
        "total": str(total),
        "circulating": str(circulating),
        "max": str(figures["max"]),
        "premine_locked_until": "2027-12-18T00:00:00Z",
    }, indent=2) + "\n")
    print(f"height {utxo['height']}: total {total}, circulating {circulating}")


if __name__ == "__main__":
    CLI = sys.argv[2:]
    main()
