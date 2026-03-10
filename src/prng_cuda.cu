#include <stdint.h>
#include <string.h>
#include <stdio.h>
#include <cuda_runtime.h>
#include "utils/utils_prng.h"

// 定义常量
#define AES128CTR_NONCELEN 16
#define AES128_BLOCKSIZE 16

// CUDA错误检查宏
#define CUDA_CHECK(call) \
    do { \
        cudaError_t error = call; \
        if (error != cudaSuccess) { \
            fprintf(stderr, "CUDA错误: %s:%d, %s\n", __FILE__, __LINE__, cudaGetErrorString(error)); \
            exit(EXIT_FAILURE); \
        } \
    } while(0)

#define ROR(x,y)                (((x) >> (y)) | ((x) << (32 - (y))))

#define SWAPMOVE(a, b, mask, n) do{                                                      \
    tmp = (b ^ (a >> n)) & mask;                                                    \
    b ^= tmp;                                                                                               \
    a ^= (tmp << n);                                                                                \
} while(0)

#define LE_LOAD_32(x)                                                                           \
    ((((uint32_t)((x)[3])) << 24) |                                             \
     (((uint32_t)((x)[2])) << 16) |                                             \
     (((uint32_t)((x)[1])) << 8) |                                                      \
     ((uint32_t)((x)[0])))

#define BYTE_ROR_6(x)                                                                           \
    ((((x) >> 6) & 0x03030303)      | (((x) & 0x3f3f3f3f) << 2))
 
#define BYTE_ROR_4(x)                                                                           \
     ((((x) >> 4) & 0x0f0f0f0f)      | (((x) & 0x0f0f0f0f) << 4))
 
#define BYTE_ROR_2(x)                                                                           \
     ((((x) >> 2) & 0x3f3f3f3f)      | (((x) & 0x03030303) << 6))
 
 
 
#define LE_STORE_32(x, y)                                                                       \
     (x)[0] = (y) & 0xff;                                                                    \
     (x)[1] = ((y) >> 8) & 0xff;                                                     \
     (x)[2] = ((y) >> 16) & 0xff;                                                    \
     (x)[3] = (y) >> 24;

 // 辅助函数 - 大小端转换
__device__ uint32_t br_swap32_device(uint32_t x) {
    return ((x & 0xFF) << 24) | ((x & 0xFF00) << 8) | 
           ((x & 0xFF0000) >> 8) | ((x & 0xFF000000) >> 24);
}



// GPU端的AES加密函数实现
__device__ void packing_device(uint32_t *out, const unsigned char *in0,
                    const unsigned char *in1) {
    uint32_t tmp;
    out[0] = LE_LOAD_32(in0);
    out[1] = LE_LOAD_32(in1);
    out[2] = LE_LOAD_32(in0 + 4);
    out[3] = LE_LOAD_32(in1 + 4);
    out[4] = LE_LOAD_32(in0 + 8);
    out[5] = LE_LOAD_32(in1 + 8);
    out[6] = LE_LOAD_32(in0 + 12);
    out[7] = LE_LOAD_32(in1 + 12);
    SWAPMOVE(out[1], out[0], 0x55555555, 1);
    SWAPMOVE(out[3], out[2], 0x55555555, 1);
    SWAPMOVE(out[5], out[4], 0x55555555, 1);
    SWAPMOVE(out[7], out[6], 0x55555555, 1);
    SWAPMOVE(out[2], out[0], 0x33333333, 2);
    SWAPMOVE(out[3], out[1], 0x33333333, 2);
    SWAPMOVE(out[6], out[4], 0x33333333, 2);
    SWAPMOVE(out[7], out[5], 0x33333333, 2);
    SWAPMOVE(out[4], out[0], 0x0f0f0f0f, 4);
    SWAPMOVE(out[5], out[1], 0x0f0f0f0f, 4);
    SWAPMOVE(out[6], out[2], 0x0f0f0f0f, 4);
    SWAPMOVE(out[7], out[3], 0x0f0f0f0f, 4);
}

