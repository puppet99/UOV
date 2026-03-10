// SPDX-License-Identifier: CC0 OR Apache-2.0

#include "uov_keypair.h"
#include "uov.h"
#include "uov_blas.h"




#define _MAX_N 256

#if _PUB_N > _MAX_N
error. _PUB_N > _MAX_N
#endif


// 256 == _GFSIZE
#if _PUB_M_BYTE > 128
error. _PUB_M_BYTE > 128
#endif
#define TMPVEC_LEN 128


#define UNROLL_4

#ifdef UNROLL_4


static
void accu_eval_quad_gf256( unsigned char *accu_low, unsigned char *accu_high, const unsigned char *trimat, const unsigned char *x_in_byte) {
    unsigned vec_len = _PUB_M_BYTE;

    const unsigned char *_x = x_in_byte;
    unsigned char _xixj[_MAX_N];
    unsigned v = _V;
    unsigned o = _PUB_N - _V;
    unsigned n = _PUB_N;
    unsigned tmpvec_len = ((vec_len + 3) >> 2) << 2;

    // P1
    for (unsigned i = 0; i < v; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < v; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], v - i_start );
        unsigned j = i;
        for (; j < v; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high  + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }
    // P2
    for (unsigned i = 0; i < v; i++) {
        for (unsigned j = 0; j < o; j++) {
            _xixj[j] = _x[v + j];
        }
        gfv_mul_scalar( _xixj, _x[i], o );
        unsigned j = 0;
        for (; j < o; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high  + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }
    // P3
    for (unsigned i = v; i < n - 1; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < n; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], n - i_start );
        unsigned j = i;
        for (; j < n; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high  + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }
    for (unsigned i = n - 1; i < n; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < n; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], n - i_start );
        for (unsigned j = i; j < n; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, vec_len );
            gf256v_add( accu_high + TMPVEC_LEN * (idx >> 4), trimat, vec_len );
            trimat += vec_len;
        }
    }

}

#else

static
void accu_eval_quad_gf256( unsigned char *accu_low, unsigned char *accu_high, const unsigned char *trimat, const unsigned char *x_in_byte) {
    unsigned vec_len = _PUB_M_BYTE;

    const unsigned char *_x = x_in_byte;
    unsigned char _xixj[_MAX_N];
    unsigned v = _V;
    unsigned o = _PUB_N - _V;
    unsigned n = _PUB_N;

    #if defined( _BLAS_AVX2_ )
    unsigned tmpvec_len = ((vec_len + 31) >> 5) << 5;
    #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
    unsigned tmpvec_len = ((vec_len + 15) >> 4) << 4;
    #elif defined( _BLAS_UINT64_ )
    unsigned tmpvec_len = ((vec_len + 7) >> 3) << 3;
    #else
    unsigned tmpvec_len = ((vec_len + 3) >> 2) << 2;
    #endif

    // P1
    for (unsigned i = 0; i < v; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < v; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], v - i_start );
        for (unsigned j = i; j < v; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }
    // P2
    for (unsigned i = 0; i < v; i++) {
        for (unsigned j = 0; j < o; j++) {
            _xixj[j] = _x[v + j];
        }
        gfv_mul_scalar( _xixj, _x[i], o );
        for (unsigned j = 0; j < o; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }
    // P3
    for (unsigned i = v; i < n - 1; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < n; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], n - i_start );
        for (unsigned j = i; j < n; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, tmpvec_len );
            gf256v_add( accu_high + TMPVEC_LEN * (idx >> 4), trimat, tmpvec_len );
            trimat += vec_len;
        }
    }

    for (unsigned i = n - 1; i < n; i++) {
        #if defined( _BLAS_AVX2_ )
        unsigned i_start = i - (i & 31);
        #elif defined( _BLAS_SSE_ )||defined( _BLAS_NEON_ )
        unsigned i_start = i - (i & 15);
        #elif defined( _BLAS_UINT64_ )
        unsigned i_start = i - (i & 7);
        #else
        unsigned i_start = i - (i & 3);
        #endif
        for (unsigned j = i; j < n; j++) {
            _xixj[j] = _x[j];
        }
        gfv_mul_scalar( _xixj + i_start, _x[i], n - i_start );
        for (unsigned j = i; j < n; j++) {
            unsigned idx = _xixj[j];
            gf256v_add( accu_low  + TMPVEC_LEN * (idx & 0xf), trimat, vec_len );
            gf256v_add( accu_high + TMPVEC_LEN * (idx >> 4), trimat, vec_len );
            trimat += vec_len;
        }
    }
}

