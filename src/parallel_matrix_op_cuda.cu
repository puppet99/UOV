// SPDX-License-Identifier: CC0 OR Apache-2.0
///  @file parallel_matrix_op_gpu.cu
///  @brief GPU加速实现版本的矩阵操作函数
///

#include "parallel_matrix_op_cuda.h"

// 在主机端定义指向设备内存的乘法表指针
__constant__ uint8_t d_gf256_mul_table[256][256];

// 纹理内存用于加速读取
texture<unsigned char, 1, cudaReadModeElementType> tex_x;

// 初始化函数，将主机端乘法表复制到设备常量内存
cudaError_t initialize_gf256_mul_table_gpu(uint8_t gf256_mul_table[256][256])
{
    return cudaMemcpyToSymbol(d_gf256_mul_table, gf256_mul_table, 256 * 256 * sizeof(uint8_t));
}

// 修改设备函数，使用设备上的乘法表
__device__ uint8_t gf256_mul_device(uint8_t a, uint8_t b)
{
    return d_gf256_mul_table[a][b];
}

// 实现GF(256)域上的32位乘法
__device__ uint32_t gf256v_mul_u32_device(uint32_t a, uint8_t b) {
    uint32_t r = 0;
    r |= (uint32_t)d_gf256_mul_table[(a >>  0) & 0xff][b] <<  0;
    r |= (uint32_t)d_gf256_mul_table[(a >>  8) & 0xff][b] <<  8;
    r |= (uint32_t)d_gf256_mul_table[(a >> 16) & 0xff][b] << 16;
    r |= (uint32_t)d_gf256_mul_table[(a >> 24) & 0xff][b] << 24;
    return r;
}

// 修改向量乘加操作，使用设备乘法表
__device__ void gf256v_madd_device(uint8_t *accu_c, const uint8_t *a, uint8_t gf256_b, unsigned _num_byte) {
    for (unsigned i = 0; i < _num_byte; i++) {
        accu_c[i] ^= d_gf256_mul_table[a[i]][gf256_b];
    }
}

// GPU内核函数 - GF256域上的矩阵乘法
__device__ void gf256mat_prod_device(uint8_t *c, const uint8_t *matA, unsigned n_A_vec_byte, unsigned n_A_width, const uint8_t *b) {
    // 先将结果向量置零
    for (unsigned i = 0; i < n_A_vec_byte; i++) {
        c[i] = 0;
    }
    
    // 矩阵乘法计算
    for (unsigned i = 0; i < n_A_width; i++) {
        // gf256v_madd_device(c, matA + i * n_A_vec_byte, b[i], n_A_vec_byte);
        const uint8_t *a = matA + i * n_A_vec_byte;
        for (unsigned j = 0; j < n_A_vec_byte; j++) {
            c[j] ^= d_gf256_mul_table[a[j]][ b[i]];
        }
    }
}


__device__ uint8_t warpReduce(uint8_t temp)
{
    for(int offset = ( warpSize >> 1); offset > 0; offset >>= 1){
        temp ^= __shfl_down_sync(0xFFFFFFFF, temp, offset);
    }
    return temp;
}

__device__ uint32_t warpReduce(uint32_t temp)
{
    for(int offset = ( warpSize >> 1); offset > 0; offset >>= 1){
        temp ^= __shfl_down_sync(0xFFFFFFFF, temp, offset);
    }
    return temp;
}


// GPU内核函数 - GF256域上的向量加法
__device__ void gf256v_add_device(uint8_t *accu_b, const uint8_t *a, unsigned _num_byte) {
    for (unsigned i = 0; i < _num_byte; i++) {
        accu_b[i] ^= a[i];
    }
}