__device__ void unpacking_device(unsigned char *out0, unsigned char *out1, uint32_t *in) {
    uint32_t tmp;
    SWAPMOVE(in[4], in[0], 0x0f0f0f0f, 4);
    SWAPMOVE(in[5], in[1], 0x0f0f0f0f, 4);
    SWAPMOVE(in[6], in[2], 0x0f0f0f0f, 4);
    SWAPMOVE(in[7], in[3], 0x0f0f0f0f, 4);
    SWAPMOVE(in[2], in[0], 0x33333333, 2);
    SWAPMOVE(in[3], in[1], 0x33333333, 2);
    SWAPMOVE(in[6], in[4], 0x33333333, 2);
    SWAPMOVE(in[7], in[5], 0x33333333, 2);
    SWAPMOVE(in[1], in[0], 0x55555555, 1);
    SWAPMOVE(in[3], in[2], 0x55555555, 1);
    SWAPMOVE(in[5], in[4], 0x55555555, 1);
    SWAPMOVE(in[7], in[6], 0x55555555, 1);
    LE_STORE_32(out0, in[0]);
    LE_STORE_32(out0 + 4, in[2]);
    LE_STORE_32(out0 + 8, in[4]);
    LE_STORE_32(out0 + 12, in[6]);
    LE_STORE_32(out1, in[1]);
    LE_STORE_32(out1 + 4, in[3]);
    LE_STORE_32(out1 + 8, in[5]);
    LE_STORE_32(out1 + 12, in[7]);
}

__device__ void sbox_device(uint32_t *state) {
    uint32_t t0, t1, t2, t3, t4, t5,
             t6, t7, t8, t9, t10, t11, t12,
             t13, t14, t15, t16, t17;
    t0          = state[3] ^ state[5];
    t1          = state[0] ^ state[6];
    t2          = t1 ^ t0;
    t3          = state[4] ^ t2;
    t4          = t3 ^ state[5];
    t5          = t2 & t4;
    t6          = t4 ^ state[7];
    t7          = t3 ^ state[1];
    t8          = state[0] ^ state[3];
    t9          = t7 ^ t8;
    t10         = t8 & t9;
    t11         = state[7] ^ t9;
    t12         = state[0] ^ state[5];
    t13         = state[1] ^ state[2];
    t14         = t4 ^ t13;
    t15         = t14 ^ t9;
    t16         = t0 & t15;
    t17         = t16 ^ t10;
    state[1]    = t14 ^ t12;
    state[2]    = t12 & t14;
    state[2]    ^= t10;
    state[4]    = t13 ^ t9;
    state[5]    = t1 ^ state[4];
    t3          = t1 & state[4];
    t10         = state[0] ^ state[4];
    t13         ^= state[7];
    state[3]    ^= t13;
    t16         = state[3] & state[7];
    t16         ^= t5;
    t16         ^= state[2];
    state[1]    ^= t16;
    state[0]    ^= t13;
    t16         = state[0] & t11;
    t16         ^= t3;
    state[2]    ^= t16;
    state[2]    ^= t10;
    state[6]    ^= t13;
    t10         = state[6] & t13;
    t3          ^= t10;
    t3          ^= t17;
    state[5]    ^= t3;
    t3          = state[6] ^ t12;
    t10         = t3 & t6;
    t5          ^= t10;
    t5          ^= t7;
    t5          ^= t17;
    t7          = t5 & state[5];
    t10         = state[2] ^ t7;
    t7          ^= state[1];
    t5          ^= state[1];
    t16         = t5 & t10;
    state[1]    ^= t16;
    t17         = state[1] & state[0];
    t11         = state[1] & t11;
    t16         = state[5] ^ state[2];
    t7          &= t16;
    t7          ^= state[2];
    t16         = t10 ^ t7;
    state[2]    &= t16;
    t10         ^= state[2];
    t10         &= state[1];
    t5          ^= t10;
    t10         = state[1] ^ t5;
    state[4]    &= t10;
    t11         ^= state[4];
    t1          &= t10;
    state[6]    &= t5;
    t10         = t5 & t13;
    state[4]    ^= t10;
    state[5]    ^= t7;
    state[2]    ^= state[5];
    state[5]    = t5 ^ state[2];
    t5          = state[5] & t14;
    t10         = state[5] & t12;
    t12         = t7 ^ state[2];
    t4          &= t12;
    t2          &= t12;
    t3          &= state[2];
    state[2]    &= t6;
    state[2]    ^= t4;
    t13         = state[4] ^ state[2];
    state[3]    &= t7;
    state[1]    ^= t7;
    state[5]    ^= state[1];
    t6          = state[5] & t15;
    state[4]    ^= t6;
    t0          &= state[5];
    state[5]    = state[1] & t9;
    state[5]    ^= state[4];
    state[1]    &= t8;
    t6          = state[1] ^ state[5];
    t0          ^= state[1];
    state[1]    = t3 ^ t0;
    t15         = state[1] ^ state[3];
    t2          ^= state[1];
    state[0]    = t2 ^ state[5];
    state[3]    = t2 ^ t13;
    state[1]    = state[3] ^ state[5];
    //state[1]  ^= 0xffffffff;
    t0          ^= state[6];
    state[5]    = t7 & state[7];
    t14         = t4 ^ state[5];
    state[6]    = t1 ^ t14;
    state[6]    ^= t5;
    state[6]    ^= state[4];
    state[2]    = t17 ^ state[6];
    state[5]    = t15 ^ state[2];
    state[2]    ^= t6;
    state[2]    ^= t10;
    //state[2]  ^= 0xffffffff;
    t14         ^= t11;
    t0          ^= t14;
    state[6]    ^= t0;
    //state[6]  ^= 0xffffffff;
    state[7]    = t1 ^ t0;
    //state[7]  ^= 0xffffffff;
    state[4]    = t14 ^ state[3];
}