#endif

#undef UNROLL_4


static
void madd_reduce_gf256( unsigned char *y, unsigned char *tmp_low, unsigned char *tmp_high, unsigned vec_len ) {

    unsigned tmpvec_len = ((vec_len + 3) >> 2) << 2;
    unsigned char tmp_y[TMPVEC_LEN * 4];

    for (int i = 15; i > 8; i--) {
        gf256v_add( tmp_low + TMPVEC_LEN * 8, tmp_low + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_low + TMPVEC_LEN * (i - 8), tmp_low + TMPVEC_LEN * i, tmpvec_len );
    }
    for (int i = 7; i > 4; i--) {
        gf256v_add( tmp_low + TMPVEC_LEN * 4, tmp_low + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_low + TMPVEC_LEN * (i - 4), tmp_low + TMPVEC_LEN * i, tmpvec_len );
    }
    for (int i = 3; i > 2; i--) {
        gf256v_add( tmp_low + TMPVEC_LEN * 2, tmp_low + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_low + TMPVEC_LEN * (i - 2), tmp_low + TMPVEC_LEN * i, tmpvec_len );
    }
    gf256v_set_zero( tmp_y, tmpvec_len );
    gf256v_add ( tmp_y, tmp_low + TMPVEC_LEN, tmpvec_len );  // x1
    gf256v_madd( tmp_y, tmp_low + TMPVEC_LEN * 2, 2, tmpvec_len ); // x2
    gf256v_madd( tmp_y, tmp_low + TMPVEC_LEN * 4, 4, tmpvec_len ); // x4
    gf256v_madd( tmp_y, tmp_low + TMPVEC_LEN * 8, 8, tmpvec_len ); // x8

    for (int i = 15; i > 8; i--) {
        gf256v_add( tmp_high + TMPVEC_LEN * 8, tmp_high + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_high + TMPVEC_LEN * (i - 8), tmp_high + TMPVEC_LEN * i, tmpvec_len );
    }
    for (int i = 7; i > 4; i--) {
        gf256v_add( tmp_high + TMPVEC_LEN * 4, tmp_high + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_high + TMPVEC_LEN * (i - 4), tmp_high + TMPVEC_LEN * i, tmpvec_len );
    }
    for (int i = 3; i > 2; i--) {
        gf256v_add( tmp_high + TMPVEC_LEN * 2, tmp_high + TMPVEC_LEN * i, tmpvec_len );
        gf256v_add( tmp_high + TMPVEC_LEN * (i - 2), tmp_high + TMPVEC_LEN * i, tmpvec_len );
    }
    gf256v_madd( tmp_y, tmp_high + TMPVEC_LEN * 1, 16, tmpvec_len ); // x16
    gf256v_madd( tmp_y, tmp_high + TMPVEC_LEN * 2, 32, tmpvec_len ); // x32
    gf256v_madd( tmp_y, tmp_high + TMPVEC_LEN * 4, 64, tmpvec_len ); // x64
    gf256v_madd( tmp_y, tmp_high + TMPVEC_LEN * 8, 128, tmpvec_len ); // x128

    memcpy( y, tmp_y, vec_len );
}



void ov_publicmap( unsigned char *y, const unsigned char *trimat, const unsigned char *x ) {
    unsigned char _x[_MAX_N];
    for (unsigned i = 0; i < _PUB_N; i++) {
        _x[i] = gfv_get_ele( x, i );
    }

    #if 256 == _GFSIZE

    unsigned char tmp_l[TMPVEC_LEN * 16] = {0};
    unsigned char tmp_h[TMPVEC_LEN * 16] = {0};
    accu_eval_quad_gf256( tmp_l, tmp_h, trimat, _x );
    madd_reduce_gf256( y, tmp_l, tmp_h, _PUB_M_BYTE );

    #else
error message:
    unsupported _GFSIZE
    #endif
}



