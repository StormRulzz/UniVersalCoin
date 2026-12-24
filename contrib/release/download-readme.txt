UniVersalCoin (UVC) - wallet app and command-line programs
==========================================================

UniVersalCoin is experimental open-source software, based on Bitcoin Core.
UVC has no promised value, is not an investment and is not offered for sale.
Use it at your own risk. 100,000 UVC were created for the founder in block 1
and are locked until 18 December 2027 (see README.md).

What is in the bin folder
-------------------------
  universalcoin-qt      the wallet app (node + wallet with windows and
                        buttons) - start here if you are not sure
  universalcoind        the node: connects to the network, keeps the chain,
                        holds your wallets
  universalcoin-cli     sends commands to a running node
  universalcoin-wallet  offline wallet tool
  universalcoin-tx      builds and edits raw transactions
  universalcoin-util    small helper tools

Check the download first
------------------------
Each release folder has SHA256SUMS and SHA256SUMS.asc, signed with the release
key B55A 030A 094B 24EB 1F4B FC21 F06E B7E6 9253 6FF7.
  Linux:   sha256sum --ignore-missing -c SHA256SUMS
           gpg --verify SHA256SUMS.asc SHA256SUMS
  Windows: certutil -hashfile <file> SHA256   (compare with SHA256SUMS)
The Windows programs are not code-signed, so Windows SmartScreen may warn
you before the first run.

Start the wallet app
--------------------
Windows: run the installer (universalcoin-...-win64-setup.exe) and start
"UniVersalCoin Core" from the Start menu, or run bin\universalcoin-qt.exe
from the zip. Linux: ./bin/universalcoin-qt
On first start it asks where to keep the block chain, then connects to the
network. Create a wallet from File > Create Wallet and encrypt it.

Start a node without the app
----------------------------
Linux:
  ./bin/universalcoind -daemon
  ./bin/universalcoin-cli getblockchaininfo
Windows (PowerShell, in the unzipped folder):
  .\bin\universalcoind.exe
  (leave it open; in a second PowerShell window:)
  .\bin\universalcoin-cli.exe getblockchaininfo

The node finds the network through seed.universalcoin.org.uk (port 9733).
Data folders (put universalcoin.conf from this download there if you want it):
  Linux:   ~/.universalcoin
  Windows: %LOCALAPPDATA%\UniVersalCoin

Make a wallet and an address
----------------------------
  universalcoin-cli createwallet main
  universalcoin-cli getnewaddress
Back up your wallet (universalcoin-cli backupwallet <file>) and keep the
backup somewhere safe. Nobody can recover lost coins.

Mining
------
UVC is merged-mined with Bitcoin (AuxPoW). Solo CPU mining: see
contrib/miner in the source. Pools: doc/uvc-mining-pools.md.

Source code, explorer and docs
------------------------------
  https://github.com/StormRulzz/UniVersalCoin
  https://universalcoin.org.uk/
License: MIT (COPYING.txt)