// GPU内核函数 - 批量三角矩阵加法
__global__ void batch_trimat_madd_kernel(unsigned char *bC, const unsigned char *btriA,
                                        const unsigned char *B, unsigned Bheight, 
                                        unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch) {
    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    
    // idx < 2992
    if (idx < Bheight * Bwidth) {
        int i = idx / Bwidth; //行号
        int j = idx % Bwidth; //列
        
        // 计算当前位置的btriA和bC的偏移量
        unsigned char *curr_bC = bC + (i * Bwidth + j) * size_batch;
        const unsigned char *curr_btriA = btriA;
        for (int k = 0; k < i; k++) {
            curr_btriA += size_batch * (Bheight - k);
        }

        // 计算临时结果
        uint8_t tmp_c[96]; // 假设size_batch <= 96
        for (unsigned i = 0; i < size_batch; i++) {
            tmp_c[i] = 0;
        }

        // 矩阵乘法计算
        for (unsigned l = 0; l < Bheight - i; l++) {
            const uint8_t *a = curr_btriA + l * size_batch;
            const uint8_t *b = B + j * size_Bcolvec + i;
            for (unsigned m = 0; m < size_batch; m++) {
                tmp_c[m] ^= d_gf256_mul_table[a[m]][ b[l]];
            }
        }
        
        // 结果累加
        for (unsigned i = 0; i < size_batch; i++) {
            curr_bC[i] ^= tmp_c[i];
        }
    }
 }

//  // GPU内核函数 - 批量三角矩阵加法
// __global__ void batch_trimat_madd_kernel(unsigned char *bC, const unsigned char *btriA,
//                                         const unsigned char *B, unsigned Bheight, 
//                                         unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch) {
//     int idx = blockIdx.x * blockDim.x + threadIdx.x;
//     idx %= (Bheight * Bwidth);
//     int bid = idx / (Bheight * Bwidth);
    
//     // idx < 2992
//     if (idx < Bheight * Bwidth) {
//         int i = idx / Bwidth; //行号
//         int j = idx % Bwidth; //列
        
//         // 计算当前位置的btriA和bC的偏移量
//         unsigned char *curr_bC = bC + bid * Bheight * Bwidth * size_batch + (i * Bwidth + j) * size_batch;
//         const unsigned char *curr_btriA = btriA + bid * size_batch * ((Bheight * (Bheight + 1)) / 2 );
//         const unsigned char * cure_B = B + bid * size_Bcolvec * Bwidth;
//         for (int k = 0; k < i; k++) {
//             curr_btriA += size_batch * (Bheight - k);
//         }

//         // 计算临时结果
//         uint8_t tmp_c[96]; // 假设size_batch <= 96
//         for (unsigned i = 0; i < size_batch; i++) {
//             tmp_c[i] = 0;
//         }

//         // 矩阵乘法计算
//         for (unsigned l = 0; l < Bheight - i; l++) {
//             const uint8_t *a = curr_btriA + l * size_batch;
//             const uint8_t *b = B + j * size_Bcolvec + i;
//             for (unsigned m = 0; m < size_batch; m++) {
//                 tmp_c[m] ^= d_gf256_mul_table[a[m]][ b[l]];
//             }
//         }
        
//         // 结果累加
//         for (unsigned i = 0; i < size_batch; i++) {
//             curr_bC[i] ^= tmp_c[i];
//         }
//     }
//  }
 

 // GPU加速版的batch_trimat_madd_gf256
