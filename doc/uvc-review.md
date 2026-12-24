# UniVersalCoin: review guide

This guide is for someone reviewing UniVersalCoin (UVC). Mainnet launched on
17 December 2026, before an external review; findings that need a consensus
change would need a coordinated upgrade. It
lists every change from Bitcoin Core v32.1, where each change lives, how it is
tested, and the questions the maintainer most wants answered.

## Baseline

| Part | Source |
| --- | --- |
| Bitcoin Core | tag `v32.1` (`f0de87f04062`) |
| Merged mining (AuxPoW) | Namecoin Core `auxpow` branch, commit `30091519ff04` (2026-12-14), patch applied onto v32.1 |
| AuxPoW miner RPC glue | Namecoin `nc32.1` versions of `rpc/auxpow_miner.*` and `test/auxpow_tests.cpp` (match the v32.1 mining interface) |
| ASERT difficulty | Bitcoin Cash Node `aserti3-2d` (`CalculateASERT`) |

```
git diff v32.1 HEAD -- src ':!src/test' ':!src/qt' ':!src/bench'
```

This shows 55 source files outside the tests. Most of the volume is the AuxPoW
patch and the removal of Bitcoin's seed lists.

The core AuxPoW files have **no differences** from the Namecoin `auxpow`
branch: `auxpow.cpp/.h`, `primitives/pureheader.cpp/.h` and
`wallet/rpc/auxpow.cpp`. `rpc/auxpow_miner.cpp/.h` differ only in the v32.1
mining-interface glue and two error strings.

## 1. Merged mining (AuxPoW)

| Setting | Mainnet | Testnet |
| --- | --- | --- |
| `nAuxpowChainId` | `0x5556` | `0x5556` |
| `nAuxpowStartHeight` | 0 | 0 |
| `fStrictChainId` | true | true |
| `nLegacyBlocksBefore` | 0 | 0 |

- Every block after genesis must carry chain ID `0x5556` in its version.
  Version-1 "legacy" blocks are rejected with `late-legacy-block`.
- A block may be **merged-mined**, where the parent block's hash meets the UVC
  target and the parent coinbase commits to the UVC block hash.
- A block may also be **mined directly**, where its own hash meets the target
  and it carries the chain ID but no AuxPoW. This is Namecoin's behaviour and
  is how testnet blocks are made with `generatetoaddress`.
- The commitment rules are Namecoin's (`CAuxPow::check` in `src/auxpow.cpp`):
  - a single `fabe6d6d` marker sits directly before the aux merkle root
  - the size is 2^(height of the aux merkle branch)
  - the chain-ID slot is fixed by the nonce
- RPCs: `createauxblock` / `submitauxblock`, which need no wallet, and the
  wallet's `getauxblock`.
- Tests:
  - unit: `auxpow_tests`
  - functional: `auxpow_mining.py` (with and without segwit),
    `auxpow_invalidpow.py`, `auxpow_zerohash.py`
  - a manual round trip on testnet, described in `doc/uvc-mining-pools.md`

**Please check:** that the patch was applied to v32.1 faithfully. Look at the
three files where merge conflicts were resolved by hand:
`kernel/chainparams.cpp`, `rpc/rawtransaction.cpp` and `validation.cpp`.

## 2. Difficulty: ASERT (aserti3-2d)

| Setting | Mainnet | Testnet |
| --- | --- | --- |
| Target spacing | 120 s | 120 s |
| Half-life | 43,200 s (12 h) | 43,200 s |
| Anchor | genesis block | genesis block |
| `powLimit` | `00000000ffff…` | `00000fff…` (2^236, CPU-mineable) |
| `nASERTAnchorBits` | 0 (= genesis `nBits`) | 0 |
| Min-difficulty blocks | no | no |

Code:

