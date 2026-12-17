// UniVersalCoin overrides for btc-rpc-explorer's Bitcoin coin definition.
// Appended to app/coins/btc.js by setup-explorer.sh; genesis data comes from
// uvc-genesis.json, which that script writes from the running node.
(function () {
	const c = module.exports;
	const Decimal = require("decimal.js");
	const fs = require("fs");
	const path = require("path");

	const SPACING = 120;              // 2-minute blocks
	const HALVING = 1000000;          // blocks per halving
	const INITIAL = new Decimal(7.5); // UVC per block at height 0
	const MAX_SUPPLY = new Decimal("15099999.88");
	const PREMINE = new Decimal(100000); // mainnet block 1, time-locked until 2027-12-18

	c.name = "UniVersalCoin";
	c.ticker = "UVC";

	const names = { BTC: "UVC", mBTC: "mUVC" };
	c.currencyUnits.forEach(u => {
		if (names[u.name]) {
			u.values = u.values.map(v => v.replace("btc", "uvc").replace("BTC", "UVC"));
			u.name = names[u.name];
		}
	});
	// Fiat units would need an exchange rate that UVC doesn't have.
	c.currencyUnits = c.currencyUnits.filter(u => !u.type || u.type !== "exchanged");
	c.currencyUnitsByName = {};
	c.currencyUnits.forEach(u => { c.currencyUnitsByName[u.name] = u; });
	c.defaultCurrencyUnit = c.currencyUnitsByName["UVC"];

	c.siteTitlesByNetwork = { main: "UniVersalCoin Explorer", test: "UniVersalCoin Testnet Explorer", regtest: "UniVersalCoin Regtest Explorer", signet: "UniVersalCoin Signet Explorer" };
	c.coinColorsByNetwork = { main: "#2b6cb0", test: "#1daf00", signet: "#af008c", regtest: "#777" };
	c.demoSiteUrlsByNetwork = {};
	c.knownTransactionsByNetwork = {};
	c.miningPoolsConfigUrls = [];
	c.historicalData = [];
	c.exchangeRateData = null;
	c.goldExchangeRateData = null;
	// Supply starts at 0: the UVC genesis output is unspendable (Bitcoin's code assumes 50).
	const zero = { height: 0, total_amount: "0" };
	c.utxoSetCheckpointsByNetwork = { main: zero, test: zero, signet: zero };
	c.coinSupplyCheckpointsByNetwork = { main: [0, new Decimal(0)], test: [0, new Decimal(0)], signet: [0, new Decimal(0)], regtest: [0, new Decimal(0)] };

	c.targetBlockTimeSeconds = SPACING;
	c.targetBlockTimeMinutes = SPACING / 60;
	c.difficultyAdjustmentBlockCount = 1; // ASERT adjusts every block
	c.maxSupplyByNetwork = { main: MAX_SUPPLY, test: new Decimal("14999999.88"), signet: new Decimal("14999999.88"), regtest: new Decimal(21000000) };
	c.halvingBlockIntervalsByNetwork = { main: HALVING, test: HALVING, signet: HALVING, regtest: 150 };

	const regtestReward = c.blockRewardFunction;
	c.blockRewardFunction = function (blockHeight, chain) {
		if (chain == "regtest") return regtestReward(blockHeight, chain);
		const height = Number(blockHeight);
		if (!Number.isInteger(height) || height < 0) return undefined; // as upstream
		const halvings = Math.floor(height / HALVING);
		if (halvings >= 64) return new Decimal(0);
		// Same integer maths as the node: satoshis >> halvings.
		const sats = BigInt(INITIAL.times(1e8).toFixed(0)) >> BigInt(halvings);
		const reward = new Decimal(sats.toString()).dividedBy(1e8);
		return (chain == "main" && height == 1) ? reward.plus(PREMINE) : reward;
	};

	const genesisFile = path.join(__dirname, "uvc-genesis.json");
	if (fs.existsSync(genesisFile)) {
		const g = JSON.parse(fs.readFileSync(genesisFile, "utf8"));
		c.genesisBlockHashesByNetwork[g.chain] = g.blockhash;
		c.genesisCoinbaseTransactionIdsByNetwork[g.chain] = g.coinbase.txid;
		c.genesisCoinbaseTransactionsByNetwork[g.chain] = g.coinbase;
		c.genesisBlockStatsByNetwork[g.chain] = g.stats;
	}
})();