void batch_trimat_madd_gf256_gpu(unsigned char *bC, const unsigned char *btriA,
                               const unsigned char *B, unsigned Bheight, 
                               unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch) {
    // 为GPU分配内存
    unsigned char *d_bC, *d_btriA, *d_B;
    size_t total_bC_size = Bheight * Bwidth * size_batch;
    size_t total_btriA_size = size_batch * ((Bheight * (Bheight + 1)) / 2); // 三角矩阵大小
    size_t total_B_size = size_Bcolvec * Bwidth;
    
    cudaMalloc((void**)&d_bC, total_bC_size);
    cudaMalloc((void**)&d_btriA, total_btriA_size);
    cudaMalloc((void**)&d_B, total_B_size);
    
    // 将数据复制到GPU
    cudaMemcpy(d_bC, bC, total_bC_size, cudaMemcpyHostToDevice);
    cudaMemcpy(d_btriA, btriA, total_btriA_size, cudaMemcpyHostToDevice);
    cudaMemcpy(d_B, B, total_B_size, cudaMemcpyHostToDevice);
    
    // 设置并启动内核
    int total_threads = Bheight * Bwidth;
    int block_size = 256;
    int grid_size = (total_threads + block_size - 1) / block_size; 

    // cudaEvent_t start, stop;
    // float elapsedTime;
    // cudaEventCreate(&start);
    // cudaEventCreate(&stop);
    // cudaEventRecord(start, 0);
    
    batch_trimat_madd_kernel<<<grid_size, block_size>>>(d_bC, d_btriA, d_B, Bheight, size_Bcolvec, Bwidth, size_batch);


    // cudaEventRecord(stop, 0);
    // cudaEventSynchronize(stop);
    // cudaEventElapsedTime(&elapsedTime, start, stop);
    // printf("trimat核函数耗时：%f ms\n", elapsedTime);

    // cudaEventDestroy(start);
    // cudaEventDestroy(stop);

    
    // 将结果从GPU复制回主机
    cudaMemcpy(bC, d_bC, total_bC_size, cudaMemcpyDeviceToHost);
    
    // 释放GPU内存
    cudaFree(d_bC);
    cudaFree(d_btriA);
    cudaFree(d_B);
}
   


// // GPU加速版的batch_trimat_madd_gf256
// void batch_trimat_madd_gf256_gpu(unsigned char *bC, const unsigned char *btriA,
//                                const unsigned char *B, unsigned Bheight, 
//                                unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch) {
//     // 为GPU分配内存
//     unsigned char *d_bC, *d_btriA, *d_B;
//     size_t total_bC_size = Bheight * Bwidth * size_batch;
//     size_t total_btriA_size = size_batch * ((Bheight * (Bheight + 1)) / 2); // 三角矩阵大小
//     size_t total_B_size = size_Bcolvec * Bwidth;
    
//     cudaMalloc((void**)&d_bC, total_bC_size);
//     cudaMalloc((void**)&d_btriA, total_btriA_size);
//     cudaMalloc((void**)&d_B, total_B_size);
    
//     // 将数据复制到GPU
//     cudaMemcpy(d_bC, bC, total_bC_size, cudaMemcpyHostToDevice);
//     cudaMemcpy(d_btriA, btriA, total_btriA_size, cudaMemcpyHostToDevice);
//     cudaMemcpy(d_B, B, total_B_size, cudaMemcpyHostToDevice);
    
//     // 设置并启动内核
//     int total_threads = Bheight * Bwidth;
//     int block_size = 256;
//     int grid_size = (total_threads + block_size - 1) / block_size; //12

//     // cudaEvent_t start, stop;
//     // float elapsedTime;
//     // cudaEventCreate(&start);
//     // cudaEventCreate(&stop);
//     // cudaEventRecord(start, 0);
    
//     batch_trimat_madd_kernel<<<grid_size, block_size>>>(d_bC, d_btriA, d_B, Bheight, size_Bcolvec, Bwidth, size_batch);


//     // cudaEventRecord(stop, 0);
//     // cudaEventSynchronize(stop);
//     // cudaEventElapsedTime(&elapsedTime, start, stop);
//     // printf("trimat核函数耗时：%f ms\n", elapsedTime);

//     // cudaEventDestroy(start);
//     // cudaEventDestroy(stop);

    
//     // 将结果从GPU复制回主机
//     cudaMemcpy(bC, d_bC, total_bC_size, cudaMemcpyDeviceToHost);
    
//     // 释放GPU内存
//     cudaFree(d_bC);
//     cudaFree(d_btriA);
//     cudaFree(d_B);
// }


