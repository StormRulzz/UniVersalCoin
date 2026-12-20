# Komodo / Gleec DEX listing files for UVC

Prepared for a pull request to https://github.com/GLEECBTC/coins
(see the listing guide: komodo-defi-framework/tutorials/listing-a-new-coin).

| File | Goes to |
|---|---|
| `coins-entry.json` | appended to the `coins` file |
| `electrums/UVC` | `electrums/UVC` (2 servers on one machine, TCP + SSL/WSS) |
| `explorers/UVC` | `explorers/UVC` |
| `explorer_paths-entry.json` | merged into `explorers/explorer_paths.json` |
| `icons_original/uvc.png` | `icons_original/uvc.png` (128x128) |
| `swaps/` | the test swap's five transaction links (after the swap) |

`kdf-check.sh` runs the official KDF on the server with a throwaway wallet to
check the entry before submitting. Derivation path uses SLIP-0044 coin type
9733 (registration pending).
