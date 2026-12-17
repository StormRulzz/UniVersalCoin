// Copyright (c) 2020 The Bitcoin developers (Bitcoin Cash Node)
// Copyright (c) 2026 The UniVersalCoin developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.
//
// ASERT (aserti3-2d) reference tests ported from Bitcoin Cash Node's
// src/test/pow_tests.cpp (calculate_asert_test), unchanged except for
// supplying BCH mainnet parameters explicitly. Plus UniVersalCoin
// chain-level tests of GetNextWorkRequired.

#include <arith_uint256.h>
#include <chain.h>
#include <chainparams.h>
#include <pow.h>
#include <util/strencodings.h>
#include <test/util/setup_common.h>
#include <tinyformat.h>
#include <validation.h>
#include <consensus/amount.h>
#include <uint256.h>

#include <boost/test/unit_test.hpp>

#include <memory>
#include <vector>

BOOST_FIXTURE_TEST_SUITE(asert_tests, BasicTestingSetup)

std::string StrPrintCalcArgs(const arith_uint256 refTarget,
                             const int64_t targetSpacing,
                             const int64_t timeDiff,
                             const int64_t heightDiff,
                             const arith_uint256 expectedTarget,
                             const uint32_t expectednBits) {
    return strprintf("\n"
                     "ref=         %s\n"
                     "spacing=     %d\n"
                     "timeDiff=    %d\n"
                     "heightDiff=  %d\n"
                     "expTarget=   %s\n"
                     "exp nBits=   0x%08x\n",
                     refTarget.ToString(),
                     targetSpacing,
                     timeDiff,
                     heightDiff,
                     expectedTarget.ToString(),
                     expectednBits);
}