// 优化的批量转置三角矩阵加法内核
__global__ void batch_trimatTr_madd_kernel_optimized(
    unsigned char *bC, const unsigned char *btriA,
    const unsigned char *B, unsigned Bheight,
    unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch)
{
    // 使用共享内存存储常用数据
    extern __shared__ uint8_t shared_mem[];
    
    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    int tid = threadIdx.x;
    
    // 每个线程块对应矩阵的一行或部分一行
    int i = blockIdx.y;
    
    if (i < Bheight && idx < Bwidth) {
        int j = idx;
        
        // 在共享内存中分配临时数组
        uint8_t *tmp_c = &shared_mem[tid * size_batch];
        
        // 初始化结果
        for (unsigned m = 0; m < size_batch; m++) {
            tmp_c[m] = 0;
        }
        
        // 按批次处理三角矩阵行
        for (unsigned k = 0; k <= i; k++) {
            // 计算三角矩阵中元素的位置
            unsigned offset = 0;
            for (unsigned l = 0; l < k; l++) {
                offset += (Bheight - l);
            }
            offset += (k == i) ? 0 : (i - k);
            
            // 读取当前行向量
            const uint8_t *curr_row = btriA + offset * size_batch;
            
            // 使用共享内存进行矩阵乘法
            const uint8_t b_val = B[j * size_Bcolvec + k];
            
            // 向量乘加操作
            for (unsigned m = 0; m < size_batch; m++) {
                tmp_c[m] ^= d_gf256_mul_table[curr_row[m]][b_val];
            }
        }
        
        // 更新结果矩阵
        unsigned char *curr_bC = bC + (i * Bwidth + j) * size_batch;
        gf256v_add_device(curr_bC, tmp_c, size_batch);
    }
}

// 优化的GPU加速版batch_trimatTr_madd_gf256
void batch_trimatTr_madd_gf256_gpu(
    unsigned char *bC, const unsigned char *btriA,
    const unsigned char *B, unsigned Bheight,
    unsigned size_Bcolvec, unsigned Bwidth, unsigned size_batch)
{
    // 为GPU分配内存
    unsigned char *d_bC, *d_btriA, *d_B;
    size_t total_bC_size = Bheight * Bwidth * size_batch;
    size_t total_btriA_size = size_batch * ((Bheight * (Bheight + 1)) / 2); // 三角矩阵大小
    size_t total_B_size = size_Bcolvec * Bwidth;

    cudaMalloc((void **)&d_bC, total_bC_size);    
    cudaMalloc((void **)&d_btriA, total_btriA_size);   
    cudaMalloc((void **)&d_B, total_B_size);
    // 将数据复制到GPU
    cudaMemcpy(d_bC, bC, total_bC_size, cudaMemcpyHostToDevice);    
    cudaMemcpy(d_btriA, btriA, total_btriA_size, cudaMemcpyHostToDevice);    
    cudaMemcpy(d_B, B, total_B_size, cudaMemcpyHostToDevice);

    // 设置并启动内核
    // 使用2D网格以提高并行性
    int block_size = 256;
    
    // 每行作为一个y方向的块
    dim3 grid((Bwidth + block_size - 1) / block_size, Bheight);
    dim3 block(block_size, 1);
    
    // 计算共享内存大小
    size_t shared_mem_size = block_size * size_batch;

    // cudaEvent_t start, stop;
    // float elapsedTime;
    // cudaEventCreate(&start);
    // cudaEventCreate(&stop);
    // cudaEventRecord(start, 0);
    
    // 启动内核
    batch_trimatTr_madd_kernel_optimized<<<grid, block, shared_mem_size>>>(
        d_bC, d_btriA, d_B, Bheight, size_Bcolvec, Bwidth, size_batch);
    
    
    // cudaEventRecord(stop, 0);
    // cudaEventSynchronize(stop);
    // cudaEventElapsedTime(&elapsedTime, start, stop);
    // printf("trimatTr核函数耗时：%f ms\n", elapsedTime);

    // cudaEventDestroy(start);
    // cudaEventDestroy(stop);

    // 将结果从GPU复制回主机
    cudaMemcpy(bC, d_bC, total_bC_size, cudaMemcpyDeviceToHost);


    // 释放GPU内存和事件
    cudaFree(d_bC);
    cudaFree(d_btriA);
    cudaFree(d_B);
}




