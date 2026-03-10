// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file uov_keypair_computation.h
/// @brief Functions for calculating pk/sk while generating keys.
///
/// Defining an internal structure of public key.
/// Functions for calculating pk/sk for key generation.
///

#ifndef _uov_KEYPAIR_COMP_H_
#define _uov_KEYPAIR_COMP_H_

#include "uov_keypair.h"

//IF_CRYPTO_CORE:define CRYPTO_NAMESPACE

#ifdef  __cplusplus
extern  "C" {
#endif

///
/// @brief Computing sk S and pk P2 from P1, P2, and sk O
///
/// @param[out] F2       - S of the sk
/// @param[out] P3       - P3 of the pk
/// @param[in]  P1       - P1 of the pk
/// @param[in]  P2       - P2 of the pk
/// @param[in]  sk       - O of the sk
///
#define calculate_F2_P3 PQOV_NAMESPACE(calculate_F2_P3)
void calculate_F2_P3( unsigned char *S, unsigned char *P3, const unsigned char *P1, const unsigned char *P2, const unsigned char *sk_O);


#ifdef  __cplusplus
}
#endif

#endif  // _ov_KEYPAIR_COMP_H_