__device__ void ark_device(uint32_t *state, const uint32_t *rkey) {
    for (int i = 0; i < 8; i++) {
        state[i] ^= rkey[i];
    }
}



__device__ void mixcolumns_0_device(uint32_t *state) {
    uint32_t t0, t1, t2, t3, t4;
    t3 = ROR(BYTE_ROR_6(state[0]), 8);
    t0 = state[0] ^ t3;
    t1 = ROR(BYTE_ROR_6(state[7]), 8);
    t2 = state[7] ^ t1;
    state[7] = ROR(BYTE_ROR_4(t2), 16) ^ t1 ^ t0;
    t1 = ROR(BYTE_ROR_6(state[6]), 8);
    t4 = t1 ^ state[6];
    state[6] = t2 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_6(state[5]), 8);
    t2 = t1 ^ state[5];
    state[5] = t4 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    t1 = ROR(BYTE_ROR_6(state[4]), 8);
    t4 = t1 ^ state[4];
    state[4] = t2 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_6(state[3]), 8);
    t2 = t1 ^ state[3];
    state[3] = t4 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    t1 = ROR(BYTE_ROR_6(state[2]), 8);
    t4 = t1 ^ state[2];
    state[2] = t2 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_6(state[1]), 8);
    t2 = t1 ^ state[1];
    state[1] = t4 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    state[0] = t2 ^ t3 ^ ROR(BYTE_ROR_4(t0), 16);
}