__global__ void batch_upper_matTr_x_mat_gf256_kernel(unsigned char *bC, const unsigned char *A_to_tr,
                                                     unsigned Aheight, unsigned size_Acolvec, unsigned Awidth,
                                                     const unsigned char *bB, unsigned Bwidth, unsigned size_batch, unsigned char *global_rows)
{
    unsigned i = blockIdx.x;

    unsigned Atr_height = Awidth;
    unsigned Atr_width = Aheight;

    if( i < Atr_height) {

        extern __shared__ uint8_t sdata[];
        
        int tid = threadIdx.x;
        int lid = tid & 31;
        int wid = tid / warpSize;
        uint8_t *c = global_rows + i * Bwidth * size_batch;
        unsigned n_A_vec_byte = Bwidth * size_batch;
        
        // 先将结果向量置零
        for (unsigned j = 0; j < n_A_vec_byte; j++) {
            c[j] = 0;
        }
    
        uint8_t temp[1936] = {0};
        if(tid < Atr_width){
    
            const uint8_t *a = bB + tid * n_A_vec_byte;
            const uint8_t *b = A_to_tr + size_Acolvec * i;

            for (unsigned j = 0; j < n_A_vec_byte; j++) {
                temp[j] = d_gf256_mul_table[a[j]][ b[tid]];
            }
        }
    
        // uint8类型
        // for(unsigned j = 0; j < n_A_vec_byte; j++)
        //     temp[j] = warpReduce(temp[j]);
    
        // uint32_t类型
        for(unsigned j = 0; j < n_A_vec_byte; j+=4){
            // 确保不会越界访问
            if(j + 3 < n_A_vec_byte){
                // 正确组合4个字节为一个uint32_t（小端序）
                uint32_t combined = 
                    ((uint32_t)temp[j]) | 
                    ((uint32_t)temp[j+1] << 8) | 
                    ((uint32_t)temp[j+2] << 16) | 
                    ((uint32_t)temp[j+3] << 24);
                    
                // 执行warpReduce
                uint32_t result = warpReduce(combined);
                
                // 将结果分解回原数组（小端序）
                temp[j] = result & 0xFF;
                temp[j+1] = (result >> 8) & 0xFF;
                temp[j+2] = (result >> 16) & 0xFF;
                temp[j+3] = (result >> 24) & 0xFF;
            }
            else {
                // 处理末尾不足4字节的情况
                for(unsigned k = j; k < n_A_vec_byte; k++){
                    temp[k] = warpReduce((uint32_t)temp[k]);
                }
                break;
                }
        }
    
        
    
        if(lid == 0)
            for(unsigned j = 0; j < n_A_vec_byte; j++)
                sdata[j + wid * 1936] = temp[j];
    
        __syncthreads(); // 确保所有warp的结果都已写入共享内存
        
        if(tid == 0)
            for (unsigned j = 0; j < n_A_vec_byte; j++) 
                c[j] ^= sdata[j] ^sdata[j+ n_A_vec_byte]^sdata[j+ 2*n_A_vec_byte];
        
    }
    
    __syncthreads(); // 确保所有计算完成

    if(i == 0 && threadIdx.x == 0){
        // 处理计算结果
        for (unsigned j = 0; j < Atr_height; j++) {
            uint8_t *ptr = bC + j * size_batch;
            // 处理上三角部分
            for (unsigned k = 0; k < j; k++) {
                // 从全局内存中获取预先计算的结果
                gf256v_add_device(ptr, global_rows + j * Bwidth * size_batch + size_batch * k, size_batch);
                ptr += (Bwidth - k - 1) * size_batch;
            }
            // 复制对角线及以下部分
            memcpy(ptr, global_rows + j * Bwidth * size_batch + size_batch * j, size_batch * (Bwidth - j));
        }
    }
}


