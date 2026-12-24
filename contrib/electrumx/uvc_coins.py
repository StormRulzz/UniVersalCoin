# ruff: noqa: F821  (fragment: AuxPowMixin, Coin and lib_tx come from electrumx/lib/coins.py)

# --- UniVersalCoin (UVC) -------------------------------------------------
# Appended to electrumx/lib/coins.py by contrib/electrumx/setup-electrumx.sh.
# UVC is a Bitcoin Core fork with Namecoin-style merged mining (AuxPoW,
# version bit 0x100) and SegWit, so it reuses ElectrumX's AuxPoW support.


class UniVersalCoin(AuxPowMixin, Coin):
    NAME = "UniVersalCoin"
    SHORTNAME = "UVC"
    NET = "mainnet"
    XPUB_VERBYTES = bytes.fromhex("0488b21e")
    XPRV_VERBYTES = bytes.fromhex("0488ade4")
    P2PKH_VERBYTE = bytes([68])
    P2SH_VERBYTES = (bytes([130]),)
    WIF_BYTE = bytes([196])
    GENESIS_HASH = ('00000000803e76b4d99ea7c7ae0b206a'
                    '79b54e79cfd20629ed869f0a04bcbd31')
    DESERIALIZER = lib_tx.DeserializerAuxPowSegWit
    TX_COUNT = 1
    TX_COUNT_HEIGHT = 1
    TX_PER_BLOCK = 1
    RPC_PORT = 9732
    PEER_DEFAULT_PORTS = {'t': '50001', 's': '50002'}
    PEERS = []


class UniVersalCoinTestnet(UniVersalCoin):
    SHORTNAME = "TUVC"
    NET = "testnet"
    XPUB_VERBYTES = bytes.fromhex("043587cf")
    XPRV_VERBYTES = bytes.fromhex("04358394")
    P2PKH_VERBYTE = bytes([132])
    P2SH_VERBYTES = (bytes([58]),)
    WIF_BYTE = bytes([239])
    GENESIS_HASH = ('0000043421b4b13bb18a072c0a6766d9'
                    '217a49aeeaba1fef409be50649cc2813')
    RPC_PORT = 19732
    PEER_DEFAULT_PORTS = {'t': '51001', 's': '51002'}


class UniVersalCoinRegtest(UniVersalCoinTestnet):
    NET = "regtest"
    P2PKH_VERBYTE = bytes([111])
    P2SH_VERBYTES = (bytes([196]),)
    GENESIS_HASH = ('0f9188f13cb7b2c71f2a335e3a4fc328'
                    'bf5beb436012afca590b1a11466e2206')
    RPC_PORT = 18443
