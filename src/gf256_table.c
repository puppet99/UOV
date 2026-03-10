#include "gf256_table.h"

// 定义全局变量
uint8_t gf256_mul_table[256][256];

// 实现初始化函数
void init_gf256_mul_table() {
    int a, b;
    for (a = 0; a < 256; a++) {
        for (b = 0; b < 256; b++) {
            // 使用原始算法填充表
            uint8_t x = (uint8_t)a;
            uint8_t r = 0;
            for (int i = 0; i < 8; i++) {
                if ((uint8_t)b & (1 << i)) r ^= x;
                uint8_t msb = x & 0x80;
                x = (x << 1) ^ (msb ? 0x1b : 0);
            }
            gf256_mul_table[a][b] = r;
        }
    }
}