// 计算上三角矩阵结果所需的确切大小
size_t calculate_upper_mat_result_size(unsigned Awidth, unsigned Bwidth, unsigned size_batch)
{
    size_t total_size = 0;
    for (unsigned i = 0; i < Awidth; i++)
    {
        size_t row_offset = i * size_batch;
        for (unsigned j = 0; j < i; j++)
        {
            row_offset += (Bwidth - j - 1) * size_batch;
        }
        total_size = (row_offset + size_batch * (Bwidth - i) > total_size) ? row_offset + size_batch * (Bwidth - i) : total_size;
    }
    return total_size;
}

void batch_upper_matTr_x_mat_gf256_gpu(unsigned char *bC, const unsigned char *A_to_tr,
                                       unsigned Aheight, unsigned size_Acolvec, unsigned Awidth,
                                       const unsigned char *bB, unsigned Bwidth, unsigned size_batch)
{
    // 计算准确的输出缓冲区大小
    size_t bC_size = calculate_upper_mat_result_size(Awidth, Bwidth, size_batch);
    size_t A_size = Aheight * size_Acolvec;
    size_t B_size = Aheight * Bwidth * size_batch;

    unsigned char *d_global_rows;
    size_t global_rows_size = Awidth * Bwidth * size_batch * sizeof(unsigned char);
    cudaMalloc((void**)&d_global_rows, global_rows_size);

    // 设备内存分配
    unsigned char *d_bC, *d_A_to_tr, *d_bB;
    cudaMalloc((void **)&d_bC, bC_size);
    cudaMalloc((void **)&d_A_to_tr, A_size);
    cudaMalloc((void **)&d_bB, B_size);

    // 检查内存分配错误
    cudaError_t error = cudaGetLastError();
    if (error != cudaSuccess)
    {
        printf("CUDA内存分配错误: %s\n", cudaGetErrorString(error));
        cudaFree(d_bC);
        cudaFree(d_A_to_tr);
        cudaFree(d_bB);
        return;
    }

    // 初始化输出缓冲区为零
    cudaMemset(d_bC, 0, bC_size);

    // 复制输入数据
    cudaMemcpy(d_A_to_tr, A_to_tr, A_size, cudaMemcpyHostToDevice);
    cudaMemcpy(d_bB, bB, B_size, cudaMemcpyHostToDevice);

    // 配置线程和块
    int threadsPerBlock =96;
    int blocksPerGrid = 64; // 44
    size_t shared_mem_size =3 * Bwidth * size_batch;

    // cudaEvent_t start, stop;
    // float elapsedTime;
    // cudaEventCreate(&start);
    // cudaEventCreate(&stop);
    // cudaEventRecord(start, 0);

    // 启动核函数
    batch_upper_matTr_x_mat_gf256_kernel<<<blocksPerGrid, threadsPerBlock, shared_mem_size>>>(
        d_bC, d_A_to_tr, Aheight, size_Acolvec, Awidth, d_bB, Bwidth, size_batch, d_global_rows);

    // 检查核函数执行错误
    error = cudaGetLastError();
    if (error != cudaSuccess)
    {
        printf("CUDA核函数执行错误: %s ms\n", cudaGetErrorString(error));
        cudaFree(d_bC);
        cudaFree(d_A_to_tr);
        cudaFree(d_bB);
        return;
    }

    // 确保所有线程完成
    cudaDeviceSynchronize();

    // cudaEventRecord(stop, 0);
    // cudaEventSynchronize(stop);
    // cudaEventElapsedTime(&elapsedTime, start, stop);
    // printf("upper核函数耗时：%f ms\n", elapsedTime);

    // cudaEventDestroy(start);
    // cudaEventDestroy(stop);

    // 复制结果回主机
    cudaMemcpy(bC, d_bC, bC_size, cudaMemcpyDeviceToHost);

    // 释放设备内存
    cudaFree(d_bC);
    cudaFree(d_A_to_tr);
    cudaFree(d_bB);
}

// __global__ void batch_quad_trimat_eval_kernel (uint8_t *y, const uint8_t *trimat, const uint8_t *x, unsigned dim,  unsigned size_batch){
//     // 每个线程块处理一个批次
//     const int batch_idx = blockIdx.x;
    
