# UniVersalCoin: integration guide for exchanges and services

UniVersalCoin (UVC) is Bitcoin Core 32.1 with merged mining (AuxPoW) and a few
parameter changes. If you already run Bitcoin Core, integrating UVC is the same
work: the same RPC interface, the same wallet, the same transaction and address
formats with UVC prefixes. Every change from Bitcoin Core is listed in
[uvc-review.md](uvc-review.md).

## Summary

| | |
| --- | --- |
| Name / ticker | UniVersalCoin / UVC |
| Decimals | 8 (1 UVC = 100,000,000 base units) |
| Consensus | SHA-256d proof of work, merged-mined with Bitcoin (AuxPoW, chain ID `0x5556`) |
| Block time | 2 minutes (ASERT difficulty, 12-hour half-life) |
| Coinbase maturity | 100 blocks |
| Block reward | 7.5 UVC, halving every 1,000,000 blocks |
| Maximum supply | 15,099,999.88 UVC (includes a 100,000 UVC premine, locked until 2027-12-18) |
| Launch | 17 December 2026 |
| Genesis block | `00000000803e76b4d99ea7c7ae0b206a79b54e79cfd20629ed869f0a04bcbd31` |
| P2P / RPC ports | 9733 / 9732 |
| Seed node | `seed.universalcoin.org.uk:9733` (DNS seed) and `141.227.189.35:9733` (fixed seed), both built into the node |
| Minimum relay fee | 0.000001 UVC/vB (1 base unit per vbyte), as Bitcoin Core |
| Source | https://github.com/StormRulzz/UniVersalCoin (MIT) |
| Releases (signed) | https://universalcoin.org.uk/downloads/ |
| Explorer | https://universalcoin.org.uk/explorer/ |
| Supply API | https://universalcoin.org.uk/api/supply/ (`total`, `circulating`, `max`, `supply.json`) |

## Address formats

| Type | Prefix | Example |
| --- | --- | --- |
| P2WPKH (native SegWit, default) | `uvc1q` | `uvc1qj49p0xy22uzx8kyt6z6dnav5wa96jcauyktjus` |
| P2TR (Taproot) | `uvc1p` | `uvc1pm607zxc7qvkz0shnv9ak9rg2y4nkvcc8shcmkggfwf5w969e0n6qfy2cm0` |
| P2SH (incl. wrapped SegWit) | `u` | `uKqLwY3htcTQ1UqRGpuvCgLGXgAgE51rAB` |
| P2PKH (legacy) | `U` | `UknqV6xFRTTGRRMYoKRYqpKtvcrEK7aEtM` |

Bech32 human-readable part `uvc`; base58 version bytes 68 (P2PKH), 130 (P2SH),
196 (WIF private keys). Validate addresses with `validateaddress`; never with
Bitcoin's prefixes.

## Running a node

1. Download a signed release from the downloads page and check it
   ([how](../contrib/release/README.md)), or build from source
   (`contrib/release/build-binaries.sh` makes the same release files).
2. Start `universalcoind` with a config such as:
   ```
   server=1
   txindex=1          # optional, for looking up any transaction
   rpcbind=127.0.0.1
   rpcallowip=127.0.0.1
   ```
   Data folder: `~/.universalcoin` on Linux, `%LOCALAPPDATA%\UniVersalCoin` on Windows;
   config file `universalcoin.conf`.
3. Use the usual Bitcoin Core calls: `getnewaddress`, `getreceivedbyaddress`,
   `listtransactions`, `listsinceblock`, `gettransaction`, `sendtoaddress`,
   `estimatesmartfee`, `getblockchaininfo` and so on. Block notifications work
   with `-blocknotify` / `-walletnotify` as in Bitcoin Core.

Merged-mined blocks carry an AuxPoW header (the Bitcoin parent block that
proved the work). `getblock` and `getblockheader` show it in an `auxpow`
field; block hashes, heights and transactions are otherwise as in Bitcoin.

## Confirmations and network security

Read this section before choosing how many confirmations to wait for.

UVC's security comes from the SHA-256 work spent on it. While UVC is
merged-mined by few or no Bitcoin pools, its hash rate is very small (in its
first days, one CPU miner of about 50 MH/s), so anyone with SHA-256 hardware
could rewrite recent blocks. Until large merged-mining pools include UVC:

- treat deposits as at risk of reorganisation, whatever the number of
  confirmations;
- check the current hash rate on the explorer (Mining Summary) before setting
  confirmation counts;
- consider deposit limits and manual review.

Once merged-mining pools carry UVC, a common starting point is 30 confirmations
(about one hour), adjusted to the hash rate at that time.

## Supply figures

`/api/supply/` is refreshed from a mainnet node every 10 minutes:

- `total`: all UVC that exist (sum of the UTXO set);
- `circulating`: `total` minus the 100,000 UVC premine while it is still
  locked (unspent and before 2027-12-18 00:00 UTC);
- `max`: 15099999.88000000;
- `supply.json`: the three figures with the block height and time.

Anyone can recompute them with `gettxoutsetinfo` and the premine details in
[uvc-premine.md](uvc-premine.md).

## Contact

Open an issue on GitHub: https://github.com/StormRulzz/UniVersalCoin/issues
