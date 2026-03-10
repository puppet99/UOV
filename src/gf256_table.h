#ifndef GF256_TABLE_H
#define GF256_TABLE_H

#include <stdint.h>

// 声明外部变量
extern uint8_t gf256_mul_table[256][256];

// 声明函数
void init_gf256_mul_table();

// 修改的乘法函数
static inline uint32_t gf256v_mul_u32(uint32_t a, uint8_t b) {
    uint32_t r = 0;
    r |= (uint32_t)gf256_mul_table[(a >>  0) & 0xff][b] <<  0;
    r |= (uint32_t)gf256_mul_table[(a >>  8) & 0xff][b] <<  8;
    r |= (uint32_t)gf256_mul_table[(a >> 16) & 0xff][b] << 16;
    r |= (uint32_t)gf256_mul_table[(a >> 24) & 0xff][b] << 24;
    return r;
}

#endif // GF256_TABLE_H