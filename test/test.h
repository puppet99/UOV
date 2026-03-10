/*
 * $Id: benchmark.h 1271 2008-06-08 08:06:13Z owenhsin $
 */

#ifndef BENCHMARK_H
#define BENCHMARK_H

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <inttypes.h>

#ifdef __cplusplus
extern "C" {
#endif

#define RECMAX 6

#define BENCHMARK(bm,call) do { \
        bm_start(&(bm)); \
        call; \
        bm_stop(&(bm)); \
    } while (0)

struct benchmark {
    
    uint64_t start;
    uint64_t stop;
    double record[RECMAX];
    double acc;
    int currec;
    int count;
};

#ifdef __cplusplus
}
#endif


#define _M1CYCLES_

#if defined(_APPLE_SILICON_)&&defined(_M1CYCLES_)
#include "m1cycles.h"
#endif

#if !defined(CONFIG_BENCH_SYSTIME)
#if defined(__aarch64__)
static inline uint64_t rdtsc(void) {
    uint64_t val;
    #if defined(_APPLE_SILICON_)
    #if defined(_M1CYCLES_)
    return __m1_rdtsc();
    #else
    // counter-timer virtual count register
    // better than nothing.
    __asm__ __volatile__ ("mrs %0, cntvct_el0" : "=r" (val));
    #endif
    #else
    // performance monitors cycle count register. likely to be banned in user space.
    // see https://github.com/mupq/pqax/tree/main/enable_ccr
    __asm__ __volatile__ ("mrs %0, PMCCNTR_EL0" : "=r" (val));
    #endif  // _APPLE_SILICON_
    return val;
}
#else

static inline uint64_t rdtsc(void) {
    uint32_t lo, hi;
    /* We cannot use "=A", since this would use %rax on x86_64 */
    __asm__ __volatile__ ("rdtsc" : "=a" (lo), "=d" (hi));
    return (uint64_t)hi << 32 | lo;
}
#endif  // __aarch64__
#endif  // CONFIG_BENCH_SYSTIME



static inline void bm_init(struct benchmark *bm) {
    memset(bm, 0, sizeof(*bm));
}

static inline void bm_start(struct benchmark *bm) {
    bm->start = rdtsc();
}

static inline void bm_stop(struct benchmark *bm) {
    bm->stop = rdtsc();
    bm->record[bm->currec] = bm->stop - bm->start;
    bm->acc += bm->record[bm->currec];
    bm->currec = (bm->currec + 1) % RECMAX;
    ++bm->count;
}

static inline void bm_dump(char *buf, size_t bufsize, const struct benchmark *bm) {
    int i;
    size_t len;
    const char *unit = "cycles";

    len = snprintf(buf, bufsize, "%.0lf (%s, avg. of %d):", bm->acc / bm->count, unit, bm->count);
    buf += len;
    bufsize -= len;
    for (i = 0; i < RECMAX; ++i) {
        len = snprintf(buf, bufsize, " %.0lf", bm->record[i]);
        buf += len;
        bufsize -= len;
    }
}

static int _cmp_u64(const void *_a, const void *_b) {
    uint64_t a = *(const uint64_t *)_a;
    uint64_t b = *(const uint64_t *)_b;
    if ( a > b ) {
        return 1;
    } else if ( a == b ) {
        return 0;
    } else {
        return -1;
    }
}

static inline void report(char *buf, size_t bufsize, uint64_t *recs, unsigned len) {
    qsort((void *)recs, len, sizeof(uint64_t), _cmp_u64);
    uint64_t sum = 0;
    for (unsigned i = 0; i < len; i++) {
        sum += recs[i];
    }
    snprintf(buf, bufsize, "CPU周期数  平均值： %lf / 循环次数： %d (第一个四分位数：%" PRIu64 ",中位数：%" PRIu64 ",第三四分位数：%" PRIu64 ") \n", ((double)sum) / ((double)len), len, recs[len / 4], recs[len / 2], recs[len / 2 + len / 4]);
}


#endif /* BENCHMARK_H */