- `src/pow.cpp`:
  - `CalculateASERT` is copied verbatim from BCHN, with one change. The
    overflow assertion is relaxed from `powLimit >> 224 == 0` to
    `powLimit >> 239 == 0`, so the testnet limit of 2^236 is accepted. The
    reasoning, in the comment there, is that `refTarget × factor`
    (factor < 2^17) stays below 2^256 when `refTarget` < 2^239. The later
    left shifts already have their own overflow checks.
  - `GetNextASERTWorkRequired` and `PermittedASERTTransition` are new.
  - `GetNextWorkRequired` branches on `fASERT`.
- `nASERTAnchorBits` (in `consensus/params.h`) optionally sets the difficulty
  for block 1 onwards. It exists so the launch can start above the minimum;
  `contrib/devtools/launch-bits.py` converts a hashrate into the value.
- `src/headerssync.cpp`: during headers pre-sync and redownload, each
  header's `nBits` must equal the ASERT result exactly
  (`PermittedASERTTransition`). Before this change, ASERT chains accepted any
  `nBits` at that stage. The fix restores Bitcoin's protection against floods
  of low-work headers. `PermittedDifficultyTransition` (Bitcoin's 2016-block
  rule) is no longer used for ASERT chains.

Tests:

- `asert_tests`:
  - BCHN reference vectors
  - `uvc_asert_chain_test`
  - `uvc_asert_high_powlimit_test`
  - `uvc_asert_anchor_bits_test`
- `uvc_headerssync_tests`: the ASERT chain is accepted, `nBits ± 1` is
  rejected, redownload is checked, and the header check agrees with block
  validation. This test fails on the code from before the fix.
- `pow_tests`: Bitcoin's own tests, run with Bitcoin's timing.

**Please check:**

- **Anchor at genesis.** The anchor block's own time is used. Does a
  genesis timestamp set ahead of launch cause a problem during the first
  12–24 hours?
- **Timestamp manipulation.** The rules are Bitcoin's: median time past, and
  at most 2 hours in the future. BCH uses ASERT with the same timestamp rules.
- **Version bits.** `nPowTargetTimespan` now only sets the version-bits
  window.

## 3. Supply and subsidy

| Item | Value |
| --- | --- |
| Initial subsidy (`nInitialSubsidy`) | 750,000,000 (7.5 UVC) |
| Halving interval | 1,000,000 blocks |
| `MAX_MONEY` | 15,100,000 UVC |
| Premine (mainnet only) | 100,000 UVC in block 1 (`nPremineHeight`, `nPremineAmount`, `premineScript`) |
| Total ever issued | 1,509,999,988,000,000 units = 15,099,999.88 UVC (14,999,999.88 mined + 100,000 premine) |
| Genesis output | 7.5 UVC to `OP_RETURN`, unspendable (like Bitcoin's, it is never in the UTXO set) |

- `GetBlockSubsidy` in `validation.cpp` uses `nInitialSubsidy >> halvings`,
  which is zero from 64 halvings.
- `consensus/amount.h` sets `MAX_MONEY`. Fee-rate and amount strings say UVC.
- Tests: `uvc_subsidy_schedule_test` checks the exact total of
  1499999988000000, and `validation_tests` checks the subsidy limit. In the
  `tx_valid.json` vectors, two signed 21M-amount vectors were removed because
  they exceed `MAX_MONEY` and cannot be re-signed.

### Premine

Mainnet requires block 1's coinbase to contain an output of exactly 100,000 UVC
to a fixed P2WSH script. The block's subsidy is raised by the same amount, so the
miner of block 1 still receives the normal 7.5 UVC.

- Witness script `76a914dde85bbd3a29e957c86e5fcbb1291dc2c9accbf188ad0400ab056db1`,
  that is `wsh(and_v(v:pkh(K),after(1829088000)))`: the founder's key K (hash
  `dde85bbd…cbf1`), spendable only once median time past exceeds
  1829088000 (2027-12-18 00:00 UTC).
- Code: `consensus/params.h` (`nPremineHeight`, `nPremineAmount`,
  `premineScript`), `GetBlockSubsidy`, `ContextualCheckBlock` (`bad-cb-premine`),
  and `node/miner.cpp`, which adds the output to locally built block templates.
  Regtest can switch it on with the test-only `-uvcpremine=height:amount:script`.
