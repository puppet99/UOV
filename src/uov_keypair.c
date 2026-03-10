#include "uov_keypair.h"
#include "uov.h"
#include "uov_keypair_computation.h"

#include "blas_matrix.h"
#include "test/test.h"

#include "utils_hash.h"
#include "utils/utils_prng.h"
#include "utils_malloc.h"

#include <stdlib.h>
#include <stdint.h>
#include <string.h>



// int generate_keypair( pk_t *rpk, sk_t *sk, const unsigned char *sk_seed ) {
//     memcpy( sk->sk_seed, sk_seed, LEN_SKSEED );

//     // pk_seed || O
//     unsigned char buf[LEN_PKSEED + sizeof(sk->O)]; //LEN_PKSEED=16
//     unsigned char *pk_seed = buf;
//     unsigned char *O = buf + LEN_PKSEED;

//     // prng for sk
//     hash_ctx hctx;
//     hash_init(&hctx);
//     hash_update(&hctx, sk_seed, LEN_SKSEED );
//     hash_final_digest( buf, sizeof(buf), &hctx );

//     memcpy(sk->O, O, sizeof(sk->O));
//     // prng for pk
//     prng_publicinputs_t prng1;
//     prng_set_publicinputs(&prng1, pk_seed );

//     // P1 and P2
//     // prng_gen_publicinputs(&prng1, rpk->pk, sizeof(sk->P1) + sizeof(sk->S) );

//     prng_gen_publicinputs_gpu(&prng1, rpk->pk, sizeof(sk->P1) + sizeof(sk->S) );
//     memcpy( sk->P1, rpk->pk, sizeof(sk->P1) );
//     prng_release_publicinputs(&prng1);

//     // S and P3
//     unsigned char *rpk_P2 = rpk->pk + sizeof(sk->P1);
//     unsigned char *rpk_P3 = rpk->pk + sizeof(sk->P1) + sizeof(sk->S);
//     calculate_F2_P3( sk->S, rpk_P3, sk->P1, rpk_P2, sk->O);


//     return 0;
// }

int generate_keypair( pk_t *rpk, sk_t *sk, const unsigned char *sk_seed , unsigned batch) {
    memcpy( sk->sk_seed, sk_seed, LEN_SKSEED );

    
    unsigned char buf_total[LEN_PKSEED + sizeof(sk->O) * batch];
    unsigned char *buf_total_ptr = buf_total;
    

    prng_publicinputs_t prng1;

    for(unsigned i = 0; i < batch; i++){
    // pk_seed || O
    unsigned char buf[LEN_PKSEED + sizeof(sk->O)]; //LEN_PKSEED=16
    unsigned char *pk_seed = buf;
    unsigned char *O = buf + LEN_PKSEED;

    // prng for sk
    hash_ctx hctx;
    hash_init(&hctx);
    hash_update(&hctx, sk_seed, LEN_SKSEED );
    hash_final_digest( buf, sizeof(buf), &hctx );

    memcpy(sk->O, O, sizeof(sk->O));
    // prng for pk
    
    prng_set_publicinputs(&prng1, pk_seed );
    memcpy(buf_total , buf , sizeof(buf));
    *buf_total_ptr += sizeof(buf);
    }
    // P1 and P2
    // prng_gen_publicinputs(&prng1, rpk->pk, sizeof(sk->P1) + sizeof(sk->S) );

    prng_gen_publicinputs_gpu(&prng1, rpk->pk, sizeof(sk->P1) + sizeof(sk->S));
    memcpy( sk->P1, rpk->pk, sizeof(sk->P1) );
    prng_release_publicinputs(&prng1);

    // S and P3
    unsigned char *rpk_P2 = rpk->pk + sizeof(sk->P1);
    unsigned char *rpk_P3 = rpk->pk + sizeof(sk->P1) + sizeof(sk->S);
    calculate_F2_P3( sk->S, rpk_P3, sk->P1, rpk_P2, sk->O);


    return 0;
}
