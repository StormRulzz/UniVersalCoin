#!/usr/bin/env python3
"""Rebrand the Bitcoin Core wallet app (src/qt) for UniVersalCoin.

Only user-visible text, units, the payment URI scheme and the app's identity
(settings name, IPC server name, autostart entries, Windows file info) change.
Code identifiers (BitcoinGUI, BitcoinUnits, ...) and the PSBT format name stay.
Each replacement must match at least once, so a missed edit fails loudly.
"""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
qt = root / "src/qt"

def edit(rel, pairs, count_check=True):
    p = root / rel
    s = p.read_text(encoding="utf-8")
    for a, b in pairs:
        n = s.count(a)
        if count_check and n == 0:
            sys.exit(f"{rel}: not found: {a!r}")
        s = s.replace(a, b)
    p.write_text(s, encoding="utf-8")

# Generic phrases used across many files (tr() strings and .ui text).
PHRASES = [
    ("Bitcoin addresses", "UniVersalCoin addresses"),
    ("Bitcoin address", "UniVersalCoin address"),
    ("Bitcoin network", "UniVersalCoin network"),
    ("Bitcoin node", "UniVersalCoin node"),
    ("Bitcoin client port", "UniVersalCoin client port"),
    ("Bitcoin block chain", "UniVersalCoin block chain"),
    ("possible Bitcoin command-line options", "possible command-line options"),
    ("bitcoin: URIs", "universalcoin: URIs"),
    ("bitcoin: URI", "universalcoin: URI"),
    ("bitcoin: click-to-pay", "universalcoin: click-to-pay"),
]
files = [p for p in list(qt.glob("*.cpp")) + list(qt.glob("*.h")) + list(qt.glob("forms/*.ui"))]
hits = {a: 0 for a, _ in PHRASES}
for p in files:
    s = p.read_text(encoding="utf-8")
    t = s
    for a, b in PHRASES:
        hits[a] += t.count(a)
        t = t.replace(a, b)
    if t != s:
        p.write_text(t, encoding="utf-8")
for a, n in hits.items():
    if n == 0:
        sys.exit(f"phrase not found anywhere: {a!r}")

# Units
edit("src/qt/bitcoinunits.cpp", [
    ('case Unit::BTC: return QString("BTC");', 'case Unit::BTC: return QString("UVC");'),
    ('case Unit::mBTC: return QString("mBTC");', 'case Unit::mBTC: return QString("mUVC");'),
    ('QString::fromUtf8("µBTC (bits)")', 'QString::fromUtf8("µUVC")'),
    ('case Unit::uBTC: return QString("bits");', 'case Unit::uBTC: return QString::fromUtf8("µUVC");'),
    ('return QString("Bitcoins");', 'return QString("UniVersalCoins");'),
    ('"Milli-Bitcoins (1 / 1"', '"Milli-UniVersalCoins (1 / 1"'),
    ('"Micro-Bitcoins (bits) (1 / 1"', '"Micro-UniVersalCoins (1 / 1"'),
])

# Payment URIs: universalcoin:<address>?amount=...
edit("src/qt/guiutil.cpp", [
    ('uri.scheme() != QString("bitcoin")', 'uri.scheme() != QString("universalcoin")'),
    ('QString("bitcoin:%1")', 'QString("universalcoin:%1")'),
    # Start-on-login shortcuts and autostart entries
    ('/ "Bitcoin.lnk"', '/ "UniVersalCoin.lnk"'),
    ('/ "Bitcoin (testnet).lnk"', '/ "UniVersalCoin (testnet).lnk"'),
    ('strprintf("Bitcoin (%s).lnk"', 'strprintf("UniVersalCoin (%s).lnk"'),
    ('/ "bitcoin.desktop"', '/ "universalcoin.desktop"'),
    ('strprintf("bitcoin-%s.desktop"', 'strprintf("universalcoin-%s.desktop"'),
    ('optionFile << "Name=Bitcoin\\n";', 'optionFile << "Name=UniVersalCoin\\n";'),
    ('strprintf("Name=Bitcoin (%s)\\n"', 'strprintf("Name=UniVersalCoin (%s)\\n"'),
])
edit("src/qt/paymentserver.cpp", [
    ('BITCOIN_IPC_PREFIX("bitcoin:")', 'BITCOIN_IPC_PREFIX("universalcoin:")'),
    ('QString name("BitcoinQt");', 'QString name("UniVersalCoinQt");'),
    ('s.startsWith("bitcoin://"', 's.startsWith("universalcoin://"'),
    ("tr(\"'bitcoin://' is not a valid URI. Use 'bitcoin:' instead.\")",
     "tr(\"'universalcoin://' is not a valid URI. Use 'universalcoin:' instead.\")"),
    ("invalid Bitcoin address", "invalid UniVersalCoin address"),
], count_check=False)