- Tests: `uvc_premine_params_test` (values, total issuance, no premine on other
  networks) and `feature_uvc_premine.py`. The functional test checks that the block is
  rejected when the output is missing, 1 unit short, sent to another script or
  overpaid. It also checks that the miner includes the output and that the
  wallet can spend it only after the lock time.
- `getblocktemplate` reports `coinbasevalue` without the premine. External pool
  software would therefore build an invalid block 1, which is harmless because
  the maintainer mines block 1 before pools join.

## 4. Chain parameters (`src/kernel/chainparams.cpp`)

| Item | Mainnet | Testnet (`-testnet`) |
| --- | --- | --- |
| Message start | `d5 f3 c7 e9` | `c4 e7 d2 f5` |
| P2P / RPC port | 9733 / 9732 | 19733 / 19732 |
| Bech32 HRP | `uvc` | `tuvc` |
| Base58 P2PKH / P2SH / WIF | 68 / 130 / 196 | 132 / 58 / 239 |
| BIP32 xpub/xprv | Bitcoin's | Bitcoin's |
| BIP16 / BIP34 / 65 / 66 / CSV | 0 / 1 / 1 / 1 / 1 | same |
| SegWit | 0 | 0 |
| Taproot | always active | always active |
| `nMinimumChainWork`, `defaultAssumeValid` | 0 | 0 |
| Fixed seeds | `141.227.189.35:9733` | `141.227.189.35:19733` |
| DNS seeds | `seed.universalcoin.org.uk` | none |
| DNS seeds | none | none |

Genesis:

- **Mainnet** (launched 17 Dec 2026): "UniVersalCoin 17/Dec/2026 BTC 980541 1362e62b443fcf2bf87879943dd0c0cd3fe1f7d4f3ab5", time 1797527434 (17:10 UTC),
  nonce 828128585, `0x1d00ffff`, hash `00000000803e76b4…04bcbd31`. The message
  holds the hash of Bitcoin block 980541 (without leading zeros), so the chain
  cannot have started before that block.
- **Testnet:** "UniVersalCoin testnet 15/Dec/2026", time 1797358700, nonce
  1099728, `0x1e0fffff`, hash `0000043421b4…cc2813`.

The `testnet4` and `signet` slots have new magic bytes and ports and no seeds.
Regtest is unchanged from Bitcoin.

**Please check:**

- With minimum chain work at 0, a new node can be fed a fake low-work chain
  at first. This is the same risk as any new chain; `nMinimumChainWork` is
  meant to be raised in later releases.
- Using Bitcoin's xpub/xprv version bytes means UVC extended keys look
  identical to Bitcoin's. This is deliberate for wallet compatibility, but
  needs your opinion.

## 5. Network and protocol

- `PROTOCOL_VERSION` is 110017, with the feature versions moved up to
  `110012`–`110017`. This is Namecoin's numbering, needed because AuxPoW
  headers have variable size (`SIZE_HEADERS_LIMIT_VERSION = 110000`), so the
  headers limit is by size.
- `net_processing.cpp` and `node/blockstorage.cpp` handle the variable-size
  AuxPoW headers. These are Namecoin's changes.
- `index/txindex.cpp` computes the real header size instead of a fixed 80
  bytes.
- `bip324.cpp/.h` add a test-only overload so the BIP324 test vectors can use
  Bitcoin's magic bytes. Behaviour on the network is unchanged.
- User agent `/UniVersalCoin:32.1.0/`.

## 6. Block assembly: version bits are off

`node/miner.cpp` builds blocks with `SetBaseVersion(4, chainId)` and no longer
calls `ComputeBlockVersion`; Namecoin's comment there is
`FIXME: Active version bits after the always-auxpow fork!`. Miners therefore
**cannot signal BIP9 deployments**.