__device__ void mixcolumns_1_device(uint32_t *state) {
    uint32_t t0, t1, t2;
    t0 = state[0] ^ ROR(BYTE_ROR_4(state[0]), 8);
    t1 = state[7] ^ ROR(BYTE_ROR_4(state[7]), 8);
    t2 = state[6];
    state[6] = t1 ^ t0;
    state[7] ^= state[6] ^ ROR(t1, 16);
    t1 =  ROR(BYTE_ROR_4(t2), 8);
    state[6] ^= t1;
    t1 ^= t2;
    state[6] ^= ROR(t1, 16);
    t2 = state[5];
    state[5] = t1;
    t1 =  ROR(BYTE_ROR_4(t2), 8);
    state[5] ^= t1;
    t1 ^= t2;
    state[5] ^= ROR(t1, 16);
    t2 = state[4];
    state[4] = t1 ^ t0;
    t1 =  ROR(BYTE_ROR_4(t2), 8);
    state[4] ^= t1;
    t1 ^= t2;
    state[4] ^= ROR(t1, 16);
    t2 = state[3];
    state[3] = t1 ^ t0;
    t1 =  ROR(BYTE_ROR_4(t2), 8);
    state[3] ^= t1;
    t1 ^= t2;
    state[3] ^= ROR(t1, 16);
    t2 = state[2];
    state[2] = t1;
    t1 = ROR(BYTE_ROR_4(t2), 8);
    state[2] ^= t1;
    t1 ^= t2;
    state[2] ^= ROR(t1, 16);
    t2 = state[1];
    state[1] = t1;
    t1 = ROR(BYTE_ROR_4(t2), 8);
    state[1] ^= t1;
    t1 ^= t2;
    state[1] ^= ROR(t1, 16);
    t2 = state[0];
    state[0] = t1;
    t1 = ROR(BYTE_ROR_4(t2), 8);
    state[0] ^= t1;
    t1 ^= t2;
    state[0] ^= ROR(t1, 16);
}

__device__ void mixcolumns_2_device(uint32_t *state) {
    uint32_t t0, t1, t2, t3, t4;
    t3 = ROR(BYTE_ROR_2(state[0]), 8);
    t0 = state[0] ^ t3;
    t1 = ROR(BYTE_ROR_2(state[7]), 8);
    t2 = state[7] ^ t1;
    state[7] = ROR(BYTE_ROR_4(t2), 16) ^ t1 ^ t0;
    t1 = ROR(BYTE_ROR_2(state[6]), 8);
    t4 = t1 ^ state[6];
    state[6] = t2 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_2(state[5]), 8);
    t2 = t1 ^ state[5];
    state[5] = t4 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    t1 = ROR(BYTE_ROR_2(state[4]), 8);
    t4 = t1 ^ state[4];
    state[4] = t2 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_2(state[3]), 8);
    t2 = t1 ^ state[3];
    state[3] = t4 ^ t0 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    t1 = ROR(BYTE_ROR_2(state[2]), 8);
    t4 = t1 ^ state[2];
    state[2] = t2 ^ t1 ^ ROR(BYTE_ROR_4(t4), 16);
    t1 = ROR(BYTE_ROR_2(state[1]), 8);
    t2 = t1 ^ state[1];
    state[1] = t4 ^ t1 ^ ROR(BYTE_ROR_4(t2), 16);
    state[0] = t2 ^ t3 ^ ROR(BYTE_ROR_4(t0), 16);
}

__device__ void mixcolumns_3_device(uint32_t *state) {
    uint32_t t0, t1, t2;
    t0 = state[7] ^ ROR(state[7], 8);
    t2 = state[0] ^ ROR(state[0], 8);
    state[7] = t2 ^ ROR(state[7], 8) ^ ROR(t0, 16);
    t1 = state[6] ^ ROR(state[6], 8);
    state[6] = t0 ^ t2 ^ ROR(state[6], 8) ^ ROR(t1, 16);
    t0 = state[5] ^ ROR(state[5], 8);
    state[5] = t1 ^ ROR(state[5], 8) ^ ROR(t0, 16);
    t1 = state[4] ^ ROR(state[4], 8);
    state[4] = t0 ^ t2 ^ ROR(state[4], 8) ^ ROR(t1, 16);
    t0 = state[3] ^ ROR(state[3], 8);
    state[3] = t1 ^ t2 ^ ROR(state[3], 8) ^ ROR(t0, 16);
    t1 = state[2] ^ ROR(state[2], 8);
    state[2] = t0 ^ ROR(state[2], 8) ^ ROR(t1, 16);
    t0 = state[1] ^ ROR(state[1], 8);
    state[1] = t1 ^ ROR(state[1], 8) ^ ROR(t0, 16);
    state[0] = t0 ^ ROR(state[0], 8) ^ ROR(t2, 16);
}