// Tests of the CalculateASERT function.
BOOST_AUTO_TEST_CASE(calculate_asert_test) {
    // Bitcoin Cash mainnet values the reference vectors were generated with.
    struct { int64_t nPowTargetSpacing; } params{600};
    const int64_t nHalfLife = 2 * 24 * 60 * 60;
    const arith_uint256 powLimit = UintToArith256(uint256{"00000000ffffffffffffffffffffffffffffffffffffffffffffffffffffffff"});
    arith_uint256 initialTarget = powLimit >> 4;
    int64_t height = 0;

    // The CalculateASERT function uses the absolute ASERT formulation
    // and adds +1 to the height difference that it receives.
    // The time difference passed to it must factor in the difference
    // to the *parent* of the reference block.
    // We assume the parent is ideally spaced in time before the reference block.
    static const int64_t parent_time_diff = 600;

    // Steady
    arith_uint256 nextTarget = CalculateASERT(initialTarget, params.nPowTargetSpacing, parent_time_diff + 600 /* nTimeDiff */, ++height, powLimit, nHalfLife);
    BOOST_CHECK(nextTarget == initialTarget);

    // A block that arrives in half the expected time
    nextTarget = CalculateASERT(initialTarget, params.nPowTargetSpacing, parent_time_diff + 600 + 300, ++height, powLimit, nHalfLife);
    BOOST_CHECK(nextTarget < initialTarget);

    // A block that makes up for the shortfall of the previous one, restores the target to initial
    arith_uint256 prevTarget = nextTarget;
    nextTarget = CalculateASERT(initialTarget, params.nPowTargetSpacing, parent_time_diff + 600 + 300 + 900, ++height, powLimit, nHalfLife);
    BOOST_CHECK(nextTarget > prevTarget);
    BOOST_CHECK(nextTarget == initialTarget);

    // Two days ahead of schedule should double the target (halve the difficulty)
    prevTarget = nextTarget;
    nextTarget = CalculateASERT(prevTarget, params.nPowTargetSpacing, parent_time_diff + 288*1200, 288, powLimit, nHalfLife);
    BOOST_CHECK(nextTarget == prevTarget * 2);

    // Two days behind schedule should halve the target (double the difficulty)
    prevTarget = nextTarget;
    nextTarget = CalculateASERT(prevTarget, params.nPowTargetSpacing, parent_time_diff + 288*0, 288, powLimit, nHalfLife);
    BOOST_CHECK(nextTarget == prevTarget / 2);
    BOOST_CHECK(nextTarget == initialTarget);

    // Ramp up from initialTarget to PowLimit - should only take 4 doublings...
    uint32_t powLimit_nBits = powLimit.GetCompact();
    uint32_t next_nBits;
    for (size_t k = 0; k < 3; k++) {
        prevTarget = nextTarget;
        nextTarget = CalculateASERT(prevTarget, params.nPowTargetSpacing, parent_time_diff + 288*1200, 288, powLimit, nHalfLife);
        BOOST_CHECK(nextTarget == prevTarget * 2);
        BOOST_CHECK(nextTarget < powLimit);
        next_nBits = nextTarget.GetCompact();
        BOOST_CHECK(next_nBits != powLimit_nBits);
    }

    prevTarget = nextTarget;
    nextTarget = CalculateASERT(prevTarget, params.nPowTargetSpacing, parent_time_diff + 288*1200, 288, powLimit, nHalfLife);
    next_nBits = nextTarget.GetCompact();
    BOOST_CHECK(nextTarget == prevTarget * 2);
    BOOST_CHECK(next_nBits == powLimit_nBits);

    // Fast periods now cannot increase target beyond POW limit, even if we try to overflow nextTarget.
    // prevTarget is a uint256, so 256*2 = 512 days would overflow nextTarget unless CalculateASERT
    // correctly detects this error
    nextTarget = CalculateASERT(prevTarget, params.nPowTargetSpacing, parent_time_diff + 512*144*600, 0, powLimit, nHalfLife);
    next_nBits = nextTarget.GetCompact();
    BOOST_CHECK(next_nBits == powLimit_nBits);

    // We also need to watch for underflows on nextTarget. We need to withstand an extra ~446 days worth of blocks.
    // This should bring down a powLimit target to the a minimum target of 1.
    nextTarget = CalculateASERT(powLimit, params.nPowTargetSpacing, 0, 2*(256-33)*144, powLimit, nHalfLife);
    next_nBits = nextTarget.GetCompact();
    BOOST_CHECK_EQUAL(next_nBits, arith_uint256(1).GetCompact());

    // Define a structure holding parameters to pass to CalculateASERT.
    // We are going to check some expected results  against a vector of
    // possible arguments.
    struct calc_params {
        arith_uint256 refTarget;
        int64_t targetSpacing;
        int64_t timeDiff;
        int64_t heightDiff;
        arith_uint256 expectedTarget;
        uint32_t expectednBits;
    };

    // Define some named input argument values
    const arith_uint256 SINGLE_300_TARGET = UintToArith256(uint256{"00000000ffb1ffffffffffffffffffffffffffffffffffffffffffffffffffff"});
    const arith_uint256 FUNNY_REF_TARGET = UintToArith256(uint256{"000000008000000000000000000fffffffffffffffffffffffffffffffffffff"});

    // Define our expected input and output values.
    // The timeDiff entries exclude the `parent_time_diff` - this is
    // added in the call to CalculateASERT in the test loop.
    const std::vector<calc_params> calculate_args = {

        /* refTarget, targetSpacing, timeDiff, heightDiff, expectedTarget, expectednBits */

        { powLimit, 600, 0, 2*144, powLimit >> 1, 0x1c7fffff },
        { powLimit, 600, 0, 4*144, powLimit >> 2, 0x1c3fffff },
        { powLimit >> 1, 600, 0, 2*144, powLimit >> 2, 0x1c3fffff },
        { powLimit >> 2, 600, 0, 2*144, powLimit >> 3, 0x1c1fffff },
        { powLimit >> 3, 600, 0, 2*144, powLimit >> 4, 0x1c0fffff },
        { powLimit, 600, 0, 2*(256-34)*144, 3, 0x01030000 },
        { powLimit, 600, 0, 2*(256-34)*144 + 119, 3, 0x01030000 },
        { powLimit, 600, 0, 2*(256-34)*144 + 120, 2, 0x01020000 },
        { powLimit, 600, 0, 2*(256-33)*144-1, 2, 0x01020000 },
        { powLimit, 600, 0, 2*(256-33)*144, 1, 0x01010000 },  // 1 bit less since we do not need to shift to 0
        { powLimit, 600, 0, 2*(256-32)*144, 1, 0x01010000 },  // more will not decrease below 1
        { 1, 600, 0, 2*(256-32)*144, 1, 0x01010000 },
        { powLimit, 600, 2*(512-32)*144, 0, powLimit, powLimit_nBits },
        { 1, 600, (512-64)*144*600, 0, powLimit, powLimit_nBits },
        { powLimit, 600, 300, 1, SINGLE_300_TARGET, 0x1d00ffb1 },  // clamps to powLimit
        { FUNNY_REF_TARGET, 600, 600*2*33*144, 0, powLimit, powLimit_nBits }, // confuses any attempt to detect overflow by inspecting result
        { 1, 600, 600*2*256*144, 0, powLimit, powLimit_nBits }, // overflow to exactly 2^256
        { 1, 600, 600*2*224*144 - 1, 0, arith_uint256(arith_uint256(0xffff8) << 204), powLimit_nBits }, // just under powlimit (not clamped) yet over powlimit_nbits
    };

    for (auto& v : calculate_args) {
        nextTarget = CalculateASERT(v.refTarget, v.targetSpacing, parent_time_diff + v.timeDiff, v.heightDiff, powLimit, nHalfLife);
        next_nBits = nextTarget.GetCompact();
        const auto failMsg =
            StrPrintCalcArgs(v.refTarget, v.targetSpacing, parent_time_diff + v.timeDiff, v.heightDiff, v.expectedTarget, v.expectednBits)
            + strprintf("nextTarget=  %s\nnext nBits=  0x%08x\n", nextTarget.ToString(), next_nBits);
        BOOST_CHECK_MESSAGE(nextTarget == v.expectedTarget && next_nBits == v.expectednBits, failMsg);
    }
}


