# Genesis block tools

`make-genesis.py` builds a UniVersalCoin genesis block exactly as
`CreateUVCGenesisBlock` in `src/kernel/chainparams.cpp` does:

- Bitcoin's coinbase scriptSig carrying your message
- one OP_RETURN output of 7.5 UVC, so the genesis reward can never be spent
- version 1

It then grinds a nonce with `grind.c`, which needs gcc and OpenSSL headers
(`sudo apt install build-essential libssl-dev`).

## Launch day

1. Pick a message that proves the chain did not exist earlier, such as a
   headline from that day, and a start time a little ahead of the launch.
2. Run:
   ```
   contrib/genesis/make-genesis.py --msg "UniVersalCoin <dd/Mon/yyyy>: <headline>" --time <unix time> --bits 1d00ffff
   ```
   At minimum mainnet difficulty this takes about 4 billion hashes on average,
   from minutes to a few hours on one core.
3. Paste the three printed lines over the `CreateUVCGenesisBlock(...)` call and
   its two `assert`s in `CMainParams`, rebuild, and run the unit tests.

The launch difficulty for block 1 onwards is set separately, by
`nASERTAnchorBits` (see `contrib/devtools/launch-bits.py`). The genesis keeps
`1d00ffff`.

## Check an existing genesis

```
contrib/genesis/make-genesis.py --msg "UniVersalCoin 17/Dec/2026 BTC 980495 513a8d8ae3d7a9273ea2fc0c563e7492da3e67b6e0b2" --time 1797518433 --bits 1d00ffff --nonce 248110280
contrib/genesis/make-genesis.py --msg "UniVersalCoin testnet 15/Dec/2026" --time 1797358700 --bits 1e0fffff --nonce 1099728
```

Both print the hashes asserted in `chainparams.cpp`.