__device__ void double_shiftrows_device(uint32_t *state) {
    uint32_t tmp;
    for (int i = 0; i < 8; i++) {
        SWAPMOVE(state[i], state[i], 0x0f000f00, 4);
    }
}

__device__ void aes128_encrypt_ffs_device(unsigned char *ctext0, unsigned char *ctext1,
                            const unsigned char *ptext0, const unsigned char *ptext1,
                            const uint32_t *rkeys_ffs) {
    uint32_t state[8];                          // 256位内部状态
    packing_device(state, ptext0, ptext1);      // 打包为位切片表示
    ark_device(state, rkeys_ffs);               // 密钥混合
    sbox_device(state);                         // 第1轮
    mixcolumns_0_device(state);                 // 第1轮
    ark_device(state, rkeys_ffs + 8);           // 第1轮
    sbox_device(state);                         // 第2轮
    mixcolumns_1_device(state);                 // 第2轮
    ark_device(state, rkeys_ffs + 16);          // 第2轮
    sbox_device(state);                         // 第3轮
    mixcolumns_2_device(state);                 // 第3轮
    ark_device(state, rkeys_ffs + 24);          // 第3轮
    sbox_device(state);                         // 第4轮
    mixcolumns_3_device(state);                 // 第4轮
    ark_device(state, rkeys_ffs + 32);          // 第4轮
    sbox_device(state);                         // 第5轮
    mixcolumns_0_device(state);                 // 第5轮
    ark_device(state, rkeys_ffs + 40);          // 第5轮
    sbox_device(state);                         // 第6轮
    mixcolumns_1_device(state);                 // 第6轮
    ark_device(state, rkeys_ffs + 48);          // 第6轮
    sbox_device(state);                         // 第7轮
    mixcolumns_2_device(state);                 // 第7轮
    ark_device(state, rkeys_ffs + 56);          // 第7轮
    sbox_device(state);                         // 第8轮
    mixcolumns_3_device(state);                 // 第8轮
    ark_device(state, rkeys_ffs + 64);          // 第8轮
    sbox_device(state);                         // 第9轮
    mixcolumns_0_device(state);                 // 第9轮
    ark_device(state, rkeys_ffs + 72);          // 第9轮
    sbox_device(state);                         // 第10轮
    double_shiftrows_device(state);             // 第10轮（重新同步）
    ark_device(state, rkeys_ffs + 80);          // 第10轮
    unpacking_device(ctext0, ctext1, state);    // 解包状态到输出
}

// AES128四轮版加密设备函数
__device__ void aes128_4r_encrypt_ffs_device(unsigned char *ctext0, unsigned char *ctext1,
                               const unsigned char *ptext0, const unsigned char *ptext1,
                               const uint32_t *rkeys_ffs) {
    uint32_t state[8];                          // 256位内部状态
    packing_device(state, ptext0, ptext1);      // 打包为位切片表示
    ark_device(state, rkeys_ffs);               // 密钥混合
    sbox_device(state);                         // 第1轮
    mixcolumns_0_device(state);                 // 第1轮
    ark_device(state, rkeys_ffs + 8);           // 第1轮
    sbox_device(state);                         // 第2轮
    mixcolumns_1_device(state);                 // 第2轮
    ark_device(state, rkeys_ffs + 16);          // 第2轮
    sbox_device(state);                         // 第3轮
    mixcolumns_2_device(state);                 // 第3轮
    ark_device(state, rkeys_ffs + 24);          // 第3轮
    sbox_device(state);                         // 第4轮
    double_shiftrows_device(state);             // 第4轮（重新同步）
    ark_device(state, rkeys_ffs + 32);          // 第4轮
    unpacking_device(ctext0, ctext1, state);    // 解包状态到输出
}

