// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file uov_keypair_computation.c
/// @brief Implementations for functions in ov_keypair_computation.h
///
#define _POSIX_C_SOURCE 199309L

#include "uov_keypair.h"
#include "uov_keypair_computation.h"

#include "parallel_matrix_op_cuda.h"
#include "parallel_matrix_op.h"


#include "blas_comm.h"
#include "blas.h"
#include "uov_blas.h"
#include "test/test.h"

#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <time.h>

#include "utils_malloc.h"

/////////////////////////////////////////////////////////

// 计算F2 P3
void calculate_F2_P3( unsigned char *S, unsigned char *P3, const unsigned char *P1, const unsigned char *P2, const unsigned char *sk_O) {
    //Q_pk.l1_Q2s[i] = (P1* T1 + P2) + F1tr * t1
    //Q_pk.l1_Q5s[i] = UT( T1tr* (F1 * T1 + F2) )

    if (S != P2) {
        memcpy( S, P2, _PK_P2_BYTE );
    }
    cudaError_t err = initialize_gf256_mul_table_gpu(gf256_mul_table);
    if (err != cudaSuccess) {
        printf("初始化乘法表失败: %s\n", cudaGetErrorString(err));
        return;
    }

    // sk_t *sk_1 = malloc(sizeof(sk_t));
    // memcpy( sk_1->S, S, 131648);
    // printf("\n--------------------------------------------------------------------------------\n");

    // clock_t start = clock();

    // batch_trimat_madd_gf256(S, P1, sk_O, _V, _V_BYTE, _O, _O_BYTE );        // F1*T1 + F2

    // clock_t end = clock();
    // double time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
    // printf("CPU---F1*T1+F2: %.3f ms\n", time_ms);

    // start = clock();

    batch_trimat_madd_gf256_gpu(S, P1, sk_O, _V, _V_BYTE, _O, _O_BYTE); 

    // end = clock();
    // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
    // printf("GPU---F1*T1+F2: %.3f ms\n", time_ms);

    // printf("\n--------------------------------------------------------------------------------\n");
    // for( int i = 0; i < 131648; i ++){
    //     // printf("S[%d]=%02x, sk_1->S[%d]=%02x \n", i, S[i], i, sk_1->S[i]);
    //     if(S[i] != sk_1->S[i]){
    //         printf("\n1输出矩阵S不匹配！\n");
    //         break;
    //     }  
    // };

    // unsigned char *P3_1 = malloc(43560);
    // memcpy( P3_1, P3, 43560);

    

    // start = clock();

    batch_upper_matTr_x_mat_gf256( P3, sk_O, _V, _V_BYTE, _O, S, _O, _O_BYTE );    // Q5 = UT . t1_tr*(F1*T1 + F2)

    // end = clock();
    // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;   
    // printf("CPU---Q5:: %.3f ms\n", time_ms);
    // start = clock();

    // batch_upper_matTr_x_mat_gf256_gpu( P3, sk_O, _V, _V_BYTE, _O, S, _O, _O_BYTE ); 

    // end = clock();
    // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;
    // printf("GPU---Q5: %.3f ms\n", time_ms);
    // printf("\n--------------------------------------------------------------------------------\n");

    // if(memcmp( P3, P3_1, 43560) != 0)
    //     printf("\n输出矩阵P3不匹配！\n");
    // for( int i = 0; i < 44*3; i ++){
    //     // printf("P3[%d]=%02x, P3_1[%d]=%02x\n", i, P3[i], i, P3_1[i]);
        
    //     if(P3[i] != P3_1[i]){
    //         printf("\n输出矩阵P3不匹配！\n");
    //         break;
    //     }  
    // };
    


    // start = clock();

    // batch_trimatTr_madd_gf256(S, P1, sk_O, _V, _V_BYTE, _O, _O_BYTE );       // Q2

    // end = clock();
    // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;   
    // printf("CPU---Q2:: %.3f ms\n", time_ms);

    // start = clock();
    batch_trimatTr_madd_gf256_gpu( S, P1, sk_O, _V, _V_BYTE, _O, _O_BYTE );
    // end = clock();
    // time_ms = (double)(end - start) * 1000 / CLOCKS_PER_SEC;   
    // printf("GPU---Q2:: %.3f ms\n", time_ms);

    // printf("\n--------------------------------------------------------------------------------\n");
    // for( int i = 0; i < 131648; i ++){
    //     // printf("S[%d]=%c, sk_1->S[%d]=%c ", i, S[i], i, sk_1->S[i]);
    //     if(S[i] != sk_1->S[i]){
    //         printf("\n2输出矩阵S不匹配！\n");
    //         break;
    //     }  
    // };
    
}
