# App identity: settings, window class and per-network app names.
edit("src/qt/guiconstants.h", [
    ('#define QAPP_ORG_NAME "Bitcoin"', '#define QAPP_ORG_NAME "UniVersalCoin"'),
    ('#define QAPP_ORG_DOMAIN "bitcoin.org"', '#define QAPP_ORG_DOMAIN "universalcoin.local"'),
    ('"Bitcoin-Qt"', '"UniVersalCoin-Qt"'),
    ('"Bitcoin-Qt-testnet"', '"UniVersalCoin-Qt-testnet"'),
    ('"Bitcoin-Qt-testnet4"', '"UniVersalCoin-Qt-testnet4"'),
    ('"Bitcoin-Qt-signet"', '"UniVersalCoin-Qt-signet"'),
    ('"Bitcoin-Qt-regtest"', '"UniVersalCoin-Qt-regtest"'),
])
edit("src/qt/intro.cpp", [('.arg(tr("Bitcoin"))', '.arg(tr("UniVersalCoin"))')])

# Placeholder amounts in forms (shown before real values load).
for ui in qt.glob("forms/*.ui"):
    s = ui.read_text(encoding="utf-8")
    t = re.sub(r'(<string notr="true">[^<]*?)\bBTC\b', r"\1UVC", s)
    t = t.replace("21 000 000.00000000 UVC", "15 100 000.00000000 UVC")
    t = t.replace('<string notr="true">bitcoin:BC1…</string>', '<string notr="true">universalcoin:UVC1…</string>')
    t = t.replace('<string notr="true">bitcoin:</string>', '<string notr="true">universalcoin:</string>')
    if t != s:
        ui.write_text(t, encoding="utf-8")

# Windows file details (Properties > Details) for each program.
for rc, old, new in [
    ("src/qt/res/bitcoin-qt-res.rc", '" (GUI node for Bitcoin)"', '" (GUI node and wallet for UniVersalCoin)"'),
    ("src/bitcoind-res.rc", '"bitcoind (Bitcoin node with a JSON-RPC server)"', '"universalcoind (UniVersalCoin node with a JSON-RPC server)"'),
    ("src/bitcoin-tx-res.rc", '"bitcoin-tx (CLI Bitcoin transaction editor utility)"', '"universalcoin-tx (CLI UniVersalCoin transaction editor utility)"'),
    ("src/bitcoin-util-res.rc", '"bitcoin-util (CLI Bitcoin utility)"', '"universalcoin-util (CLI UniVersalCoin utility)"'),
    ("src/bitcoin-res.rc", '"bitcoin (Bitcoin wrapper executable that can call other executables)"', '"universalcoin (UniVersalCoin wrapper executable that can call other executables)"'),
]:
    edit(rc, [(old, new)])

print("wallet app rebranded")

# Second pass: remaining lowercase wording.
edit("src/qt/forms/signverifymessagedialog.ui", [("prove you can receive bitcoins sent to them", "prove you can receive UVC sent to them")])
edit("src/qt/forms/modaloverlay.ui", [("Attempting to spend bitcoins that are", "Attempting to spend UVC that are")])
edit("src/qt/forms/sendcoinsentry.ui", [("will receive less bitcoins than you enter", "will receive less UVC than you enter")])
edit("src/qt/forms/openuridialog.ui", [("<string>Open bitcoin URI</string>", "<string>Open universalcoin URI</string>")])
edit("src/qt/askpassphrasedialog.cpp", [("your bitcoins from being stolen", "your coins from being stolen")])
edit("src/qt/bitcoin.cpp", [
    ('static const char* qt_argv = "bitcoin-qt";', 'static const char* qt_argv = "universalcoin-qt";'),
    ("see bitcoin-qt -h for a list of options", "see universalcoin-qt -h for a list of options"),
])
print("second pass done")

# Third pass: lowercase phrases found on screen.
edit("src/qt/forms/modaloverlay.ui", [("synchronizing with the bitcoin network", "synchronizing with the UniVersalCoin network")])
edit("src/qt/forms/sendcoinsdialog.ui", [("more demand for bitcoin transactions", "more demand for UniVersalCoin transactions")])
print("third pass done")

# Fourth pass: example addresses shown in empty address fields. Like
# Bitcoin's, they have a deliberately broken checksum so they can't be paid to.
edit("src/qt/guiutil.cpp", [
    ('''    case ChainType::MAIN:
        addr = "bc1p35yvjel7srp783ztf8v6jdra7dhfzk5jaun8xz2qp6ws7z80n4tq2jku9f";
        break;
    case ChainType::SIGNET:
    case ChainType::TESTNET:
    case ChainType::TESTNET4:''', '''    case ChainType::MAIN:
        addr = "uvc1p35yvjel7srp783ztf8v6jdra7dhfzk5jaun8xz2qp6ws7z80n4tq25rvsa";
        break;
    case ChainType::TESTNET:
        addr = "tuvc1p35yvjel7srp783ztf8v6jdra7dhfzk5jaun8xz2qp6ws7z80n4tqpm8j02";
        break;
    case ChainType::SIGNET:
    case ChainType::TESTNET4:'''),
])
print("fourth pass done")
