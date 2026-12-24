#!/usr/bin/env python3
"""Test atomic swap UVC <-> DOGE, LTC or ETH with the Komodo DeFi Framework (KDF).

The DEX listing needs one real swap. This runs two KDF wallets on this server
that only talk to each other on a private network (netid 9733, local only),
so nobody else can see or take the order:

  maker  holds UVC, offers it for the other coin (DOGE, LTC or ETH;
         with ETH the maker also needs a little ETH for gas)
  taker  holds the other coin, takes the offer

Both wallets belong to you. Their passphrases are created here and kept in
~/uvc-swap/<side>/passphrase (readable only by you); they are never printed.

  python3 contrib/komodo/uvc-swap.py start ETH     # start both (DOGE, LTC or ETH), show deposit addresses
  python3 contrib/komodo/uvc-swap.py status        # balances and swap progress
  python3 contrib/komodo/uvc-swap.py swap 5 0.02   # maker gives 5 UVC, taker gives 0.02 LTC
  python3 contrib/komodo/uvc-swap.py withdraw <your uvc1... address> <your LTC/DOGE address>
  python3 contrib/komodo/uvc-swap.py stop

Uses ~/kdf-check/kdf from kdf-check.sh. The five transaction links of a
finished swap are written to ~/uvc-swap/UVC-<coin>.md for the listing PR.
"""
import json
import os
import secrets
import signal
import subprocess
import sys
import time
import urllib.request

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "uvc-swap")
KDF = os.path.join(HOME, "kdf-check", "kdf")
HERE = os.path.dirname(os.path.abspath(__file__))
NETID = 9733
SIDES = {"maker": 7790, "taker": 7791}
UVC_SERVERS = [{"url": "electrum1.universalcoin.org.uk:50002", "protocol": "SSL"},
               {"url": "electrum2.universalcoin.org.uk:50012", "protocol": "SSL"}]
RAW = "https://raw.githubusercontent.com/GLEECBTC/coins/master/"
UVC_TX = "https://universalcoin.org.uk/explorer/tx/"
OTHER = {"DOGE": {"tx": "https://blockchair.com/dogecoin/transaction/", "reserve": 3.0},
         "LTC": {"tx": "https://blockchair.com/litecoin/transaction/", "reserve": 0.002},
         # ETH: the taker pays the DEX fee + gas; the maker needs gas to claim (maker_gas).
         "ETH": {"tx": "https://etherscan.io/tx/", "reserve": 0.001, "maker_gas": 0.0005}}


def die(msg):
    sys.exit("ERROR: " + msg)


def fetch(url):
    with urllib.request.urlopen(url, timeout=30) as r:
        return r.read().decode()


def sdir(side):
    return os.path.join(WORK, side)


def rpcpass(side):
    with open(os.path.join(sdir(side), "rpcpass")) as f:
        return f.read().strip()


def rpc(side, payload, timeout=60):
    payload = dict(payload, userpass=rpcpass(side))
    req = urllib.request.Request("http://127.0.0.1:%d" % SIDES[side],
                                 data=json.dumps(payload).encode())
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        body = e.read().decode()
        try:
            return json.loads(body)
        except ValueError:
            return {"error": body}
    except OSError as e:
        return {"error": "no answer from %s KDF (%s) - is it running? see %s/kdf.log"
                         % (side, e, sdir(side))}


def running(side):
    try:
        with open(os.path.join(sdir(side), "pid")) as f:
            os.kill(int(f.read()), 0)
        return True
    except (OSError, ValueError):
        return False


def rel():
    try:
        with open(os.path.join(WORK, "other-coin")) as f:
            c = f.read().strip()
    except OSError:
        c = "DOGE"
    return c if c in OTHER else "DOGE"


def coins_file(coin):
    coins = [c for c in json.loads(fetch(RAW + "coins")) if c.get("coin") != "UVC"]
    with open(os.path.join(HERE, "coins-entry.json")) as f:
        coins.append(json.load(f))
    if coin == "ETH":
        e = json.loads(fetch(RAW + "ethereum/ETH"))
        srv = {"urls": [n["url"] for n in e["rpc_nodes"]] or die("no ETH nodes found"),
               "swap_contract_address": e["swap_contract_address"],
               "fallback_swap_contract": e.get("fallback_swap_contract")}
        return coins, srv
    srv = [s for s in json.loads(fetch(RAW + "electrums/" + coin)) if s.get("protocol") == "SSL"]
    srv = [{"url": s["url"], "protocol": "SSL"} for s in srv] or die("no %s SSL servers found" % coin)
    return coins, srv


