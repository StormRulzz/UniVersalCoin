# Add UVC (UniVersalCoin)

UniVersalCoin (UVC) is a proof-of-work coin: a Bitcoin Core v32.1 fork with
Namecoin-style merged mining (AuxPoW, chain ID 0x5556), SegWit (bech32 `uvc1...`),
2-minute blocks. Mainnet since 17 Dec 2026.

- Website: https://universalcoin.org.uk
- Explorer: https://universalcoin.org.uk/explorer/
- Source: https://github.com/StormRulzz/UniVersalCoin
- SLIP-0044 coin type 5556: registered (merged in https://github.com/satoshilabs/slips/pull/2144)

## Electrum servers
Two ElectrumX servers (TCP, SSL and WSS). Both currently run on the same machine;
a second machine is planned.

- electrum1.universalcoin.org.uk: 50001 (TCP), 50002 (SSL), 50004 (WSS)
- electrum2.universalcoin.org.uk: 50011 (TCP), 50012 (SSL), 50014 (WSS)

Contact: X @UniVersalCoinHQ

## Test swap (UVC/ETH), 23 Dec 2026
- [taker fee (ETH)](https://etherscan.io/tx/0x2c918fbfbfe984253d2feecc276322897dfac27edb16691d419944754ae14d80)
- [maker payment (UVC)](https://universalcoin.org.uk/explorer/tx/bc505ef39dee0459bd0f530fdec208e39894a9bace52863888988d7ebe9b789e)
- [taker payment (ETH)](https://etherscan.io/tx/0x428f0f7e5784e719987db185b265254e3a5b86a98a04232455605c805faa8a24)
- [taker payment spent (ETH)](https://etherscan.io/tx/0x23f3330db9e43fe9e23c7f95900f9184e0f35008a6962e52f06b5f163101a0b2)
[maker payment spent (UVC)](https://universalcoin.org.uk/explorer/tx/e22a187488d2d29a2d9f886c682dd3989d5291b6ee53a5609b9ffa24e678d17c)

## Notes
- 100,000 UVC premine in block 1, locked by script until 2027-12-18, disclosed on the
  website and in the repository (doc/uvc-premine.md).
- Unrelated to the older ERC223 token "UniversalCoin (UVC)" on Ethereum Classic.