// UniVersalCoin: GetNextWorkRequired drives ASERT from the genesis anchor.
BOOST_AUTO_TEST_CASE(uvc_asert_chain_test)
{
    const auto chainParams = CreateChainParams(*m_node.args, ChainType::MAIN);
    const Consensus::Params& params = chainParams->GetConsensus();
    BOOST_REQUIRE(params.fASERT);
    const arith_uint256 powLimit = UintToArith256(params.powLimit);

    // Build a chain of block indexes starting at a genesis anchor.
    std::vector<std::unique_ptr<CBlockIndex>> blocks;
    auto add = [&](int64_t time, uint32_t bits) {
        auto idx = std::make_unique<CBlockIndex>();
        idx->pprev = blocks.empty() ? nullptr : blocks.back().get();
        idx->nHeight = blocks.empty() ? 0 : idx->pprev->nHeight + 1;
        idx->nTime = time;
        idx->nBits = bits;
        idx->BuildSkip();
        blocks.push_back(std::move(idx));
        return blocks.back().get();
    };
    const arith_uint256 startTarget = powLimit >> 8;
    const uint32_t startBits = startTarget.GetCompact();
    const int64_t t0 = 1'800'000'000;
    CBlockHeader hdr;
    add(t0, startBits); // genesis

    // Block 1 uses the genesis target.
    BOOST_CHECK_EQUAL(GetNextWorkRequired(blocks.back().get(), &hdr, params), startBits);

    // Perfectly on schedule (block h at t0 + spacing*(h+1)): target stays put.
    uint32_t bits = startBits;
    for (int h = 1; h <= 1000; ++h) {
        add(t0 + params.nPowTargetSpacing * (h + 1), bits);
        bits = GetNextWorkRequired(blocks.back().get(), &hdr, params);
        BOOST_CHECK_EQUAL(bits, startBits);
    }

    // One half-life ahead of schedule: target halves (difficulty doubles).
    const int h = blocks.back()->nHeight + 1;
    add(t0 + params.nPowTargetSpacing * (h + 1) - params.nASERTHalfLife, bits);
    arith_uint256 t; t.SetCompact(GetNextWorkRequired(blocks.back().get(), &hdr, params));
    // Headers store the compact (rounded) target, so ASERT works from that value.
    arith_uint256 ref; ref.SetCompact(startBits);
    BOOST_CHECK_EQUAL(t.GetCompact(), arith_uint256(ref >> 1).GetCompact());

    // Far behind schedule: target clamps to powLimit.
    add(t0 + params.nPowTargetSpacing * (h + 2) + 100 * params.nASERTHalfLife, bits);
    BOOST_CHECK_EQUAL(GetNextWorkRequired(blocks.back().get(), &hdr, params), powLimit.GetCompact());

    // ASERT exempts per-block transitions from the 2016-block bounds.
    BOOST_CHECK(PermittedDifficultyTransition(params, 5, startBits, powLimit.GetCompact()));
}

