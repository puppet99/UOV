// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file ov.c
/// @brief The standard implementations for functions in ov.h
///
#include "params.h"

#include "uov_keypair.h"

#include "uov.h"

#include "blas.h"

#include "uov_blas.h"

#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#include "utils_prng.h"
#include "utils_hash.h"
#include "utils_malloc.h"
#include "parallel_matrix_op_cuda.h"


#define MAX_ATTEMPT_VINEGAR  256

/////////////////////////////

int ov_sign( uint8_t *signature, const sk_t *sk, const uint8_t *message, size_t mlen ) {
    // clock_t start, end;
    // double time_ms;

    // allocate temporary storage.
    uint8_t mat_l1[_O * _O_BYTE];
    uint8_t salt[_SALT_BYTE];
    randombytes( salt, _SALT_BYTE );

    uint8_t vinegar[_V_BYTE];
    uint8_t r_l1_F1[_O_BYTE];
    uint8_t y[_PUB_N_BYTE];
    uint8_t x_o1[_O_BYTE];

    hash_ctx h_m_salt_secret;
    hash_ctx h_vinegar_copy;

    // The computation:  H(M||salt)  -->   y  --C-map-->   x   --T-->   w
    hash_init  (&h_m_salt_secret);
    hash_update(&h_m_salt_secret, message, mlen);
    hash_update(&h_m_salt_secret, salt, _SALT_BYTE);
    hash_ctx_copy(&h_vinegar_copy, &h_m_salt_secret);
    hash_final_digest( y, _PUB_M_BYTE, &h_m_salt_secret);    // H(M||salt)

    hash_update(&h_vinegar_copy, sk->sk_seed, LEN_SKSEED );   // H(M||salt||sk_seed ...

    
    unsigned n_attempt = 0;
    while ( MAX_ATTEMPT_VINEGAR > n_attempt ) {
        uint8_t ctr = n_attempt & 0xff;                    // counter for generating vinegar
        n_attempt++;
        hash_ctx h_vinegar;
        hash_ctx_copy(&h_vinegar, &h_vinegar_copy);
        hash_update(&h_vinegar, &ctr, 1 );                  // H(M||salt||sk_seed||ctr ...
        hash_final_digest( vinegar, _V_BYTE, &h_vinegar);   // H(M||salt||sk_seed||ctr)


        // start = clock();
        // generate linear system:
        // matrix

        gfmat_prod( mat_l1, sk->S, _O * _O_BYTE, _V, vinegar );

        // gf256mat_prod_gpu( mat_l1, sk->S, _O * _O_BYTE, _V, vinegar );

        // end = clock();
        // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
        // printf("第二部分耗时: %lf \n", time_ms);

        // constant
        // Given vinegars, evaluate P1 with the vinegars
        // start = clock();

        batch_quad_trimat_eval( r_l1_F1, sk->P1, vinegar, _V, _O_BYTE );

        // end = clock();
        // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
        // printf("CPU--quad耗时: %lf \n", time_ms);


        // start = clock();
        // batch_quad_trimat_eval_gf256_gpu( r_l1_F1, sk->P1, vinegar, _V, _O_BYTE );
        // end = clock();
        // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
        // printf("GPU--quad耗时: %lf \n", time_ms);
        
        

        gf256v_add( r_l1_F1, y, _O_BYTE );      // substract the contribution from vinegar variables
        // solve linear system:
        unsigned l1_succ = gf256mat_gaussian_elim(mat_l1, r_l1_F1, _O); //高斯消元
        if ( !l1_succ ) {
            continue;
        }
        gf256mat_back_substitute(r_l1_F1, mat_l1, _O); //回代算法
        memcpy( x_o1, r_l1_F1, _O_BYTE );
        break;
    }

    hash_final_digest( NULL, 0, &h_vinegar_copy);   // free
    if ( MAX_ATTEMPT_VINEGAR <= n_attempt ) {
        return -1;
    }

    

    //  w = T^-1 * xgaile
    uint8_t *w = signature;    // [_PUB_N_BYTE];
    // identity part of T.
    memcpy( w, vinegar, _V_BYTE );
    memcpy( w + _V_BYTE, x_o1, _O_BYTE );

    // Computing the O part of T.
    gfmat_prod(y, sk->O, _V_BYTE, _O, x_o1 );
    // gf256mat_prod_gpu(y, sk->O, _V_BYTE, _O, x_o1 );
    gf256v_add(w, y, _V_BYTE );

    // return: signature <- w || salt.
    memcpy( signature + _PUB_N_BYTE, salt, _SALT_BYTE );


    return 0;
}


static int _ov_verify( const uint8_t *message, size_t mlen, const uint8_t *salt, const unsigned char *digest_ck ) {

    unsigned char correct[_PUB_M_BYTE];
    hash_ctx hctx;
    hash_init(&hctx);
    hash_update(&hctx, message, mlen);
    hash_update(&hctx, salt, _SALT_BYTE);
    hash_final_digest(correct, _PUB_M_BYTE, &hctx);  // H( message || salt )

    // check consistency.
    unsigned char cc = 0;
    for (unsigned i = 0; i < _PUB_M_BYTE; i++) {
        cc |= (digest_ck[i] ^ correct[i]);
    }

    return (0 == cc) ? 0 : -1;
}

int ov_verify( const uint8_t *message, size_t mlen, const uint8_t *signature, const pk_t *pk ) {
    unsigned char digest_ck[_PUB_M_BYTE];
    ov_publicmap( digest_ck, pk->pk, signature );

    return _ov_verify( message, mlen, signature + _PUB_N_BYTE, digest_ck );
}