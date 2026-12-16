// Copyright (c) 2026 The UniVersalCoin developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.
//
// Headers pre-sync on an ASERT chain must check each header's difficulty
// exactly (PermittedASERTTransition), instead of accepting any value.

#include <arith_uint256.h>
#include <chain.h>
#include <chainparams.h>
#include <headerssync.h>
#include <pow.h>
#include <primitives/block.h>
#include <test/util/setup_common.h>
#include <validation.h>

#include <boost/test/unit_test.hpp>

#include <vector>

namespace {

/** Header chain on top of genesis whose nBits follow ASERT exactly.
 *  Timestamps wander ahead of and behind schedule so the target moves. */
std::vector<CBlockHeader> MakeAsertChain(const Consensus::Params& params, const CBlockIndex& genesis, int count)
{
    std::vector<CBlockHeader> headers;
    uint256 prev_hash{genesis.GetBlockHash()};
    int64_t prev_time{genesis.GetBlockTime()};
    for (int h = 1; h <= count; ++h) {
        CBlockHeader header;
        header.nVersion = genesis.nVersion;
        header.hashPrevBlock = prev_hash;
        header.hashMerkleRoot = uint256::ONE;
        // Alternate fast and slow stretches of blocks.
        const int64_t step{(h / 50) % 2 == 0 ? params.nPowTargetSpacing / 4 : params.nPowTargetSpacing * 3};
        header.nTime = prev_time + step;
        header.nBits = GetNextASERTWorkRequired(params, h - 1, prev_time, genesis);
        header.nNonce = h;
        headers.push_back(header);
        prev_hash = header.GetHash();
        prev_time = header.nTime;
    }
    return headers;
}

arith_uint256 ChainWork(const CBlockIndex& genesis, const std::vector<CBlockHeader>& headers)
{
    arith_uint256 work{genesis.nChainWork};
    for (const auto& h : headers) work += GetBlockProof(h);
    return work;
}

/** Re-link headers after `from` so a changed header stays a continuous chain. */
void Relink(std::vector<CBlockHeader>& headers, size_t from)
{
    for (size_t i = from + 1; i < headers.size(); ++i) headers[i].hashPrevBlock = headers[i - 1].GetHash();
}

} // namespace

BOOST_FIXTURE_TEST_SUITE(uvc_headerssync_tests, TestingSetup)

BOOST_AUTO_TEST_CASE(asert_presync_checks_difficulty_exactly)
{
    const Consensus::Params& params{Params().GetConsensus()};
    BOOST_REQUIRE(params.fASERT);
    const CBlockIndex& genesis{*WITH_LOCK(::cs_main, return m_node.chainman->ActiveChain().Genesis())};
    const HeadersSyncParams sync_params{Params().HeadersSync()};

    const auto good{MakeAsertChain(params, genesis, 2000)};

    // The target really moves along this chain, both ways.
    bool harder{false}, easier{false};
    for (size_t i = 1; i < good.size(); ++i) {
        harder |= good.at(i).nBits < good.at(i - 1).nBits;
        easier |= good.at(i).nBits > good.at(i - 1).nBits;
    }
    BOOST_CHECK(harder && easier);

    // 1. Correct chain, too little work to finish: presync accepts it and asks for more.
    {
        HeadersSyncState hss{/*id=*/0, params, sync_params, genesis, /*minimum_required_work=*/ChainWork(genesis, good) * 2};
        const auto result{hss.ProcessNextHeaders(good, /*full_headers_message=*/true)};
        BOOST_CHECK(result.success);
        BOOST_CHECK(result.request_more);
        BOOST_CHECK(hss.GetState() == HeadersSyncState::State::PRESYNC);
    }

    // 2. One header with a slightly wrong difficulty, easier or harder: presync aborts.
    for (const int delta : {+1, -1}) {
        auto bad{good};
        const size_t at{1234};
        bad.at(at).nBits += delta; // smallest possible change to the compact target
        Relink(bad, at);
        HeadersSyncState hss{/*id=*/0, params, sync_params, genesis, /*minimum_required_work=*/ChainWork(genesis, good) * 2};
        const auto result{hss.ProcessNextHeaders(bad, /*full_headers_message=*/true)};
        BOOST_CHECK(!result.success);
        BOOST_CHECK(hss.GetState() == HeadersSyncState::State::FINAL);
    }

    // 3. Correct chain with exactly enough work: presync then redownload both pass,
    //    and every header comes back validated.
    {
        HeadersSyncState hss{/*id=*/0, params, sync_params, genesis, /*minimum_required_work=*/ChainWork(genesis, good)};
        auto result{hss.ProcessNextHeaders(good, /*full_headers_message=*/true)};
        BOOST_CHECK(result.success);
        BOOST_CHECK(hss.GetState() == HeadersSyncState::State::REDOWNLOAD);
        result = hss.ProcessNextHeaders(good, /*full_headers_message=*/false);
        BOOST_CHECK(result.success);
        BOOST_CHECK_EQUAL(result.pow_validated_headers.size(), good.size());
    }
}

BOOST_AUTO_TEST_CASE(asert_header_check_matches_block_validation)
{
    // The header-sync check and block validation use the same computation.
    const Consensus::Params& params{Params().GetConsensus()};
    const CBlockIndex& genesis{*WITH_LOCK(::cs_main, return m_node.chainman->ActiveChain().Genesis())};
    const auto headers{MakeAsertChain(params, genesis, 500)};

    std::vector<std::unique_ptr<CBlockIndex>> index;
    const CBlockIndex* prev{&genesis};
    for (const auto& h : headers) {
        auto idx{std::make_unique<CBlockIndex>(h)};
        idx->pprev = const_cast<CBlockIndex*>(prev);
        idx->nHeight = prev->nHeight + 1;
        idx->BuildSkip();
        BOOST_CHECK_EQUAL(GetNextWorkRequired(prev, &h, params), h.nBits);
        BOOST_CHECK(PermittedASERTTransition(params, prev->nHeight, prev->GetBlockTime(), genesis, h.nBits));
        BOOST_CHECK(!PermittedASERTTransition(params, prev->nHeight, prev->GetBlockTime(), genesis, h.nBits + 1));
        prev = idx.get();
        index.push_back(std::move(idx));
    }
}

BOOST_AUTO_TEST_SUITE_END()
