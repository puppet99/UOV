#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "api.h"
#include "gf256_table.h"
#include "test.h"


#define TEST_GENKEY 100
#define TEST_RUN 1000


// uint64_t rec_keygen[TEST_GENKEY];
// uint64_t rec_sign[TEST_RUN];
// uint64_t rec_open[TEST_RUN];
// uint64_t rec_verify[TEST_RUN];

int main(void) {
    clock_t start , end;
    
    double keygen_time_ms[TEST_GENKEY];
    double sign_time_ms[TEST_RUN];
    double verify_time_ms[TEST_RUN];

    init_gf256_mul_table();

    printf("| %s | \n", CRYPTO_ALGNAME );

    unsigned char sm[256 + CRYPTO_BYTES];
    unsigned char m[256];
    for (unsigned i = 0; i < 256; i++) {
        m[i] = i;
    }
    unsigned long long mlen = 256;
    unsigned long long smlen;

    unsigned char *pk = (unsigned char *)malloc( CRYPTO_PUBLICKEYBYTES );
    unsigned char *sk = (unsigned char *)malloc( CRYPTO_SECRETKEYBYTES );

    for (unsigned i = 0; i < TEST_GENKEY; i++) {
        int r;
        start = clock();
        r = crypto_sign_keypair( pk, sk);
        end = clock();
        keygen_time_ms[i] = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
        if ( 0 != r ) {
            printf("generating key return %d.\n", r);
            return -1;
        }
    }

    

    double sum = 0;
    for(unsigned i = 0; i < TEST_GENKEY; i++)
        sum += keygen_time_ms[i];
    double ave = sum / TEST_GENKEY;
    printf("密钥生成 %d 次平均耗时 %lf ms\n", TEST_GENKEY, ave);

    for (unsigned i = 0; i < TEST_RUN; i++) {
        for (unsigned j = 3; j < 256; j++) {
            m[j] = (i * j) & 0xff;
        }
        int r1, r2, r3;
        start = clock();
        r1 = crypto_sign( sm, &smlen, m, mlen, sk );
        end = clock();
        sign_time_ms[i] = (double)(end - start) * 1000 / CLOCKS_PER_SEC;

        r2 = crypto_sign_open( m, &mlen, sm, smlen, pk );

        start = clock();
        r3 = crypto_sign_verify( sm + mlen, OV_SIGNATUREBYTES, m, mlen, pk);
        end = clock();
        verify_time_ms[i] = (double)(end - start) * 1000 / CLOCKS_PER_SEC;

        if ( 0 != r1 ) {
            printf("crypto_sign() return %d.\n", r1);
            return -1;
        }
        // if ( 0 != r2 ) {
        //     printf("crypto_sign_open() return %d.\n", r2);
        //     return -1;
        // }
        if ( 0 != r3 ) {
            printf("crypto_sign_verify() return %d.\n", r2);
            return -1;
        }
    }
    sum = 0;
    for(unsigned i = 0; i < TEST_RUN; i++)
        sum += sign_time_ms[i];
    ave = sum / TEST_RUN;
    printf("签名 %d 次平均耗时 %lf ms\n", TEST_RUN, ave);

    sum = 0;
    for(unsigned i = 0; i < TEST_RUN; i++)
        sum += verify_time_ms[i];
    ave = sum / TEST_RUN;
    printf("验签 %d 次平均耗时 %lf ms\n", TEST_RUN, ave);


    free( pk );
    free( sk );

    return 0;
}

