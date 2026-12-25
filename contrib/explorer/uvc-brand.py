#!/usr/bin/env python3
"""Rebrand btc-rpc-explorer 3.4.0 for UniVersalCoin.

Usage: uvc-brand.py <explorer package dir>
Every replacement must match; anything missing stops the script, so a
different explorer version is refused instead of half-patched.
"""
import pathlib
import shutil
import sys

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
# Upstream site's link-preview tags (canonical URL, preview image, Twitter domain).
meta_tags = [
    ('\t\tlink(id="canonical" rel="canonical" href="https://bitcoinexplorer.org")\n', ""),
    ('\t\tmeta(property="og:image" content="https://bitcoinexplorer.org/img/preview.png")\n', ""),
    ('\t\tmeta(property="twitter:image:src" content=(metaImgUrl != undefined ? metaImgUrl : "https://bitcoinexplorer.org/img/preview.png"))\n', ""),
    ('\t\tmeta(property="twitter:domain" content="bitcoinexplorer.org")\n', ""),
]
common = common + meta_tags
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
    '\t\t\tspan.fw-light UVC is a merged-mined fork of Bitcoin Core: 2-minute blocks, ASERT difficulty, 15.1 million coin cap (100,000 UVC founder premine, locked until Dec 2027). \n'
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

# ASERT retargets every block (difficultyAdjustmentBlockCount = 1), so the
# "current difficulty epoch" is a single block and its time-per-block is 0/0.
# Without this guard the next-halving date comes out as "Invalid date".
edit("app/utils.js", [(
    "\tlet currDifficultyEraTimeDifferential = (coinConfig.targetBlockTimeSeconds - difficultyAdjustmentData.timePerBlock) * difficultyAdjustmentData.blocksLeft;\n",
    "\tlet currDifficultyEraTimeDifferential = (coinConfig.targetBlockTimeSeconds - difficultyAdjustmentData.timePerBlock) * difficultyAdjustmentData.blocksLeft;\n"
    "\tif (!Number.isFinite(currDifficultyEraTimeDifferential)) currDifficultyEraTimeDifferential = 0;\n")])

# Hide the homepage "Difficulty Δ" box: it forecasts Bitcoin's 2016-block
# retarget, and with ASERT there is no epoch to forecast (it showed only an hourglass).
edit("views/includes/index-network-summary.pug", [
    ("+ (difficultyAdjustmentData ? 1 : 0))", "+ 0)"),
    ("\t\tif (difficultyAdjustmentData)\n\t\t\t- let progressPercent", "\t\tif (false)\n\t\t\t- let progressPercent"),
])

# Upstream bug: with an empty mempool no fee bucket is found (topIndex stays -1),
# the summary throws and the request never answers (nginx: "Bad Gateway").
edit("app/api/coreApi.js", [(
    "\t\t\tsummary.satoshiPerByteBucketLabels = summary.satoshiPerByteBucketLabels.slice(0, topIndex);\n",
    "\t\t\tif (topIndex < 0) topIndex = satoshiPerByteBuckets.length;\n"
    "\t\t\tsummary.satoshiPerByteBucketLabels = summary.satoshiPerByteBucketLabels.slice(0, topIndex);\n")])

# Node reports /UniVersalCoin:x.y.z/ instead of /Satoshi:x.y.z/.
edit("app.js", [(
    "var bitcoinCoreVersionRegex = /^.*\\/Satoshi\\:(.*)\\/.*$/;",
    "var bitcoinCoreVersionRegex = /^.*\\/(?:Satoshi|UniVersalCoin)\\:(.*)\\/.*$/;")])

# Bitcoin Core 28+ returns "warnings" as a list; 3.4.0 expects a string.
edit("views/node-details.pug", [(
    "getblockchaininfo.warnings.trim().length > 0",
    "[].concat(getblockchaininfo.warnings).join(' ').trim().length > 0")])

# Drop the Bitcoin-only "Fun" tools (quotes, holidays, whitepaper, Bitcoin trivia).
edit("app/config.js", [
    # tools.pug expects five sections, so the slot is kept with a chain-neutral tool.
    ('{name: "Fun", items: [8, 17, 19, 13]},', '{name: "More", items: [14]},'),
    # RPC Browser/Terminal stay locked (no BTCEXP_BASIC_AUTH_PASSWORD), so don't list them.
    ('{name: "Technical", items: [15, 6, 7, 1]},', '{name: "Technical", items: [15, 1]},'),
    ("prioritizedToolIdsList: [0, 10, 11, 9, 3, 4, 16, 12, 2, 5, 15, 1, 6, 7, 13, 8],",
     "prioritizedToolIdsList: [0, 10, 11, 9, 3, 4, 16, 12, 2, 5, 15, 1],"),
])

# UVC logo and icons in place of the Bitcoin ones.
img = pathlib.Path(__file__).resolve().parent / "img"
for net, src in (("mainnet", "mainnet"), ("testnet", "testnet"), ("signet", "testnet"), ("regtest", "testnet")):
    d = root / "public/img" / f"network-{net}"
    if not d.is_dir():
        continue
    for name in ("logo.svg", "coin-icon.svg", "icon.svg"):
        shutil.copyfile(img / f"uvc-{src}.svg", d / name)
    for name, size in (("favicon-16x16.png", 16), ("favicon-32x32.png", 32), ("apple-touch-icon.png", 180),
                       ("android-chrome-192x192.png", 192), ("android-chrome-512x512.png", 512)):
        shutil.copyfile(img / f"uvc-{src}-{size}.png", d / name)
    shutil.copyfile(img / f"uvc-{src}.ico", d / "favicon.ico")

# Empty mining-pool list for the UVC ticker (none known yet).
(root / "public/txt/mining-pools-configs/UVC").mkdir(parents=True, exist_ok=True)
print("uvc-brand: explorer rebranded for UniVersalCoin")
