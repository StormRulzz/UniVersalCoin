// Multi-threaded SHA-256d nonce search for the UniVersalCoin CPU miner.
//   auxgrind <80-byte parent header hex> <64-char target hex, big-endian> <threads> <first nonce> <count>
// Prints "found <nonce>" or "none", then "hashes <n>". Exit code 0 either way.
#define _GNU_SOURCE
#include <openssl/sha.h>
#ifdef __AVX2__
#include <immintrin.h>
#endif
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned char header[80], target[32];
static uint64_t first, count;
static int nthreads, fast_reject;
static atomic_int found_flag;
static atomic_uint_fast64_t found_nonce, total;

static int hexbytes(const char* s, unsigned char* out, int n) {
    if ((int)strlen(s) != 2 * n) return 0;
    for (int i = 0; i < n; i++) if (sscanf(s + 2 * i, "%2hhx", &out[i]) != 1) return 0;
    return 1;
}


#ifdef __AVX2__
// 8-way SHA-256 with AVX2: eight nonces per pass on each thread.
static const uint32_t K[64] = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
static const uint32_t IV[8] = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
#define V __m256i
#define ADD(a,b) _mm256_add_epi32(a,b)
#define XOR(a,b) _mm256_xor_si256(a,b)
#define AND(a,b) _mm256_and_si256(a,b)
#define ROR(x,n) _mm256_or_si256(_mm256_srli_epi32(x,n), _mm256_slli_epi32(x,32-(n)))
#define BS0(x) XOR(XOR(ROR(x,2),ROR(x,13)),ROR(x,22))
#define BS1(x) XOR(XOR(ROR(x,6),ROR(x,11)),ROR(x,25))
#define SS0(x) XOR(XOR(ROR(x,7),ROR(x,18)),_mm256_srli_epi32(x,3))
#define SS1(x) XOR(XOR(ROR(x,17),ROR(x,19)),_mm256_srli_epi32(x,10))
#define CH(e,f,g) XOR(AND(e,f),_mm256_andnot_si256(e,g))
#define MAJ(a,b,c) _mm256_or_si256(AND(a,b),AND(c,_mm256_or_si256(a,b)))

static inline void compress8(V s[8], V w[16]) {
    V a=s[0],b=s[1],c=s[2],d=s[3],e=s[4],f=s[5],g=s[6],h=s[7];
    for (int i = 0; i < 64; i++) {
        V wi;
        if (i < 16) wi = w[i];
        else { wi = ADD(ADD(SS1(w[(i-2)&15]), w[(i-7)&15]), ADD(SS0(w[(i-15)&15]), w[i&15])); w[i&15] = wi; }
        V t1 = ADD(ADD(ADD(h, BS1(e)), ADD(CH(e,f,g), _mm256_set1_epi32((int)K[i]))), wi);
        V t2 = ADD(BS0(a), MAJ(a,b,c));
        h=g; g=f; f=e; e=ADD(d,t1); d=c; c=b; b=a; a=ADD(t1,t2);
    }
    s[0]=ADD(s[0],a); s[1]=ADD(s[1],b); s[2]=ADD(s[2],c); s[3]=ADD(s[3],d);
    s[4]=ADD(s[4],e); s[5]=ADD(s[5],f); s[6]=ADD(s[6],g); s[7]=ADD(s[7],h);
}

static inline uint32_t be32(const unsigned char* p) { return (uint32_t)p[0]<<24 | (uint32_t)p[1]<<16 | (uint32_t)p[2]<<8 | p[3]; }

// Check one nonce exactly with OpenSSL (used to confirm AVX2 candidates).
static int check_exact(const unsigned char* hdr, uint32_t nonce) {
    unsigned char h[80], d1[32], d2[32]; memcpy(h, hdr, 80); memcpy(h + 76, &nonce, 4);
    SHA256(h, 80, d1); SHA256(d1, 32, d2);
    int cmp = 0;
    for (int i = 0; i < 32 && cmp == 0; i++) cmp = (int)d2[31 - i] - (int)target[i];
    return cmp <= 0;
}