Every current soft fork is buried or always active, so nothing depends on
this today. A future soft fork would need the code that builds block versions
to be updated first. **Please confirm** this is acceptable for launch.

## 7. Mining on a quiet chain

- `DEFAULT_MAX_TIP_AGE` is **30 days** instead of 24 hours
  (`kernel/chainstatemanager_opts.h`). A node counts itself as "still
  downloading" only when its tip is older than this. With 24 hours, a day without
  blocks on a young chain would make every node refuse `createauxblock` and
  `getblocktemplate`, and nobody could restart mining.
- `createauxblock` calls `createNewBlock` with `cooldown=false`. With the
  cooldown on, a node still catching up kept the RPC (and `cs_main`) waiting for
  a new tip, which froze the node on regtest. Bitcoin Core's own documentation
  recommends turning the cooldown off for chains with a single miner.

## 8. Not consensus (rebranding)

- Binaries `universalcoind`, `-cli`, `-tx`, `-util` and `-wallet`, plus
  `universalcoin` (the GUI). The CMake target names are unchanged.
- Data directory `~/.universalcoin`, config `universalcoin.conf`, PID file
  `universalcoind.pid`. Client name "UniVersalCoin Core", unit "UVC".
- The wallet's default address type is bech32 again (Namecoin had changed it
  to legacy).

## Build and test

```
cmake -B build
cmake --build build -j$(nproc)
ctest --test-dir build                       # all unit tests
build/test/functional/test_runner.py         # functional tests
build/test/functional/test_runner.py auxpow_mining.py auxpow_invalidpow.py auxpow_zerohash.py
build/bin/test_bitcoin --run_test=asert_tests,uvc_headerssync_tests,validation_tests
```

Last full results:

- **Unit:** all 154 suites pass.
- **Functional:** of 302 scripts, 277 pass and 22 are skipped (features not
  built). 3 fail only because the test machine has no IPv6: `rpc_bind.py`
  twice and `feature_bind_extra.py`.

## Pre-review checks (23 Dec 2026)

Mechanical checks by the maintainer's side before an outside review. They are a
baseline, not a substitute for the review.

| Check | Result |
| --- | --- |
| AuxPoW core files against Namecoin `auxpow` commit `30091519ff04` | `auxpow.cpp/.h`, `primitives/pureheader.cpp/.h`, `wallet/rpc/auxpow.cpp`: byte-identical. `rpc/auxpow_miner.cpp/.h`: only the v32.1 `interfaces::Mining` glue, two error strings and `cooldown=false` |
| Unit tests `asert_tests`, `uvc_headerssync_tests`, `validation_tests`, `auxpow_tests`, `pow_tests` | all pass (includes `uvc_subsidy_schedule_test`, `uvc_premine_params_test`) |
| Functional `feature_uvc_premine.py`, `auxpow_mining.py` (± segwit), `auxpow_invalidpow.py`, `auxpow_zerohash.py` | all pass |
| Live issuance at height 11,439 (supply API, UTXO sum) | 185,792.5 UVC = 100,000 + 7.5 × 11,439 exactly |
| Released v1.3.1 binaries | signature and checksums verified from the public download; built from `30bee6d` |

## What the maintainer most wants answered

1. Can a miner or peer make two nodes disagree? That is, is there any
   consensus difference between the header-only path (`headerssync`) and
   full block validation under ASERT plus AuxPoW?
2. Is the relaxed ASERT overflow bound (`powLimit < 2^239`) safe for the
   testnet limit, and does it change nothing for mainnet?
3. Is the issuance exactly as stated, with no path to more than
   15,099,999.88 UVC, and is the premine output really unspendable before
   2027-12-18 00:00 UTC (median time past)?
4. Is anything in the AuxPoW merge onto v32.1 different from Namecoin's
   behaviour, apart from the chain ID and parameters?
5. Are there launch risks in sections 4 and 6 that should block mainnet?

Please send findings as GitHub issues, or privately to the maintainer for
anything exploitable.
