UniVersalCoin (UVC)
===================

UniVersalCoin is a proof-of-work coin built on Bitcoin Core 32.1. It is
merged-mined with Bitcoin, so Bitcoin miners can secure it at no extra cost.
There is no coin sale. The founder holds a 100,000 UVC premine (0.66% of
the total), paid in block 1 to a script that cannot be spent before
18 December 2027.

**Status:** mainnet has been live since 17 December 2026.

UniVersalCoin is experimental open-source software. UVC has no promised value,
is not an investment and is not offered for sale. Use it at your own risk.

| | |
| --- | --- |
| Base | Bitcoin Core v32.1 + merged mining (AuxPoW, from Namecoin) |
| Block time | 2 minutes |
| Difficulty | ASERT, adjusts every block (12-hour half-life) |
| Block reward | 7.5 UVC, halving every 1,000,000 blocks (about 3.8 years) |
| Maximum supply | 15,099,999.88 UVC: 14,999,999.88 mined + 100,000 premine; no tail emission |
| Premine | 100,000 UVC in block 1 to a time-locked script (unspendable before 2027-12-18 00:00 UTC); the genesis output is unspendable |
| Merged-mining chain ID | `0x5556` |
| Addresses | `uvc1…` (mainnet), `tuvc1…` (testnet) |
| Ports | P2P 9733 / RPC 9732 (testnet 19733 / 19732) |

Links
-----

- **Download the wallet app (Windows installer, Linux) and source, signed:**
  https://universalcoin.org.uk/downloads/v1.3.1/
- X: [@UniVersalCoinHQ](https://x.com/UniVersalCoinHQ)  ·  BitcoinTalk: [announcement thread](https://bitcointalk.org/index.php?topic=5604863.0)  ·  Telegram: [t.me/UniVersalCoinUVC](https://t.me/UniVersalCoinUVC)
- Website: https://universalcoin.org.uk/  ·  Explorer: https://universalcoin.org.uk/explorer/
- For exchanges and listing sites: [doc/uvc-exchange-integration.md](doc/uvc-exchange-integration.md), [doc/uvc-listing-info.md](doc/uvc-listing-info.md)
- Mining pools: [doc/uvc-mining-pools.md](doc/uvc-mining-pools.md)
- Checking a release's signature: [contrib/release/README.md](contrib/release/README.md)
  (key fingerprint `B55A 030A 094B 24EB 1F4B  FC21 F06E B7E6 9253 6FF7`)
- What UVC changes compared with Bitcoin Core: [doc/uvc-review.md](doc/uvc-review.md)

Run a node
----------

On Ubuntu or WSL:

```
git clone https://github.com/StormRulzz/UniVersalCoin.git
cd UniVersalCoin
bash contrib/desktop/build-desktop.sh
```

This builds `universalcoind` (with wallet) and `universalcoin-cli`, and sets
`~/.universalcoin/universalcoin.conf` to join mainnet through the seed node
(start with `-testnet` for the test network). A full build also
gives `universalcoin-tx`, `universalcoin-util` and `universalcoin-wallet`. For other systems, see `doc/build-*.md`; the steps are
Bitcoin Core's.

Seed-node operators: `contrib/seed/seed-setup.sh` hardens a fresh Ubuntu server
and `contrib/seed/build-node.sh` builds a wallet-free node for it.

Testing
-------

```
ctest --test-dir build
build/test/functional/test_runner.py
```

All unit tests pass. Of the 302 functional test scripts, 277 pass and 22 are
skipped because they cover features not built. The other 3 need IPv6 on the
test machine.

License
-------

MIT, as Bitcoin Core. See [COPYING](COPYING). UniVersalCoin builds on the work
of the Bitcoin Core developers, the Namecoin developers (merged mining) and the
Bitcoin Cash Node developers (ASERT).
