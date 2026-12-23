# UniVersalCoin premine

Mainnet block 1 pays **100,000 UVC** to a script that only the founder's key can
spend, and only after **18 December 2027, 00:00 UTC**. The node enforces this:
a block 1 without exactly this output is invalid.

| | |
| --- | --- |
| Amount | 100,000 UVC (0.66% of the 15,099,999.88 UVC total) |
| Owner address (key) | `uvc1qmh59h0f698540jrwtl9mz2gacty6ejl3zfzwx6`, key hash `dde85bbd3a29e957c86e5fcbb1291dc2c9accbf1` |
| Lock | `after(1829088000)`: spendable once the chain's median time past is later than 2027-12-18 00:00 UTC |
| Script | `wsh(and_v(v:pkh(KEY),after(1829088000)))`, witness script `76a914dde85bbd3a29e957c86e5fcbb1291dc2c9accbf188ad0400ab056db1` |
| Output script | `002062590f93d0dd58e0d8946d362fd6d0c8de06345f4bfcc3020e49700cf575e40a` |
| Premine address (P2WSH) | `uvc1qvfvsly7sm4vwpky5d5mzl4kser0qvdzlf07vxqswf9cqeat4us9qjettha` |
| Paid in | mainnet block 1, mined 18 Dec 2026 |

Anyone can check the output and its lock on the explorer, in block 1's coinbase.

## Keep it safe until then

The premine belongs to the key behind the owner address in the `main` wallet.
Any backup of that wallet (`universalcoin-cli backupwallet …`) also covers the
premine. Keep at least two backups, one offline, and encrypt the wallet.

## Spending it (after 18 December 2027)

Run these in Ubuntu on the computer that has the `main` wallet:

1. Find the key's position in the wallet:
   ```
   universalcoin-cli getaddressinfo uvc1qmh59h0f698540jrwtl9mz2gacty6ejl3zfzwx6
   ```
   Note the last number of `hdkeypath` (for example `.../0/0` means `0`) and
   the `hdmasterfingerprint` (8 hex characters). On mainnet the owner key is
   `m/84h/0h/0h/0/0`, number `0`.
2. Show the wallet's private descriptors. If the wallet is encrypted, unlock it
   first with `walletpassphrase`.
   ```
   universalcoin-cli listdescriptors true
   ```
   Take the `wpkh(...)` entry with `"internal": false` whose key starts with
   `[<hdmasterfingerprint from step 1>/...`. Encrypting a wallet adds a second
   set of keys, so there may be more than one such entry; only the one with
   the matching fingerprint is right. Its key looks like
   `[fingerprint/84h/0h/0h]xprv…/0/*`; replace `/0/*` with `/0/<number from step 1>`.
   This is a private key, so keep it off screenshots and out of chats.
3. Build the descriptor `wsh(and_v(v:pkh(<key from step 2>),after(1829088000)))` and get its checksum:
   ```
   universalcoin-cli getdescriptorinfo "wsh(and_v(v:pkh(<key>),after(1829088000)))"
   ```
4. Import it with that checksum appended, then rescan from the start:
   ```
   universalcoin-cli importdescriptors '[{"desc": "wsh(and_v(v:pkh(<key>),after(1829088000)))#<checksum>", "timestamp": 0}]'
   ```
   `listunspent` now shows the 100,000 UVC output.
5. Spend it with the lock time set, for example to a new address:
   ```
   universalcoin-cli walletcreatefundedpsbt '[{"txid":"<txid>","vout":<n>}]' '[{"<new address>": 99999.99}]' 1829088000 '{"add_inputs": false}'
   universalcoin-cli walletprocesspsbt <psbt>
   universalcoin-cli sendrawtransaction <hex>
   ```
   Before the lock time the node refuses it as `non-final`.

These exact steps are tested in `test/functional/feature_uvc_premine.py`.

## Wallet versions and derivation paths

From v1.3.1, new mainnet wallets derive keys under UniVersalCoin's own
SLIP-0044 coin type 5556 (`m/84h/5556h/0h/...`). Wallets created earlier keep
the descriptors they were created with, so the premine owner key stays at
`m/84h/0h/0h/0/0` (fingerprint `5f14a1c3`) in the existing wallet and its
backups. Restore from the wallet backup file, not by re-deriving a fresh
v1.3.0 wallet from the seed alone.
