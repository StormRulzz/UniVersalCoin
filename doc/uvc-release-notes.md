# UniVersalCoin release notes

Downloads: https://universalcoin.org.uk/downloads/ — every release has a
`SHA256SUMS` file signed with the release key
(`B55A 030A 094B 24EB 1F4B FC21 F06E B7E6 9253 6FF7`, `contrib/release/release-key.asc`).

## v1.3.1 (not yet released)

- **Wallet: coin type changed to 5556.** New mainnet wallets derive keys under
  SLIP-0044 coin type 5556 (`m/84'/5556'/...`), the same number as UVC's
  merged-mining chain ID 0x5556. The registry reviewer found that 9733, used by
  v1.3.0, was also requested by two other projects. Wallets made with v1.3.0
  keep their 9733 paths and keep working; nothing moves. Wallets made before
  v1.3.0 keep their original paths too.
- No consensus changes.

## v1.3.0 (23 Dec 2026)

- **Wallet: UniVersalCoin's own derivation path.** New mainnet wallets derive
  keys under coin type 9733 (`m/84'/9733'/...` for bech32 addresses;
  replaced by 5556 in v1.3.1)
  instead of Bitcoin's 0. Wallets created with earlier versions keep the paths
  they were created with; nothing in an existing wallet changes. Restore old
  wallets from their backup file.
- Mining: `contrib/mining/setup-solo-pool.sh` sets up a solo stratum pool
  (ckpool) on a node, so ASIC miners such as a Bitaxe can mine UVC directly.
- Network: `contrib/electrumx/` (ElectrumX servers for light wallets and the
  Komodo/Gleec DEX) and `contrib/seed/setup-second-machine.sh`.
- No consensus changes: v1.3.0 nodes and v1.2.x nodes follow the same chain.

## v1.2.1 (20 Dec 2026)

- DNS seed `seed.universalcoin.org.uk` built in, so nodes find peers without a
  hard-coded IP.
- Larger default wallet window (960×680) and a 760×540 minimum.

## v1.2.0 (19 Dec 2026)

- Wallet app rebranded to UniVersalCoin with a dark theme
  (`-uvctheme=system` keeps the platform look), UVC units and the
  `universalcoin:` payment URI scheme.
- Windows installer installs to `Program Files\UniVersalCoin`.

## v1.0.0 (17 Dec 2026)

- Mainnet launch. Genesis `00000000803e76b4d99ea7c7ae0b206a79b54e79cfd20629ed869f0a04bcbd31`.
