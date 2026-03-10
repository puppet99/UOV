// SPDX-License-Identifier: CC0 OR Apache-2.0
/// @file ov.h
/// @brief APIs for ov.
///

#ifndef _OV_H_
#define _OV_H_

#include "params.h"
#include "uov_keypair.h"

#include <stdint.h>
#include <stdio.h>  // for size_t

#ifdef  __cplusplus
extern  "C" {
#endif

////////////////////////  Key pair generation  ///////////////////////////////////


/// Classic OV  /////////////////////////////////

///
/// @brief Key pair generation for classic ov.
///
/// @param[out] pk        - the public key.
/// @param[out] sk        - the secret key.
/// @param[in]  sk_seed   - seed for generating the secret key.
/// @return 0 for success. -1 otherwise.
///
#define generate_keypair PQOV_NAMESPACE(generate_keypair)
int generate_keypair( pk_t *pk, sk_t *sk, const unsigned char *sk_seed , unsigned batch);


////////////////////////  Public map  ///////////////////////////////////


///
/// @brief Public-key evaluattion
///
/// @param[out] z         - results of the evluation of public polynomials at the w.
/// @param[in]  pk        - the classic public key.
/// @param[in]  w         - the input vector w.
///
#define ov_publicmap PQOV_NAMESPACE(ov_publicmap)
void ov_publicmap( unsigned char *z, const unsigned char *pk, const unsigned char *w );

///////////////////////////// Sign and Verify ////////////////////////////////


///
/// @brief Signing function for classic secret key.
///
/// @param[out] signature - the signature.
/// @param[in]  sk        - the secret key.
/// @param[in]  message   - the message to be signed.
/// @param[in]  mlen      - the length of the message.
/// @return 0 for success. -1 otherwise.
///
#define ov_sign PQOV_NAMESPACE(ov_sign)
int ov_sign( uint8_t *signature, const sk_t *sk, const uint8_t *message, size_t mlen );

///
/// @brief Verifying function.
///
/// @param[in]  message   - the message.
/// @param[in]  mlen      - the length of the message.
/// @param[in]  signature - the signature.
/// @param[in]  pk        - the public key.
/// @return 0 for successful verified. -1 for failed verification.
///
#define ov_verify PQOV_NAMESPACE(ov_verify)
int ov_verify( const uint8_t *message, size_t mlen, const uint8_t *signature, const pk_t *pk );


#ifdef  __cplusplus
}
#endif



#endif // _OV_H_
