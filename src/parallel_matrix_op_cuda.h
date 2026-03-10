// parallel_matrix_op_cuda.h
#ifndef PARALLEL_MATRIX_OP_CUDA_H
#define PARALLEL_MATRIX_OP_CUDA_H

#include <cuda_runtime.h>
#include <stdio.h>
#include "blas_comm.h"
#include "gf256_table.h"
#include "uov_keypair.h"


#ifdef __cplusplus
extern "C" {
#endif

// CUDA函数声明 - 这些函数可以被C代码调用
void initialize_gf256_tables();

void batch_trimat_madd_gf256_gpu(unsigned char *bC, const unsigned char *btriA,
                                 const unsigned char *B, unsigned Bheight, 
                                 unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch);

void batch_trimatTr_madd_gf256_gpu(unsigned char *bC, const unsigned char *btriA,
                                   const unsigned char *B, unsigned Bheight, 
                                   unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch);

void batch_upper_matTr_x_mat_gf256_gpu(unsigned char *bC, const unsigned char *A_to_tr, 
                                      unsigned Aheight, unsigned size_Acolvec, unsigned Awidth,
                                      const unsigned char *bB, unsigned Bwidth, unsigned size_batch);

void batch_quad_trimat_eval_gf256_gpu(uint8_t *h_y, const uint8_t *h_trimat, 
                                        const uint8_t *h_x, unsigned dim, 
                                        unsigned size_batch);
void gf256mat_prod_gpu(uint8_t *c, const uint8_t *matA, 
                        unsigned n_A_vec_byte, unsigned n_A_width, 
                        const uint8_t *b);

int generate_keypairs_batch_optimized(pk_t *rpk_array, sk_t *sk_array, const unsigned char *sk_seed_array, unsigned int batch_size);

cudaError_t initialize_gf256_mul_table_gpu(uint8_t gf256_mul_table[256][256]);



#ifdef __cplusplus
}
#endif

#endif // PARALLEL_MATRIX_OP_CUDA_H