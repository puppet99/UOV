// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file utils_randombytes.c
/// @brief wrappers for randombytes().
///

#include "utils_randombytes.h"
#include <openssl/rand.h>

void randombytes(unsigned char *x, unsigned long long xlen) {
    RAND_bytes(x, xlen);
}



