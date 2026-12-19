import pathlib
import sys
root = pathlib.Path(sys.argv[1])
def edit(rel, pairs):
    p = root / rel
    s = p.read_text()
    for a, b in pairs:
        if s.count(a) != 1:
            sys.exit(f"{rel}: expected one match: {a!r} ({s.count(a)})")
        s = s.replace(a, b)
    p.write_text(s)

edit("CMakeLists.txt", [
    ('DESCRIPTION "Bitcoin client software"', 'DESCRIPTION "UniVersalCoin client software"'),
    ('HOMEPAGE_URL "https://bitcoincore.org/"', 'HOMEPAGE_URL "https://github.com/StormRulzz/UniVersalCoin"'),
])
edit("cmake/script/GenerateWindowsInstaller.cmake.in", [
    ('set(CLIENT_TARNAME "bitcoin")', 'set(CLIENT_TARNAME "universalcoin")'),
    ('set(BITCOIN_WRAPPER_NAME "bitcoin")', 'set(BITCOIN_WRAPPER_NAME "universalcoin")'),
    ('set(BITCOIN_GUI_NAME "bitcoin-qt")', 'set(BITCOIN_GUI_NAME "universalcoin-qt")'),
    ('set(BITCOIN_DAEMON_NAME "bitcoind")', 'set(BITCOIN_DAEMON_NAME "universalcoind")'),
    ('set(BITCOIN_CLI_NAME "bitcoin-cli")', 'set(BITCOIN_CLI_NAME "universalcoin-cli")'),
    ('set(BITCOIN_TX_NAME "bitcoin-tx")', 'set(BITCOIN_TX_NAME "universalcoin-tx")'),
    ('set(BITCOIN_WALLET_TOOL_NAME "bitcoin-wallet")', 'set(BITCOIN_WALLET_TOOL_NAME "universalcoin-wallet")'),
    ('set(BITCOIN_TEST_NAME "test_bitcoin")', 'set(BITCOIN_TEST_NAME "test_universalcoin")'),
    ('${CMAKE_CURRENT_LIST_DIR}/bitcoin-win64-setup.nsi', '${CMAKE_CURRENT_LIST_DIR}/universalcoin-win64-setup.nsi'),
    ('-V2 bitcoin-win64-setup.nsi', '-V2 universalcoin-win64-setup.nsi'),
])
edit("share/setup.nsi.in", [
    ('InstallDir $PROGRAMFILES64\\Bitcoin', 'InstallDir $PROGRAMFILES64\\UniVersalCoin'),
    # The release ships the GUI, daemon, cli, tx and wallet tool only.
    ('    File "@BIN_DIR@/@BITCOIN_WRAPPER_NAME@@EXEEXT@"\n', ''),
    ('    File "@LIBEXEC_DIR@/@BITCOIN_TEST_NAME@@EXEEXT@"\n', ''),
    ('    File "@abs_top_srcdir@/share/examples/bitcoin.conf"', '    File "@abs_top_srcdir@/share/examples/universalcoin.conf"'),
    ('    CreateShortcut "$SMPROGRAMS\\$StartMenuGroup\\@CLIENT_NAME@ (test signet).lnk" "$INSTDIR\\@BITCOIN_GUI_NAME@@EXEEXT@" "-signet" "$INSTDIR\\@BITCOIN_GUI_NAME@@EXEEXT@" 2\n', ''),
    ('    CreateShortcut "$SMPROGRAMS\\$StartMenuGroup\\@CLIENT_NAME@ (testnet4).lnk" "$INSTDIR\\@BITCOIN_GUI_NAME@@EXEEXT@" "-testnet4" "$INSTDIR\\@BITCOIN_GUI_NAME@@EXEEXT@" 3\n', ''),
    ('DisplayIcon $INSTDIR\\bitcoin-qt.exe', 'DisplayIcon $INSTDIR\\@BITCOIN_GUI_NAME@@EXEEXT@'),
    ('"URL:Bitcoin"', '"URL:UniVersalCoin"'),
    ('    # Lingering since 77b2923f87131a407f7d4193c54db22375130403\n    Delete /REBOOTOK "$SMPROGRAMS\\$StartMenuGroup\\Bitcoin Core (testnet, 64-bit).lnk"\n', ''),
    ('    Delete /REBOOTOK $INSTDIR\\bitcoin.conf', '    Delete /REBOOTOK $INSTDIR\\universalcoin.conf'),
    ('    Delete /REBOOTOK "$SMSTARTUP\\Bitcoin.lnk"', '    Delete /REBOOTOK "$SMSTARTUP\\UniVersalCoin.lnk"'),
])
print("installer rebranded")
