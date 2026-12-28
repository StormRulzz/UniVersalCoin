# Merged mining UniVersalCoin (UVC): guide for pool operators

UniVersalCoin is merged-mined with Bitcoin. A pool that already mines Bitcoin
can mine UVC at the same time with no extra hashrate: the pool puts a small
commitment to the UVC block in its Bitcoin coinbase, and any Bitcoin share
that also meets the UVC target becomes a UVC block.

UVC uses the same merged-mining (AuxPoW) format and RPC calls as Namecoin.
Pool software that already merge-mines Namecoin through `createauxblock` /
`submitauxblock` needs only a second auxiliary chain configured, with the
chain ID below.

## Chain facts

| Item | Mainnet | Testnet |
| --- | --- | --- |
| AuxPoW chain ID | `0x5556` (21846) | `0x5556` (21846) |
| Target block time | 120 seconds | 120 seconds |
| Difficulty | ASERT, adjusts every block, 12-hour half-life | same |
| Block reward | 7.5 UVC, halving every 1,000,000 blocks | same |
| Maximum supply | 15,099,999.88 UVC (incl. 100,000 premine in block 1), no tail emission | 14,999,999.88 UVC, no premine |
| Coinbase maturity | 100 blocks (about 3 h 20 min) | 100 blocks |
| P2P port | 9733 | 19733 |
| RPC port | 9732 | 19732 |
| Bech32 address prefix | `uvc1` | `tuvc1` |
| Base58 addresses | `U…` (P2PKH), `u…` (P2SH) | `v…` / `Q…` |
| Parent chain | Bitcoin (any SHA-256d parent is valid) | any SHA-256d parent |

Block 1 on mainnet carries the premine and is mined by the maintainer; pools
start from block 2. Merged mining is active from block 1, and `fStrictChainId` is on: a parent
block whose own version carries the UVC chain ID is rejected, so UVC cannot
be its own parent.

## 1. Run a node

Build from https://github.com/StormRulzz/UniVersalCoin (see `doc/build-unix.md`;
`contrib/seed/build-node.sh` does a wallet-free build). The daemon is
`universalcoind`, the client `universalcoin-cli`, and the config file
`~/.universalcoin/universalcoin.conf`.

```
server=1
# Pool's own RPC login; generate with share/rpcauth/rpcauth.py
rpcauth=pool:<salt>$<hash>
# Restrict that login to what a pool needs
rpcwhitelistdefault=0
rpcwhitelist=pool:createauxblock,submitauxblock,getblockchaininfo,getblockcount,getbestblockhash,getblock,getnetworkinfo,getpeerinfo,validateaddress
# Tell the pool at once when a new UVC block arrives
blocknotify=/path/to/pool-notify.sh %s
```

The node needs no wallet for merged mining: `createauxblock` takes the payout
address as an argument. Wait for `getblockchaininfo` to show
`initialblockdownload: false`; until then `createauxblock` returns
"UniVersalCoin is downloading blocks...". It also refuses work while the
node has no peers.

ZMQ is off in the reference builds. If your pool listens on ZMQ instead of
`blocknotify`, build with `-DWITH_ZMQ=ON` and set `zmqpubhashblock`.

## 2. Get work: `createauxblock`

```
universalcoin-cli createauxblock "uvc1q...your-payout-address"
```

```json
{
  "hash": "a586128406ad472ff5369683faa59f1fc30acdb948d3067e02695b55e99e2c9b",
  "chainid": 21846,
  "previousblockhash": "eeeacb6b19082b4e792bcc4818b0b05a41f8855178df7314e203abdc288457bb",
  "coinbasevalue": 750000000,
  "bits": "1e0fffff",
  "height": 11,
  "_target": "000000000000000000000000000000000000000000000000000000ffff0f0000"
}
```

`coinbasevalue` is in satoshi-sized units (1 UVC = 100,000,000).
Fees are included. `_target` is the target in little-endian hex. Because ASERT
retargets every block, take a fresh `createauxblock` whenever the UVC tip
changes. On the same tip it returns the cached block for that payout address,
rebuilt with new mempool transactions at most once a minute.

## 3. Commit to the UVC block in the parent coinbase

This is the standard AuxPoW commitment, identical to Namecoin's. Put it in
the scriptSig of the parent (Bitcoin) coinbase:

