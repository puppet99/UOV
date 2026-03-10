// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file utils_randombytes.h
/// @brief wrappers for randombytes().
///
///

#ifndef _UTILS_RANDOMBYTES_H_
#define _UTILS_RANDOMBYTES_H_


#include "src/config.h"
#include "src/params.h"

#define randombytes PQOV_NAMESPACE(randombytes)
void randombytes(unsigned char *x, unsigned long long xlen);



#endif // _UTILS_RANDOMBYTES_H_


