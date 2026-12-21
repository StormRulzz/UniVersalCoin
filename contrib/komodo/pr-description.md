# Add UVC (UniVersalCoin)

UniVersalCoin (UVC) is a proof-of-work coin: a Bitcoin Core v32.1 fork with
Namecoin-style merged mining (AuxPoW, chain ID 0x5556), SegWit (bech32 `uvc1...`),
2-minute blocks. Mainnet since 17 Dec 2026.

- Website: https://universalcoin.org.uk
- Explorer: https://universalcoin.org.uk/explorer/
- Source: https://github.com/StormRulzz/UniVersalCoin
- SLIP-0044 coin type 9733: https://github.com/satoshilabs/slips/pull/2144

## Electrum servers
Two ElectrumX servers (TCP, SSL and WSS). Both currently run on the same machine;
a second machine is planned.

- electrum1.universalcoin.org.uk: 50001 (TCP), 50002 (SSL), 50004 (WSS)
- electrum2.universalcoin.org.uk: 50011 (TCP), 50012 (SSL), 50014 (WSS)

Contact: X @UniVersalCoinHQ

## Test swap (UVC/LTC)
SWAP_LINKS

## Notes
- 100,000 UVC premine in block 1, locked by script until 2027-12-18, disclosed on the
  website and in the repository (doc/uvc-premine.md).
- Unrelated to the older ERC223 token "UniversalCoin (UVC)" on Ethereum Classic.
