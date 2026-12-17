#!/usr/bin/env python3
"""Rebrand btc-rpc-explorer 3.4.0 for UniVersalCoin.

Usage: uvc-brand.py <explorer package dir>
Every replacement must match; anything missing stops the script, so a
different explorer version is refused instead of half-patched.
"""
import pathlib, sys

root = pathlib.Path(sys.argv[1])
if '"version": "3.4.0"' not in (root / "package.json").read_text():
    sys.exit("uvc-brand: expected btc-rpc-explorer 3.4.0")

def edit(rel, pairs):
    f = root / rel
    s = f.read_text()
    for old, new in pairs:
        if old not in s:
            sys.exit(f"uvc-brand: '{old[:60]}' not found in {rel}")
        s = s.replace(old, new)
    f.write_text(s)

DESC = "Block explorer for UniVersalCoin (UVC), served from a UniVersalCoin Core node."
common = [
    ("Open-source, easy-to-use, educational Bitcoin explorer whose only dependency is your Bitcoin Core node.", DESC),
    ("BitcoinExplorer.org - Open-Source Bitcoin Explorer", "UniVersalCoin Explorer"),
    ('"BitcoinExplorer.org"', '"UniVersalCoin Explorer"'),
    ('content="@BitcoinExplorer"', 'content=""'),
    ('content="BTC Explorer"', 'content="UVC Explorer"'),
]
edit("views/layout-iframe.pug", common)
edit("views/layout.pug", common + [
    ("span.fw-light Bitcoin Explorer", "span.fw-light UniVersalCoin Explorer"),
    ('- var items = ["BTC", "sat"];', '- var items = ["UVC", "sat"];'),
    # Bitcoin quote of the day in the footer
    ('\t\t\t\t\t\tiframe(id="quoteIframe", title="A Bitcoin Quote of the Day", src="./snippet/quote/random", onload="iframeLoaded(\'quoteIframe\');", scrolling="no", height="0", style="width: 100%;")\n', ""),
    # Upstream donation / Twitter links in the footer (source link stays as credit)
    ('\t\t\t\t\t\t\t\t\ta.text-danger.mb-1.me-3(href="https://donate.bitcoinexplorer.org", target="_blank", title="Support this project with a donation", data-bs-toggle="tooltip")\n\t\t\t\t\t\t\t\t\t\ti.bi-heart-fill.text-danger\n', ""),
    ('\t\t\t\t\t\t\t\t\ta.text-white.mb-1(href="https://twitter.com/BitcoinExplorer", target="_blank", title="Follow @BitcoinExplorer on Twitter", data-bs-toggle="tooltip")\n\t\t\t\t\t\t\t\t\t\ti.bi-twitter.text-twitter\n', ""),
])

# Home page: replace the upstream welcome banner.
idx = root / "views/index.pug"
s = idx.read_text()
start = s.index('\t\t+dismissableAlert("homepageWelcomeBannerDismissed")\n')
end = s.index('\t\tif (global.activeBlockchain == "main")', start)
banner = (
    '\t\t+dismissableAlert("homepageWelcomeBannerDismissed")\n'
    '\t\t\th5 UniVersalCoin Explorer\n'
    '\t\t\tspan.fw-light UVC is a merged-mined fork of Bitcoin Core: 2-minute blocks, ASERT difficulty, 15 million coin cap, zero premine. \n'
    '\t\t\ta(href="https://github.com/StormRulzz/UniVersalCoin") Source code\n'
    '\t\t\tspan.fw-light . Explorer based on \n'
    '\t\t\ta(href="https://github.com/janoside/btc-rpc-explorer") btc-rpc-explorer\n'
    '\t\t\tspan.fw-light  (MIT).\n\n'
)
s = s[:start] + banner + s[end:]
s = s.replace("\ttitle Bitcoin Explorer\n", "\ttitle UniVersalCoin Explorer\n", 1)
idx.write_text(s)

# Display name of the native unit.
edit("app/currencies.js", [('name:"BTC",', 'name:"UVC",')])

# UVC base58 prefixes: mainnet U (P2PKH) / u (P2SH); testnet v / Q.
edit("app/utils.js", [(
    'let b58prefix = (global.activeBlockchain == "main" ? /^[13].*$/ : /^[2mn].*$/);',
    'let b58prefix = (global.activeBlockchain == "main" ? /^[Uu].*$/ : /^[vQ].*$/);')])

# Node reports /UniVersalCoin:x.y.z/ instead of /Satoshi:x.y.z/.
edit("app.js", [(
    "var bitcoinCoreVersionRegex = /^.*\\/Satoshi\\:(.*)\\/.*$/;",
    "var bitcoinCoreVersionRegex = /^.*\\/(?:Satoshi|UniVersalCoin)\\:(.*)\\/.*$/;")])

# Empty mining-pool list for the UVC ticker (none known yet).
(root / "public/txt/mining-pools-configs/UVC").mkdir(parents=True, exist_ok=True)
print("uvc-brand: explorer rebranded for UniVersalCoin")