//     // 如果线程块数量超过批次数量，直接返回
//     if (batch_idx >= size_batch)
//         return;
    
//     // 使用共享内存存储临时结果
//     __shared__ uint8_t s_tmp[256];
//     __shared__ uint8_t s_quad_terms[128];
    
//     // 使用线程协作初始化结果为0
//     if (threadIdx.x < size_batch) {
//         y[batch_idx] = 0;
//     }
    
//     // 第一阶段: 处理前dim-15个元素
//     const uint8_t *mat_ptr = trimat + batch_idx;
//     uint8_t result = 0;
    
//     // 线程协作计算
//     for (unsigned i = 0; i < dim - 15; i++) {
//         // 设置临时结果为0
//         if (threadIdx.x == 0) {
//             s_tmp[batch_idx] = 0;
//         }
//         __syncthreads();
        
//         // 计算mat_prod结果
//         if (threadIdx.x == 0) {
//             uint8_t tmp_val = 0;
//             const uint8_t *b = x + i;
//             const uint8_t *curr_mat_ptr = mat_ptr;
            
//             for (unsigned j = 0; j < dim - i; j++) {
//                 tmp_val ^= d_gf256_mul_table[curr_mat_ptr[0]][b[j]];
//                 curr_mat_ptr += size_batch;
//             }
            
//             s_tmp[batch_idx] = tmp_val;
//         }
//         __syncthreads();
        
//         // 累加结果
//         if (threadIdx.x == 0) {
//             result ^= d_gf256_mul_table[s_tmp[batch_idx]][x[i]];
//         }
        
//         // 更新矩阵指针
//         mat_ptr += (dim - i) * size_batch;
//     }
    
//     // 第二阶段: 计算后15个元素的quad_terms
//     if (threadIdx.x == 0) {
//         int idx = 0;
//         for (unsigned i = dim - 15; i < dim; i++) {
//             for (unsigned j = 0; j < dim - i; j++) {
//                 s_quad_terms[idx + j] = d_gf256_mul_table[x[i + j]][x[i]];
//             }
//             idx += dim - i;
//         }
//     }
//     __syncthreads();
    
//     // 第三阶段: 计算最后的矩阵乘法
//     if (threadIdx.x == 0) {
//         uint8_t tmp_val = 0;
//         const uint8_t *curr_mat_ptr = mat_ptr;
        
//         for (unsigned j = 0; j < 120; j++) {  // 1 + 2 + ... + 15 = 120
//             tmp_val ^= d_gf256_mul_table[curr_mat_ptr[0]][s_quad_terms[j]];
//             curr_mat_ptr += size_batch;
//         }
        
//         // 最终结果加到y上
//         y[batch_idx] = result ^ tmp_val;
//     }
// }

// void batch_quad_trimat_eval_gf256_gpu(uint8_t *h_y, const uint8_t *h_trimat, 
//                                       const uint8_t *h_x, unsigned dim, 
//                                       unsigned size_batch) {
//     // 分配设备内存
//     uint8_t *d_y, *d_trimat, *d_x;
//     cudaMalloc(&d_y, size_batch);
//     cudaMalloc(&d_trimat, size_batch * ((dim * (dim + 1)) / 2));  // 三角矩阵大小
//     cudaMalloc(&d_x, dim);
    
//     // 拷贝数据到设备
//     cudaMemcpy(d_trimat, h_trimat, size_batch * ((dim * (dim + 1)) / 2), cudaMemcpyHostToDevice);
//     cudaMemcpy(d_x, h_x, dim, cudaMemcpyHostToDevice);
    
//     // 计算网格和块大小
//     // 每个批次使用一个线程块，每个线程块使用256个线程
//     dim3 gridDim(size_batch);
//     dim3 blockDim(256);  // 使用足够多的线程以支持同步操作

//     // cudaEvent_t start, stop;
//     // float elapsedTime;
//     // cudaEventCreate(&start);
//     // cudaEventCreate(&stop);
//     // cudaEventRecord(start, 0);
    
