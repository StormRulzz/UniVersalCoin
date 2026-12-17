// Multi-threaded SHA-256d nonce search for the UniVersalCoin CPU miner.
//   auxgrind <80-byte parent header hex> <64-char target hex, big-endian> <threads> <first nonce> <count>
// Prints "found <nonce>" or "none", then "hashes <n>". Exit code 0 either way.
#define _GNU_SOURCE
#include <openssl/sha.h>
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

static void* work(void* arg) {
    long id = (long)arg;
    unsigned char h[80]; memcpy(h, header, 80);
    SHA256_CTX mid; SHA256_Init(&mid); SHA256_Update(&mid, h, 64);
    uint64_t per = count / nthreads, lo = first + id * per, hi = (id == nthreads - 1) ? first + count : lo + per;
    uint64_t done = 0;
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
