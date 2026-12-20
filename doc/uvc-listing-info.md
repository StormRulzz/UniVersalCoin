# UniVersalCoin: listing information

Everything coin-tracking sites (CoinMarketCap, CoinGecko and others) and
exchanges usually ask for, in one place. Copy the answers from here so every
application says the same thing. Technical integration details for exchanges
are in [uvc-exchange-integration.md](uvc-exchange-integration.md).

## Basics

| Field | Answer |
| --- | --- |
| Name | UniVersalCoin |
| Ticker / symbol | UVC |
| Asset type | Coin (own blockchain), not a token on another chain |
| Contract address | None (native coin) |
| Launch date | 17 December 2026 (mainnet genesis) |
| Consensus / algorithm | Proof of work, SHA-256d, merged-mined with Bitcoin (AuxPoW) |
| Based on | Bitcoin Core 32.1 (MIT license) |
| Decimals | 8 |
| Block time | 2 minutes |
| Block reward | 7.5 UVC, halving every 1,000,000 blocks |
| Max supply | 15,099,999.88 UVC |
| Total and circulating supply | Live from the supply API (below) |
| Premine | 100,000 UVC (0.66% of max supply) to the founder in block 1, locked by consensus until 2027-12-18 00:00 UTC |
| ICO / IEO / token sale | None |
| Team | Single independent developer (GitHub: StormRulzz) |
| Name clash | Not related to the "UniversalCoin (UVC)" ERC223 token on Ethereum Classic (contract 0x76d0184CF511788032A74a1FB91146e63F43dd53) or to "UniversalCoin (UNV)" (2014 and 2018). Say so in every application. |

## Descriptions

**One line (up to ~150 characters):**
UniVersalCoin (UVC) is an open-source proof-of-work coin built on Bitcoin Core and merged-mined with Bitcoin.

**Short (about 70 words):**
UniVersalCoin (UVC) is an open-source cryptocurrency built on Bitcoin Core 32.1.
It is merged-mined with Bitcoin through AuxPoW, so Bitcoin miners can secure it
alongside Bitcoin. Blocks come every two minutes, difficulty adjusts every block
with ASERT, and the supply is capped at 15,099,999.88 UVC with no tail emission.
The founder's 100,000 UVC premine is disclosed and locked by the consensus rules
until December 2027. There was no coin sale.

**Long:**
UniVersalCoin (UVC) launched on 17 December 2026 as its own proof-of-work
blockchain, built from Bitcoin Core 32.1 with Namecoin's merged-mining (AuxPoW)
support. Merged mining lets Bitcoin mining pools produce UVC blocks with the same
work they spend on Bitcoin, at no extra cost. The chain keeps Bitcoin's
transaction model, scripts, SegWit and Taproot. Blocks arrive every two minutes
and the ASERT algorithm adjusts difficulty every block. Miners receive 7.5 UVC
per block, halving every 1,000,000 blocks (about 3.8 years), for a maximum
supply of 15,099,999.88 UVC including a 100,000 UVC founder premine that the
consensus rules keep unspendable until 18 December 2027. There was no ICO or
coin sale. The code is MIT-licensed on GitHub with signed releases for Windows
and Linux, a wallet app, a public block explorer and documentation of every
change from Bitcoin Core.

## Links

| Field | Answer |
| --- | --- |
| Website | http://141.227.189.35/ (domain to follow) |
| Block explorer | http://141.227.189.35/explorer/ |
| Source code | https://github.com/StormRulzz/UniVersalCoin |
| Downloads (signed) | http://141.227.189.35/downloads/ |
| Technical documentation / "whitepaper" | https://github.com/StormRulzz/UniVersalCoin/blob/main/doc/uvc-review.md |
| Premine details | https://github.com/StormRulzz/UniVersalCoin/blob/main/doc/uvc-premine.md |
| Total supply API | http://141.227.189.35/api/supply/total |
| Circulating supply API | http://141.227.189.35/api/supply/circulating |
| Max supply API | http://141.227.189.35/api/supply/max |
| All figures (JSON) | http://141.227.189.35/api/supply/supply.json |
| X (Twitter) | https://x.com/UniVersalCoinHQ |
| Logo | `contrib/media/` in the repository: SVG and PNG at 64-1024 px (200x200 for CoinMarketCap) |

### How circulating supply is counted

Circulating = all UVC in existence (sum of the UTXO set) minus the 100,000 UVC
premine while it is still locked. The figures are refreshed from a mainnet node
every 10 minutes and can be checked by anyone with `gettxoutsetinfo`.

## Still needed before applying

Listing sites and exchanges will also ask for these, which UVC does not have yet:

- **Domain with HTTPS** for the website, explorer and APIs (the IP address
  looks temporary to reviewers).
- **A project email address** on that domain (for example `contact@<domain>`),
  not a personal one.
- **More community links**: X is set up (@UniVersalCoinHQ); a Discord or
  Telegram group, or a BitcoinTalk announcement thread, helps too.
- **Merged-mining pools carrying UVC**, so the hash rate (and so the chain's
  security) is more than one CPU miner. Exchanges check this.
- **Trading on at least one exchange tracked by the listing site** with real
  volume. CoinMarketCap and CoinGecko list coins once they trade.