// UniVersalCoin: supply schedule caps at just under 15M UVC.
BOOST_AUTO_TEST_CASE(uvc_subsidy_schedule_test)
{
    const auto chainParams = CreateChainParams(*m_node.args, ChainType::MAIN);
    const Consensus::Params& params = chainParams->GetConsensus();
    BOOST_CHECK_EQUAL(params.nSubsidyHalvingInterval, 1'000'000);
    BOOST_CHECK_EQUAL(GetBlockSubsidy(0, params), 750'000'000);
    BOOST_CHECK_EQUAL(GetBlockSubsidy(999'999, params), 750'000'000);
    BOOST_CHECK_EQUAL(GetBlockSubsidy(1'000'000, params), 375'000'000);
    CAmount total{0};
    for (int halving = 0; halving < 64; ++halving) {
        total += GetBlockSubsidy(halving * params.nSubsidyHalvingInterval, params) * params.nSubsidyHalvingInterval;
    }
    BOOST_CHECK_EQUAL(total, 1'499'999'988'000'000LL); // 14,999,999.88 UVC
    BOOST_CHECK(total <= MAX_MONEY);
}

// UniVersalCoin mainnet premine: 100,000 UVC on top of block 1's subsidy, paid to
// the fixed time-locked P2WSH script. Total issuance stays within MAX_MONEY.
BOOST_AUTO_TEST_CASE(uvc_premine_params_test)
{
    const auto chainParams = CreateChainParams(*m_node.args, ChainType::MAIN);
    const Consensus::Params& params = chainParams->GetConsensus();
    BOOST_CHECK_EQUAL(params.nPremineHeight, 1);
    BOOST_CHECK_EQUAL(params.nPremineAmount, 100'000 * COIN);
    BOOST_CHECK_EQUAL(HexStr(params.premineScript), "002062590f93d0dd58e0d8946d362fd6d0c8de06345f4bfcc3020e49700cf575e40a");
    BOOST_CHECK_EQUAL(GetBlockSubsidy(1, params), 100'000 * COIN + 750'000'000);
    BOOST_CHECK_EQUAL(GetBlockSubsidy(2, params), 750'000'000);
    CAmount total{0};
    for (int halving = 0; halving < 64; ++halving) {
        total += GetBlockSubsidy(halving * params.nSubsidyHalvingInterval + 2, params) * params.nSubsidyHalvingInterval;
    }
    total += params.nPremineAmount;
    BOOST_CHECK_EQUAL(total, 1'509'999'988'000'000LL); // 15,099,999.88 UVC
    BOOST_CHECK(total <= MAX_MONEY);
    // The other networks have no premine.
    for (const auto chain : {ChainType::TESTNET, ChainType::REGTEST}) {
        BOOST_CHECK_EQUAL(CreateChainParams(*m_node.args, chain)->GetConsensus().nPremineAmount, 0);
    }
}

// UniVersalCoin: ASERT at the testnet's higher powLimit (< 2^236), checking the
// relaxed overflow bound (powLimit < 2^239) behaves exactly.
BOOST_AUTO_TEST_CASE(uvc_asert_high_powlimit_test)
{
    const arith_uint256 powLimit = UintToArith256(uint256{"00000fffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"});
    const int64_t spacing = 120, halfLife = 12 * 60 * 60;
    arith_uint256 ref; ref.SetCompact(0x1e0fffff); // == powLimit rounded
    // On schedule: unchanged.
    BOOST_CHECK(CalculateASERT(ref, spacing, spacing * 101, 100, powLimit, halfLife) == ref);
    // One half-life ahead: exactly half.
    BOOST_CHECK(CalculateASERT(ref, spacing, spacing * 101 - halfLife, 100, powLimit, halfLife) == (ref >> 1));
    // Ten half-lives ahead: exactly 1/1024.
    BOOST_CHECK(CalculateASERT(ref, spacing, spacing * 101 - 10 * halfLife, 100, powLimit, halfLife) == (ref >> 10));
    // Behind schedule at the limit: clamps to powLimit, never overflows.
    BOOST_CHECK(CalculateASERT(ref, spacing, spacing * 101 + halfLife, 100, powLimit, halfLife) == powLimit);
    BOOST_CHECK(CalculateASERT(ref, spacing, spacing * 101 + 300 * halfLife, 100, powLimit, halfLife) == powLimit);
    // Fractional exponents on a max-size target: result stays within (ref/2, powLimit].
    for (int64_t ahead = 1; ahead < halfLife; ahead += 977) {
        const arith_uint256 t = CalculateASERT(ref, spacing, spacing * 101 - ahead, 100, powLimit, halfLife);
        BOOST_CHECK(t < ref && t > (ref >> 1));
    }
    // Largest possible reference target with the largest fractional factor: no overflow.
    const arith_uint256 t = CalculateASERT(powLimit, spacing, spacing * 101 + halfLife - 1, 100, powLimit, halfLife);
    BOOST_CHECK(t == powLimit);
}

// UniVersalCoin: an optional launch difficulty (nASERTAnchorBits) replaces the
// genesis target as ASERT's reference; 0 keeps the genesis target.
BOOST_AUTO_TEST_CASE(uvc_asert_anchor_bits_test)
{
    const auto chainParams = CreateChainParams(*m_node.args, ChainType::MAIN);
    BOOST_CHECK_EQUAL(chainParams->GetConsensus().nASERTAnchorBits, 0U); // unset until launch is decided
    Consensus::Params params{chainParams->GetConsensus()};
    const arith_uint256 powLimit = UintToArith256(params.powLimit);

    CBlockIndex genesis;
    genesis.nHeight = 0;
    genesis.nTime = 1'800'000'000;
    genesis.nBits = powLimit.GetCompact();

    // Launch difficulty 2^20 times the minimum.
    const uint32_t launch_bits{arith_uint256(powLimit >> 20).GetCompact()};
    params.nASERTAnchorBits = launch_bits;
    arith_uint256 ref;
    ref.SetCompact(launch_bits);

    // Block 1 uses the launch difficulty, not the genesis one.
    BOOST_CHECK_EQUAL(GetNextASERTWorkRequired(params, 0, genesis.GetBlockTime(), genesis), launch_bits);
    // On schedule it stays there.
    BOOST_CHECK_EQUAL(GetNextASERTWorkRequired(params, 500, genesis.GetBlockTime() + params.nPowTargetSpacing * 501, genesis), launch_bits);
    // One half-life behind schedule: half the difficulty (twice the target).
    BOOST_CHECK_EQUAL(GetNextASERTWorkRequired(params, 500, genesis.GetBlockTime() + params.nPowTargetSpacing * 501 + params.nASERTHalfLife, genesis),
                      arith_uint256(ref << 1).GetCompact());
    // Header sync follows the same rule.
    BOOST_CHECK(PermittedASERTTransition(params, 0, genesis.GetBlockTime(), genesis, launch_bits));
    BOOST_CHECK(!PermittedASERTTransition(params, 0, genesis.GetBlockTime(), genesis, genesis.nBits));

    // Unset: genesis target as before.
    params.nASERTAnchorBits = 0;
    BOOST_CHECK_EQUAL(GetNextASERTWorkRequired(params, 0, genesis.GetBlockTime(), genesis), genesis.nBits);
}

BOOST_AUTO_TEST_SUITE_END()
