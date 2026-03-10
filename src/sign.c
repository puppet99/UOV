// SPDX-License-Identifier: CC0 OR Apache-2.0
///  @file  sign.c
///  @brief the implementations for functions in api.h
///
///
#include <stdlib.h>
#include <string.h>

#include "params.h"
#include "uov_keypair.h"
#include "uov.h"
#include "parallel_matrix_op_cuda.h"

#include "api.h"

#include "utils_prng.h"

#define batch 10

int crypto_sign_keypair(unsigned char *pk, unsigned char *sk) {
    // unsigned char sk_seed[LEN_SKSEED]; //LEN_SKSEED=32
    // randombytes( sk_seed, LEN_SKSEED );

    unsigned char sk_seed[LEN_SKSEED] = {
      0x5f, 0x8a, 0x34, 0xde, 0x19, 0x70, 0xcb, 0x92, 
      0xa1, 0x4d, 0x06, 0xe7, 0x28, 0x73, 0x9f, 0xbd,
      0xc4, 0x50, 0x2b, 0x67, 0xfe, 0x83, 0x1c, 0x39, 
      0xb6, 0xaa, 0x45, 0xf0, 0x7d, 0x12, 0xce, 0x97
    };

    int r = generate_keypair( (pk_t *) pk, (sk_t *) sk, sk_seed , batch );

    return r;
}

int crypto_sign_signature(unsigned char *sig, unsigned long long *siglen, const unsigned char *m, unsigned long long mlen, const unsigned char *sk)
{
    int r = -1;
     
    r = ov_sign( sig, (const sk_t *)sk, m, mlen );
    siglen[0] = OV_SIGNATUREBYTES;

    return r;
}




int crypto_sign(unsigned char *sm, unsigned long long *smlen, const unsigned char *m, unsigned long long mlen, const unsigned char *sk)
{
    int r = crypto_sign_signature(sm + mlen, smlen, m, mlen, sk);

    memmove( sm, m, mlen );
    smlen[0] = mlen + OV_SIGNATUREBYTES;

    return r;
}




int crypto_sign_verify(const unsigned char *sig, unsigned long long siglen, const unsigned char *m, unsigned long long mlen, const unsigned char *pk)
{
    int r;
    if ( OV_SIGNATUREBYTES != siglen ) {
        return -1;
    }

    r = ov_verify( m, mlen, sig, (const pk_t *)pk );

    return r;
}

int crypto_sign_open(unsigned char *m, unsigned long long *mlen, const unsigned char *sm, unsigned long long smlen, const unsigned char *pk)
{
    unsigned i;
    if ( OV_SIGNATUREBYTES > smlen ) {
        goto badsig;
    }

    *mlen = smlen - OV_SIGNATUREBYTES;
    if(crypto_sign_verify(sm + *mlen, OV_SIGNATUREBYTES, sm, *mlen, pk)) {
      goto badsig;
    } else {
      /* All good, copy msg, return 0 */
      for(i = 0; i < *mlen; ++i)
        m[i] = sm[i];
      return 0;
    }

badsig:
    /* Signature verification failed */
    *mlen = 0;
    // NOTE: This is not a mistake
    // The NIST API requires the message buffer to be at least smlen bytes
    for(i = 0; i < smlen; ++i) {
      m[i] = 0;
    }

    return -1;
}

