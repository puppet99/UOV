#ifndef _ov_KEYPAIR_H_
#define _ov_KEYPAIR_H_


#include "params.h"
#include <time.h>

/// alignment 1 for sturct
#pragma pack(push,1)

#ifdef  __cplusplus
extern  "C" {
#endif

/// @brief public key for classic ov
///
///  public key for classic ov
///
typedef
struct {
    unsigned char pk[_PK_BYTE];
} pk_t;


/// @brief secret key for classic ov
///
/// secret key for classic ov
///
typedef
struct {
    unsigned char sk_seed[LEN_SKSEED];   ///< seed for generating secret key

    unsigned char O[_V_BYTE * _O]; ///< T map

    unsigned char P1[_PK_P1_BYTE];  ///< part of C-map, P1
    unsigned char S[_PK_P2_BYTE];                 ///< part of C-map, S
} sk_t;


/// restores alignment
#pragma pack(pop)


/////////////////////////////////////


#ifdef  __cplusplus
}
#endif

#endif