def start(coin=None):
    if not os.access(KDF, os.X_OK):
        die("%s missing - run: bash contrib/komodo/kdf-check.sh" % KDF)
    os.makedirs(WORK, mode=0o700, exist_ok=True)
    coin = (coin or rel()).upper()
    if coin not in OTHER:
        die("other coin must be one of: " + ", ".join(OTHER))
    with open(os.path.join(WORK, "other-coin"), "w") as f:
        f.write(coin)
    coins, srv = coins_file(coin)
    with open(os.path.join(WORK, "%s-servers.json" % coin.lower()), "w") as f:
        json.dump(srv, f)
    for side, port in SIDES.items():
        d = sdir(side)
        os.makedirs(os.path.join(d, "db"), mode=0o700, exist_ok=True)
        os.chmod(d, 0o700)
        for name, maker in (("passphrase", lambda: secrets.token_hex(32)),
                            ("rpcpass", lambda: secrets.token_hex(16) + "Aa1!")):
            p = os.path.join(d, name)
            if not os.path.exists(p):
                fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                os.write(fd, maker().encode())
                os.close(fd)
        with open(os.path.join(d, "coins"), "w") as f:
            json.dump(coins, f)
        with open(os.path.join(d, "passphrase")) as f:
            seed = f.read().strip()
        conf = {"gui": "uvc-swap-" + side, "netid": NETID, "rpcport": port,
                "rpc_password": rpcpass(side), "passphrase": seed,
                "dbdir": os.path.join(d, "db"), "myipaddr": "127.0.0.1"}
        if side == "maker":
            conf.update(i_am_seed=True, is_bootstrap_node=True)
        else:
            conf.update(seednodes=["127.0.0.1"])
        cpath = os.path.join(d, "MM2.json")
        fd = os.open(cpath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        os.write(fd, json.dumps(conf).encode())
        os.close(fd)
        if running(side):
            print("%s already running" % side)
        else:
            log = open(os.path.join(d, "kdf.log"), "ab")
            p = subprocess.Popen([KDF], cwd=d, stdout=log, stderr=log,
                                 env=dict(os.environ, MM_CONF_PATH=cpath, MM_COINS_PATH=os.path.join(d, "coins")),
                                 start_new_session=True)
            with open(os.path.join(d, "pid"), "w") as f:
                f.write(str(p.pid))
            print("started %s KDF (pid %d)" % (side, p.pid))
        for _ in range(40):
            if "result" in rpc(side, {"method": "version"}):
                break
            if not running(side):
                die("%s KDF stopped - last log lines:\n%s" % (side, tail(side)))
            time.sleep(1)
        else:
            die("%s KDF not answering - see %s/kdf.log" % (side, d))
        if side == "taker":
            time.sleep(5)  # let the taker connect to the maker's local relay
    enable_all()
    status()


def tail(side, n=20):
    try:
        with open(os.path.join(sdir(side), "kdf.log"), errors="replace") as f:
            return "".join(f.readlines()[-n:])
    except OSError:
        return "(no log)"


def enable_all():
    with open(os.path.join(WORK, "%s-servers.json" % rel().lower())) as f:
        other = json.load(f)
    for side in SIDES:
        for coin, servers in (("UVC", UVC_SERVERS), (rel(), other)):
            if coin == "ETH":
                req = dict(servers, method="enable", coin="ETH")
                req = {k: v for k, v in req.items() if v is not None}
                r = rpc(side, req)
            else:
                r = rpc(side, {"method": "electrum", "coin": coin, "servers": servers})
            if r.get("result") != "success" and "already" not in json.dumps(r).lower():
                die("enable %s on %s failed: %s" % (coin, side, r))


def balances():
    out = {}
    for side in SIDES:
        for coin in ("UVC", rel()):
            r = rpc(side, {"method": "my_balance", "coin": coin})
            out[(side, coin)] = r
    return out


def status():
    print("\nWallets (deposit addresses and balances):")
    for (side, coin), r in balances().items():
        if "address" in r:
            print("  %-5s %-4s %-64s balance %s (unconfirmed/immature %s)"
                  % (side, coin, r["address"], r["balance"], r.get("unspendable_balance", "0")))
        else:
            print("  %-5s %-4s %s" % (side, coin, r))
    print("\nFund before swapping:  maker UVC address with UVC,  taker %s address with %s." % (rel(), rel()))
    if "maker_gas" in OTHER[rel()]:
        print("Also send the maker %s address about %s %s for gas." % (rel(), OTHER[rel()]["maker_gas"], rel()))
    r = rpc("taker", {"method": "my_recent_swaps", "limit": 3})
    swaps = r.get("result", {}).get("swaps", [])
    for s in swaps:
        print("\nSwap %s" % s.get("uuid"))
        for e in s.get("events", []):
            print("  %s" % e["event"]["type"])
    if swaps:
        write_links(swaps[0])


def tx_of(ev):
    d = ev["event"].get("data") or {}
    if "tx_hash" in d:
        return d["tx_hash"]
    if isinstance(d.get("transaction"), dict):
        return d["transaction"].get("tx_hash")
    return None


def write_links(swap):
    ev = {e["event"]["type"]: e for e in swap.get("events", [])}
    o = rel()
    names = [("TakerFeeSent", "taker fee", o),
             ("MakerPaymentReceived", "maker payment", "UVC"),
             ("TakerPaymentSent", "taker payment", o),
             ("TakerPaymentSpent", "taker payment spent", o),
             ("MakerPaymentSpent", "maker payment spent", "UVC")]
    lines = []
    for key, label, coin in names:
        if key not in ev or not tx_of(ev[key]):
            return
        base = UVC_TX if coin == "UVC" else OTHER[coin]["tx"]
        txid = tx_of(ev[key])
        if coin == "ETH" and not txid.startswith("0x"):
            txid = "0x" + txid
        lines.append("- [%s (%s)](%s%s)" % (label, coin, base, txid))
    path = os.path.join(WORK, "UVC-%s.md" % o)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\nAll five swap transactions found - written to %s:\n%s" % (path, "\n".join(lines)))


def swap(uvc_amount, other_amount):
    o = rel()
    uvc_amount, other_amount = float(uvc_amount), float(other_amount)
    price = "%.8f" % (other_amount / uvc_amount)
    vol = "%.8f" % uvc_amount
    bal = balances()
    if float(bal[("maker", "UVC")].get("balance", 0)) < uvc_amount + 0.01:
        die("maker needs more than %s UVC (confirmed) - fund its UVC address first" % vol)
    gas = OTHER[o].get("maker_gas")
    if gas and float(bal[("maker", o)].get("balance", 0)) < gas:
        die("maker needs about %s %s for gas to claim the payment - fund its %s address first" % (gas, o, o))
    need = other_amount + OTHER[o]["reserve"]
    if float(bal[("taker", o)].get("balance", 0)) < need:
        die("taker needs about %s %s (amount plus fees) - fund its %s address first" % (need, o, o))
    r = rpc("maker", {"method": "setprice", "base": "UVC", "rel": o,
                      "price": price, "volume": vol, "cancel_previous": True})
    print("maker order:", json.dumps(r)[:300])
    if "result" not in r:
        die("setprice failed")
    for _ in range(30):
        ob = rpc("taker", {"method": "orderbook", "base": "UVC", "rel": o})
        if ob.get("asks"):
            break
        time.sleep(2)
    else:
        die("the taker cannot see the maker's order - check both logs in %s" % WORK)
    r = rpc("taker", {"method": "buy", "base": "UVC", "rel": o,
                      "price": price, "volume": vol})
    print("taker buy:", json.dumps(r)[:300])
    if "result" not in r:
        die("buy failed")
    print("\nSwap started. It needs blocks on both chains (2 confirmations each).")
    print("Check progress with:  python3 contrib/komodo/uvc-swap.py status")


ETH_GAS_GWEI = "3"   # gas price for ETH withdrawals
ETH_GAS_LIMIT = 60000  # not 21,000: MetaMask "smart accounts" (EIP-7702) run code on receipt;
                       # only the gas actually used is charged


def withdraw(uvc_to, other_to):
    for side in SIDES:
        for coin, to in (("UVC", uvc_to), (rel(), other_to)):
            b = rpc(side, {"method": "my_balance", "coin": coin})
            if float(b.get("balance", 0)) <= 0:
                continue
            req = {"method": "withdraw", "coin": coin, "to": to, "max": True}
            if coin == "ETH":
                # A set gas limit and price, so the node does not have to estimate gas
                # for "send everything" (it refuses that).
                req["fee"] = {"type": "EthGas", "gas_price": ETH_GAS_GWEI, "gas": ETH_GAS_LIMIT}
            w = rpc(side, req)
            if "tx_hex" not in w:
                print("%s %s: could not build withdrawal: %s" % (side, coin, json.dumps(w)[:600]))
                continue
            s = rpc(side, {"method": "send_raw_transaction", "coin": coin, "tx_hex": w["tx_hex"]})
            print("%s %s: sent %s to %s - tx %s" % (side, coin, w.get("my_balance_change"), to, s.get("tx_hash", s)))


def stop():
    for side in SIDES:
        if running(side):
            rpc(side, {"method": "stop"})
            time.sleep(2)
            if running(side):
                with open(os.path.join(sdir(side), "pid")) as f:
                    os.kill(int(f.read()), signal.SIGTERM)
            print("stopped", side)


def main():
    a = sys.argv[1:]
    if a and a[0] == "start" and len(a) <= 2:
        start(a[1] if len(a) == 2 else None)
    elif a == ["status"]:
        enable_all()
        status()
    elif len(a) == 3 and a[0] == "swap":
        enable_all()
        swap(a[1], a[2])
    elif len(a) == 3 and a[0] == "withdraw":
        enable_all()
        withdraw(a[1], a[2])
    elif a == ["stop"]:
        stop()
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