// Scan [lo, hi) eight nonces at a time. Returns 1 and sets *out when found.
static int scan_avx2(const unsigned char* hdr, uint64_t lo, uint64_t hi, uint64_t* done, uint32_t* out) {
    SHA256_CTX mid; SHA256_Init(&mid); SHA256_Update(&mid, hdr, 64);   // midstate of the first 64 bytes
    V ms[8]; for (int i = 0; i < 8; i++) ms[i] = _mm256_set1_epi32((int)mid.h[i]);
    V w1c0 = _mm256_set1_epi32((int)be32(hdr + 64)), w1c1 = _mm256_set1_epi32((int)be32(hdr + 68)),
      w1c2 = _mm256_set1_epi32((int)be32(hdr + 72));
    const uint32_t ttop = be32(target);     // most significant 32 bits of the target
    const V lane = _mm256_setr_epi32(0,1,2,3,4,5,6,7);
    uint64_t n = lo;
    for (; n + 8 <= hi; n += 8) {
        if (((n - lo) & 0xffff) == 0 && atomic_load(&found_flag)) break;
        V nv = ADD(_mm256_set1_epi32((int)(uint32_t)n), lane);
        // header bytes 76..79 hold the nonce little-endian; as a big-endian word that is bswap(nonce)
        V nbe = _mm256_shuffle_epi8(nv, _mm256_setr_epi8(3,2,1,0,7,6,5,4,11,10,9,8,15,14,13,12,3,2,1,0,7,6,5,4,11,10,9,8,15,14,13,12));
        V s1[8]; for (int i = 0; i < 8; i++) s1[i] = ms[i];
        V w[16] = {w1c0, w1c1, w1c2, nbe, _mm256_set1_epi32((int)0x80000000)};
        for (int i = 5; i < 15; i++) w[i] = _mm256_setzero_si256();
        w[15] = _mm256_set1_epi32(640);
        compress8(s1, w);
        V s2[8]; for (int i = 0; i < 8; i++) s2[i] = _mm256_set1_epi32((int)IV[i]);
        V w2[16]; for (int i = 0; i < 8; i++) w2[i] = s1[i];
        w2[8] = _mm256_set1_epi32((int)0x80000000);
        for (int i = 9; i < 15; i++) w2[i] = _mm256_setzero_si256();
        w2[15] = _mm256_set1_epi32(256);
        compress8(s2, w2);
        // hash as a little-endian number: its top 32 bits are bswap(H7)
        uint32_t h7[8]; _mm256_storeu_si256((V*)h7, s2[7]);
        for (int k = 0; k < 8; k++) {
            if (__builtin_bswap32(h7[k]) <= ttop && check_exact(hdr, (uint32_t)(n + k))) {
                *done += (uint64_t)(n + k - lo) + 1 - (*done);
                *out = (uint32_t)(n + k); return 1;
            }
        }
    }
    *done = n - lo;
    for (; n < hi; n++) { (*done)++; if (check_exact(hdr, (uint32_t)n)) { *out = (uint32_t)n; return 1; } }
    return 0;
}
#endif

static void* work(void* arg) {
    long id = (long)arg;
    unsigned char h[80]; memcpy(h, header, 80);
    SHA256_CTX mid; SHA256_Init(&mid); SHA256_Update(&mid, h, 64);
    uint64_t per = count / nthreads, lo = first + id * per, hi = (id == nthreads - 1) ? first + count : lo + per;
    uint64_t done = 0;
#ifdef __AVX2__
    {
        uint32_t nonce;
        if (scan_avx2(header, lo, hi, &done, &nonce)) {
            int expected = 0;
            if (atomic_compare_exchange_strong(&found_flag, &expected, 1)) atomic_store(&found_nonce, nonce);
        }
        atomic_fetch_add(&total, done);
        return NULL;
    }
#endif
    for (uint64_t n = lo; n < hi; n++) {
        if ((done & 0xffff) == 0 && atomic_load(&found_flag)) break;
        uint32_t nonce = (uint32_t)n; memcpy(h + 76, &nonce, 4);
        SHA256_CTX c = mid; unsigned char d1[32], d2[32];
        SHA256_Update(&c, h + 64, 16); SHA256_Final(d1, &c); SHA256(d1, 32, d2);
        done++;
        if (fast_reject && d2[31] != 0) continue;  // most hashes fail on the top byte
        int cmp = 0;
        for (int i = 0; i < 32 && cmp == 0; i++) cmp = (int)d2[31 - i] - (int)target[i];
        if (cmp <= 0) {
            int expected = 0;
            if (atomic_compare_exchange_strong(&found_flag, &expected, 1)) atomic_store(&found_nonce, nonce);
            break;
        }
    }
    atomic_fetch_add(&total, done);
    return NULL;
}

int main(int argc, char** argv) {
    if (argc != 6 || !hexbytes(argv[1], header, 80) || !hexbytes(argv[2], target, 32)) {
        fprintf(stderr, "usage: auxgrind <header80 hex> <target hex> <threads> <first nonce> <count>\n");
        return 2;
    }
    nthreads = atoi(argv[3]); first = strtoull(argv[4], NULL, 10); count = strtoull(argv[5], NULL, 10);
    if (nthreads < 1 || nthreads > 256 || first + count > 0x100000000ULL || count < (uint64_t)nthreads) {
        fprintf(stderr, "bad threads/range\n"); return 2;
    }
    fast_reject = (target[0] == 0);
    pthread_t t[256];
    for (long i = 0; i < nthreads; i++) pthread_create(&t[i], NULL, work, (void*)i);
    for (int i = 0; i < nthreads; i++) pthread_join(t[i], NULL);
    if (atomic_load(&found_flag)) printf("found %llu\n", (unsigned long long)atomic_load(&found_nonce));
    else printf("none\n");
    printf("hashes %llu\n", (unsigned long long)atomic_load(&total));
    return 0;
}