//     // 启动内核
//     batch_quad_trimat_eval_kernel<<<gridDim, blockDim>>>(d_y, d_trimat, d_x, dim, size_batch);

//     cudaDeviceSynchronize();

//     // cudaEventRecord(stop, 0);
//     // cudaEventSynchronize(stop);
//     // cudaEventElapsedTime(&elapsedTime, start, stop);
//     // printf("quad核函数耗时：%f ms\n", elapsedTime);

//     // cudaEventDestroy(start);
//     // cudaEventDestroy(stop);
    
//     // 拷贝结果回主机
//     cudaMemcpy(h_y, d_y, size_batch, cudaMemcpyDeviceToHost);
    
//     // 释放设备内存
//     cudaFree(d_y);
//     cudaFree(d_trimat);
//     cudaFree(d_x);
// }

// // 矩阵乘法核心CUDA核函数
// __global__ void gf256mat_prod_kernel(uint8_t *c, const uint8_t *matA, 
//                                     unsigned n_A_vec_byte, unsigned n_A_width, 
//                                     const uint8_t *b) {
//     int idx = blockIdx.x * blockDim.x + threadIdx.x;
    
//     if (idx < n_A_vec_byte) {
//         // 初始化输出元素
//         uint8_t result = 0;
        
//         // 处理所有列
//         for (unsigned i = 0; i < n_A_width; i++) {
//             uint8_t a_val = matA[i * n_A_vec_byte + idx];
//             uint8_t b_val = b[i];
//             result ^= d_gf256_mul_table[a_val][b_val];
//         }
        
//         // 存储结果
//         c[idx] = result;
//     }
// }

// // 主机端函数，调用CUDA核函数
// void gf256mat_prod_gpu(uint8_t *c, const uint8_t *matA, 
//                                 unsigned n_A_vec_byte, unsigned n_A_width, 
//                                 const uint8_t *b) {
//     // 静态设备内存，避免重复分配释放
//     static uint8_t *d_c = NULL;
//     static uint8_t *d_matA = NULL;
//     static uint8_t *d_b = NULL;
//     static unsigned current_n_A_vec_byte = 0;
//     static unsigned current_n_A_width = 0;
//     static cudaStream_t stream = 0;
    
//     // 创建CUDA流用于异步操作
//     if (stream == 0) {
//         cudaStreamCreate(&stream);
//     }
    
//     // 检查是否需要重新分配设备内存
//     if (d_c == NULL || n_A_vec_byte > current_n_A_vec_byte) {
//         if (d_c != NULL) cudaFree(d_c);
//         cudaMalloc(&d_c, n_A_vec_byte);
//         current_n_A_vec_byte = n_A_vec_byte;
//     }
    
//     if (d_matA == NULL || n_A_vec_byte * n_A_width > current_n_A_vec_byte * current_n_A_width) {
//         if (d_matA != NULL) cudaFree(d_matA);
//         cudaMalloc(&d_matA, n_A_vec_byte * n_A_width);
//     }
    
//     if (d_b == NULL || n_A_width > current_n_A_width) {
//         if (d_b != NULL) cudaFree(d_b);
//         cudaMalloc(&d_b, n_A_width);
//         current_n_A_width = n_A_width;
//     }
    
//     // 异步数据传输到设备
//     cudaMemcpyAsync(d_matA, matA, n_A_vec_byte * n_A_width, cudaMemcpyHostToDevice, stream);
//     cudaMemcpyAsync(d_b, b, n_A_width, cudaMemcpyHostToDevice, stream);
    
//     // 启动核函数
//     int block_size = 256;
//     int num_blocks = (n_A_vec_byte + block_size - 1) / block_size;
//     gf256mat_prod_kernel<<<num_blocks, block_size, 0, stream>>>(d_c, d_matA, n_A_vec_byte, n_A_width, d_b);
    
//     // 异步数据传输回主机
//     cudaMemcpyAsync(c, d_c, n_A_vec_byte, cudaMemcpyDeviceToHost, stream);
    
//     // 同步确保所有操作完成
//     cudaStreamSynchronize(stream);
// }