```
fabe6d6d  <aux merkle root, 32 bytes>  <merkle size, 4 bytes LE>  <merkle nonce, 4 bytes LE>
```

* **UVC as the only aux chain:** the root is the 32 bytes of the UVC `hash`
  in the order `createauxblock` prints them (the reverse of the block hash's
  internal byte order, as in Namecoin); the size is `1` and the nonce is `0`.
* **Several aux chains (for example Namecoin and UVC):** build the aux merkle
  tree the usual way. Each chain's slot is fixed by its chain ID and the
  merkle nonce, using the same slot rule as Namecoin. UVC's chain ID 21846
  must not share a slot with another chain's.

The `fabe6d6d` marker may appear only once in the coinbase, directly before
the root. (Without the marker, the root must start within the first 20 bytes
of the scriptSig; use the marker.) The size must be 2^(height of the aux
merkle branch).

## 4. Submit: `submitauxblock`

When a parent header's hash meets the UVC `_target`, serialise the AuxPoW and
submit it:

```
universalcoin-cli submitauxblock <hash from createauxblock> <serialised auxpow hex>
```

The serialised AuxPoW holds four parts: the parent coinbase transaction, the
merkle branch from that coinbase to the parent merkle root, the aux merkle
branch and index, and the 80-byte parent header. This is the same layout
Namecoin uses. `true` means the block was accepted.

A share that meets the Bitcoin target as well is also a Bitcoin block. Submit
it to bitcoind as normal; the two submissions are independent.

## 5. Test on testnet first

* Seed node: `141.227.189.35:19733` (add `testnet=1` and
  `addnode=141.227.189.35:19733` under `[test]`).
* Explorer: https://universalcoin.org.uk/explorer/
* Testnet difficulty is low enough for a CPU, so a full round trip
  (`createauxblock` → parent block → `submitauxblock`) runs in seconds.

The full round trip has been checked against a UVC testnet node. Work from
`createauxblock`, a parent header mined to `_target` and the commitment above
gave `submitauxblock` → `true`. The new block paid 7.5 UVC to the given
address and carried its AuxPoW. The repository's functional tests
`auxpow_mining.py`, `auxpow_invalidpow.py` and `auxpow_zerohash.py` cover the
same RPCs and the rejection cases.

## Contact

Open an issue at https://github.com/StormRulzz/UniVersalCoin/issues with your
pool name, the network you are testing (testnet or mainnet) and any errors
returned by `createauxblock` or `submitauxblock`.

## Public pools mining UVC

| Pool | Type | How |
| --- | --- | --- |
| [Kobold Pool](https://koboldpool.com) (independent) | Merged with BTC, PPLNS or solo | add `uvc=YOUR_UVC_ADDRESS` to the miner password |
| universalcoin.org.uk:3333 (project) | Solo UVC, no fee | user = your UVC address, password `x` |

Kobold Pool's blocks carry `/Kobold Pool/` in the parent coinbase (first seen
around height 17,962, 28 Dec 2026). Pools run by others are listed for
convenience; check their terms yourself.

## Public solo pool (open to anyone)

Any SHA-256 miner (Bitaxe, NerdQaxe, Antminer...) can solo-mine UVC on the
project's public pool. No sign-up, no fee: a block found by your miner pays the
full reward straight to your address; the server never holds coins.

    Stratum URL:  stratum+tcp://universalcoin.org.uk:3333
    User:         your UVC address (uvc1...)
    Password:     x

Usernames that are not a valid UVC address are refused. Get an address from the
UniVersalCoin wallet (https://universalcoin.org.uk/downloads/).

## Solo mining with your own ASIC (Bitaxe and similar)

`contrib/mining/setup-solo-pool.sh` installs ckpool in solo mode next to a UVC
mainnet node, with its own limited RPC login, on stratum port 3333:

    sudo bash contrib/mining/setup-solo-pool.sh

Point the miner at `stratum+tcp://<server>:3333`, user = your UVC address
(`uvc1...`), password `x`. Each block found pays the full reward straight to
that address; the server pays nothing out. Tested on a UVC test chain: ckpool
built a block from `getblocktemplate`, a stratum miner solved it and the node
accepted it, paying the miner's bech32 address.
