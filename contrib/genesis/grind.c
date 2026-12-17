// UniVersalCoin genesis nonce grinder (SHA-256d with midstate).
//   grind <76-byte header hex> <target hex, 64 chars, big-endian> [start nonce]
// Prints "time=<t> nonce=<n> hash=<hash>" for the first header whose hash is
// <= target. When the nonce space runs out it adds 1 to the header time.
#include <openssl/sha.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int hexbytes(const char* s, unsigned char* out, int n) {
    if ((int)strlen(s) != 2 * n) return 0;
    for (int i = 0; i < n; i++) if (sscanf(s + 2 * i, "%2hhx", &out[i]) != 1) return 0;
    return 1;
}

int main(int argc, char** argv) {
    unsigned char h[80], target[32];
    if (argc < 3 || !hexbytes(argv[1], h, 76) || !hexbytes(argv[2], target, 32)) {
        fprintf(stderr, "usage: grind <76-byte header hex> <64-char target hex> [start nonce]\n");
        return 2;
    }
    uint64_t start = argc > 3 ? strtoull(argv[3], NULL, 10) : 0;
    for (;;) {
        SHA256_CTX mid; SHA256_Init(&mid); SHA256_Update(&mid, h, 64);
        for (uint64_t n = start; n <= 0xffffffffULL; n++) {
            uint32_t nonce = (uint32_t)n; memcpy(h + 76, &nonce, 4);
            SHA256_CTX c = mid; unsigned char d1[32], d2[32];
            SHA256_Update(&c, h + 64, 16); SHA256_Final(d1, &c); SHA256(d1, 32, d2);
            // hash is little-endian; compare from its most significant byte
            int cmp = 0;
            for (int i = 0; i < 32 && cmp == 0; i++) cmp = (int)d2[31 - i] - (int)target[i];
            if (cmp <= 0) {
                uint32_t t; memcpy(&t, h + 68, 4);
                printf("time=%u nonce=%u hash=", t, nonce);
                for (int i = 31; i >= 0; i--) printf("%02x", d2[i]);
                printf("\n");
                return 0;
            }
        }
        start = 0;
        uint32_t t; memcpy(&t, h + 68, 4); t++; memcpy(h + 68, &t, 4);
    }
}
