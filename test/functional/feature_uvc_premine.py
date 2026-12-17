#!/usr/bin/env python3
# Copyright (c) 2026 The UniVersalCoin Core developers
# Distributed under the MIT software license, see the accompanying
# file COPYING or http://www.opensource.org/licenses/mit-license.php.
"""UniVersalCoin premine rule.

The premine block's coinbase must pay exactly the premine amount to the fixed
script, on top of the normal subsidy. This test uses the same kind of script as
mainnet: wsh(and_v(v:pkh(KEY),after(T))), a key locked until time T.

Checks:
- blocks without the premine output, with a wrong amount or a wrong script are rejected
- the node's own miner includes the premine automatically
- the owner's wallet sees the output and can spend it only after T
"""
import copy

from test_framework.blocktools import create_block, create_coinbase
from test_framework.messages import COIN, CTxOut
from test_framework.test_framework import BitcoinTestFramework
from test_framework.util import assert_equal, assert_raises_rpc_error

PREMINE = 100_000 * COIN
LOCK_TIME = 1_900_000_000  # time lock, well after the test's start


class UVCPremineTest(BitcoinTestFramework):
    def set_test_params(self):
        self.num_nodes = 1
        self.setup_clean_chain = True

    def skip_test_if_missing_module(self):
        self.skip_if_no_wallet()

    def run_test(self):
        node = self.nodes[0]

        # Owner key from the wallet, its private descriptor, and the locked premine script.
        addr = node.getnewaddress(address_type="bech32")
        info = node.getaddressinfo(addr)
        index = int(info["hdkeypath"].split("/")[-1])
        wpkh = next(d["desc"] for d in node.listdescriptors(True)["descriptors"]
                    if d["desc"].startswith("wpkh(") and not d.get("internal"))
        key = wpkh[len("wpkh("):wpkh.index(")")].replace("/0/*", f"/0/{index}")
        pub = info["pubkey"]
        lock_desc_pub = node.getdescriptorinfo(f"wsh(and_v(v:pkh({pub}),after({LOCK_TIME})))")["descriptor"]
        lock_addr = node.deriveaddresses(lock_desc_pub)[0]
        script = node.getaddressinfo(lock_addr)["scriptPubKey"]
        self.log.info(f"Premine script {script}")

        self.restart_node(0, extra_args=[f"-uvcpremine=1:{PREMINE}:{script}"])
        node = self.nodes[0]
        tip = int(node.getbestblockhash(), 16)
        block_time = node.getblockheader(node.getbestblockhash())["time"] + 1

        def block_with(outputs):
            cb = create_coinbase(1)
            cb.vout = outputs
            b = create_block(tip, cb, ntime=block_time)
            b.solve()
            return b

        miner_out = CTxOut(50 * COIN, bytes.fromhex(node.getaddressinfo(node.getnewaddress())["scriptPubKey"]))
        good_premine = CTxOut(PREMINE, bytes.fromhex(script))

        self.log.info("Block 1 without the premine output is rejected")
        assert_equal(node.submitblock(block_with([miner_out]).serialize().hex()), "bad-cb-premine")

        self.log.info("Block 1 with the premine amount off by one is rejected")
        short = copy.deepcopy(good_premine)
        short.nValue -= 1
        assert_equal(node.submitblock(block_with([miner_out, short]).serialize().hex()), "bad-cb-premine")

        self.log.info("Block 1 paying the premine to another script is rejected")
        wrong = CTxOut(PREMINE, miner_out.scriptPubKey)
        assert_equal(node.submitblock(block_with([miner_out, wrong]).serialize().hex()), "bad-cb-premine")

        self.log.info("Block 1 paying more than subsidy + premine is rejected")
        greedy = CTxOut(50 * COIN + 1, miner_out.scriptPubKey)
        assert_equal(node.submitblock(block_with([greedy, good_premine]).serialize().hex()), "bad-cb-amount")

        self.log.info("The node's own miner includes the premine")
        h1 = self.generatetoaddress(node, 1, node.getnewaddress())[0]
        cb = node.getblock(h1, 2)["tx"][0]
        premine_outs = [o for o in cb["vout"] if o["scriptPubKey"]["hex"] == script]
        assert_equal(len(premine_outs), 1)
        assert_equal(premine_outs[0]["value"], 100_000)
        assert_equal(sum(o["value"] for o in cb["vout"]), 100_050)

        self.log.info("Block 2 has the normal subsidy only")
        h2 = self.generatetoaddress(node, 1, node.getnewaddress())[0]
        assert_equal(sum(o["value"] for o in node.getblock(h2, 2)["tx"][0]["vout"]), 50)

        self.log.info("Owner imports the locked descriptor and sees the premine")
        raw = f"wsh(and_v(v:pkh({key}),after({LOCK_TIME})))"
        lock_desc = f"{raw}#{node.getdescriptorinfo(raw)['checksum']}"  # keep the private key in it
        res = node.importdescriptors([{"desc": lock_desc, "timestamp": 0}])[0]
        assert res["success"], res
        self.generatetoaddress(node, 100, node.getnewaddress())  # coinbase maturity
        utxos = [u for u in node.listunspent() if u["scriptPubKey"] == script]
        assert_equal(len(utxos), 1)
        assert_equal(utxos[0]["amount"], 100_000)

        dest = node.getnewaddress()
        outpoint = [{"txid": utxos[0]["txid"], "vout": utxos[0]["vout"]}]

        self.log.info("Spending before the lock time fails")
        psbt = node.walletcreatefundedpsbt(outpoint, [{dest: 99_999}], LOCK_TIME, {"add_inputs": False})["psbt"]
        signed = node.walletprocesspsbt(psbt)
        assert signed["complete"]
        assert_raises_rpc_error(-26, "non-final", node.sendrawtransaction, signed["hex"])

        self.log.info("After the lock time (median time past) the owner can spend it")
        node.setmocktime(LOCK_TIME + 3600)
        self.generatetoaddress(node, 11, node.getnewaddress())  # move median time past beyond the lock
        assert node.getblockchaininfo()["mediantime"] > LOCK_TIME
        txid = node.sendrawtransaction(signed["hex"])
        self.generatetoaddress(node, 1, node.getnewaddress())
        assert_equal(node.gettransaction(txid)["confirmations"], 1)


if __name__ == "__main__":
    UVCPremineTest(__file__).main()