// AES128CTR核函数
__global__ void aes128ctr_publicinputs_kernel(unsigned char *out, unsigned nblocks, 
                                           const unsigned char *n, uint32_t ctr,
                                           const uint32_t *key) {
    int idx = blockIdx.x * blockDim.x + threadIdx.x;
    if (idx < nblocks) {
        uint32_t ptext0[4];
        uint32_t ptext1[4];
        uint8_t *p0 = (uint8_t *)ptext0;
        uint8_t *p1 = (uint8_t *)ptext1;
        
        // 将nonce复制到两个明文块
        for (int i = 0; i < AES128CTR_NONCELEN; i++) {
            p0[i] = n[i];
            p1[i] = n[i];
        }
        
        // 计算此块的计数器值
        uint32_t base_ctr = ctr + idx * 4;
        uint32_t c0 = base_ctr;
        uint32_t c1 = base_ctr + 1;
        
        // 设置明文中的计数器
        #if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
        ptext0[3] = c0;
        ptext1[3] = c1;
        #else
        ptext0[3] = br_swap32_device(c0);
        ptext1[3] = br_swap32_device(c1);
        #endif
        
        // 计算此块的输出指针
        unsigned char *block_out = out + idx * 64;
        
        // 加密前两个块
        #ifdef _4ROUND_AES_
        aes128_4r_encrypt_ffs_device(block_out, block_out + 16, p0, p1, key);
        #else
        aes128_encrypt_ffs_device(block_out, block_out + 16, p0, p1, key);
        #endif
        
        // 处理接下来两个块
        uint32_t c2 = base_ctr + 2;
        uint32_t c3 = base_ctr + 3;
        
        #if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
        ptext0[3] = c2;
        ptext1[3] = c3;
        #else
        ptext0[3] = br_swap32_device(c2);
        ptext1[3] = br_swap32_device(c3);
        #endif
        
        #ifdef _4ROUND_AES_
        aes128_4r_encrypt_ffs_device(block_out + 32, block_out + 48, p0, p1, key);
        #else
        aes128_encrypt_ffs_device(block_out + 32, block_out + 48, p0, p1, key);
        #endif
    }
}

// AES-CTR的GPU加速主机函数
int aes128ctr_publicinputs_cuda(unsigned char *out, unsigned nblocks, const unsigned char *n, 
                            uint32_t ctr, const prng_publicinputs_t *pctx) {
    if (nblocks == 0) return 0;
    
    // 分配设备内存
    unsigned char *d_out;
    unsigned char *d_nonce;
    uint32_t *d_key;
    
    size_t out_size = nblocks * 64; // 每个块生成64字节（4个16字节AES块）
    size_t nonce_size = AES128CTR_NONCELEN;
    size_t key_size;
    
    #ifdef _4ROUND_AES_
    key_size = 40 * sizeof(uint32_t); // 4轮AES密钥大小
    #else
    key_size = 88 * sizeof(uint32_t); // 完整AES密钥大小
    #endif
    
    // 在GPU上分配内存
    CUDA_CHECK(cudaMalloc((void**)&d_out, out_size));
    CUDA_CHECK(cudaMalloc((void**)&d_nonce, nonce_size));
    CUDA_CHECK(cudaMalloc((void**)&d_key, key_size));
    
    // 将数据复制到GPU
    CUDA_CHECK(cudaMemcpy(d_nonce, n, nonce_size, cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d_key, pctx->key, key_size, cudaMemcpyHostToDevice));
    
    // 配置核函数启动参数
    int threadsPerBlock = 256;
    int blocksPerGrid = (nblocks + threadsPerBlock - 1) / threadsPerBlock;
    
    // 启动核函数
    aes128ctr_publicinputs_kernel<<<blocksPerGrid, threadsPerBlock>>>(
        d_out, nblocks, d_nonce, ctr, d_key);
    
    // 检查内核执行期间的任何错误
    CUDA_CHECK(cudaGetLastError());
    
    // 将结果复制回主机
    CUDA_CHECK(cudaMemcpy(out, d_out, out_size, cudaMemcpyDeviceToHost));
    
    // 释放GPU内存
    CUDA_CHECK(cudaFree(d_out));
    CUDA_CHECK(cudaFree(d_nonce));
    CUDA_CHECK(cudaFree(d_key));
    
    return 0;
}