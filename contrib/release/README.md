# UniVersalCoin release signing

Every release comes with `SHA256SUMS` (a checksum per file) and
`SHA256SUMS.asc` (a signature over that list) made with the key below.

| | |
| --- | --- |
| Key | UniVersalCoin Releases (Ed25519) |
| Fingerprint | `B55A 030A 094B 24EB 1F4B  FC21 F06E B7E6 9253 6FF7` |
| Created | 2026-12-17 |
| Expires | 2031-12-16 |
| Public key | [`release-key.asc`](release-key.asc) |

## Check a download

Put the downloaded files, `SHA256SUMS` and `SHA256SUMS.asc` in one folder, then:

```
contrib/release/verify-release.sh <that folder>
```

It accepts only a signature from the fingerprint above, then checks every
downloaded file against its checksum. Anything else prints `BAD` or `FAILED`.

## Sign a release (maintainer)

```
contrib/release/sign-release.sh <folder with the release files>
```
