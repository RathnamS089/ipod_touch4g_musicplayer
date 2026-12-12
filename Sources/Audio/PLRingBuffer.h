// Lock-free single-producer / single-consumer ring of interleaved stereo float frames.
// Producer: decoder thread. Consumer: CoreAudio render thread.
#pragma once
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// 8-byte aligned so armv7 can use ldrexd/strexd (lock-free) instead of a libatomic call.
typedef uint64_t PLAtomicU64 __attribute__((aligned(8)));

typedef struct {
    float *data;                 // capacityFrames * 2 floats (L,R interleaved)
    uint32_t capacityFrames;
    PLAtomicU64 writePos;        // total frames ever written (monotonic)
    PLAtomicU64 readPos;             // total frames ever read (monotonic)
} PLRing;

static inline uint64_t PLAtomicLoad(const PLAtomicU64 *p) { return __atomic_load_n(p, __ATOMIC_ACQUIRE); }
static inline void PLAtomicStore(PLAtomicU64 *p, uint64_t v) { __atomic_store_n(p, v, __ATOMIC_RELEASE); }

static inline void PLRingInit(PLRing *r, uint32_t capacityFrames) {
    r->data = (float *)calloc((size_t)capacityFrames * 2, sizeof(float));
    r->capacityFrames = capacityFrames;
    r->writePos = 0;
    r->readPos = 0;
}

static inline void PLRingFree(PLRing *r) { free(r->data); r->data = NULL; }

// Only call while neither side is running (graph stopped, decoder lock held).
static inline void PLRingReset(PLRing *r) { PLAtomicStore(&r->readPos, 0); PLAtomicStore(&r->writePos, 0); }

static inline uint32_t PLRingFreeFrames(PLRing *r) {
    uint64_t used = PLAtomicLoad(&r->writePos) - PLAtomicLoad(&r->readPos);
    return r->capacityFrames - (uint32_t)used;
}

static inline uint32_t PLRingUsedFrames(PLRing *r) {
    return (uint32_t)(PLAtomicLoad(&r->writePos) - PLAtomicLoad(&r->readPos));
}

// Producer side. Returns frames actually written.
static inline uint32_t PLRingWrite(PLRing *r, const float *interleaved, uint32_t frames) {
    uint64_t w = r->writePos;                         // only the producer writes this
    uint64_t rd = PLAtomicLoad(&r->readPos);
    uint32_t freeFrames = r->capacityFrames - (uint32_t)(w - rd);
    if (frames > freeFrames) frames = freeFrames;
    if (!frames) return 0;
    uint32_t start = (uint32_t)(w % r->capacityFrames);
    uint32_t first = r->capacityFrames - start;
    if (first > frames) first = frames;
    memcpy(r->data + (size_t)start * 2, interleaved, (size_t)first * 2 * sizeof(float));
    if (frames > first)
        memcpy(r->data, interleaved + (size_t)first * 2, (size_t)(frames - first) * 2 * sizeof(float));
    PLAtomicStore(&r->writePos, w + frames);
    return frames;
}

// Consumer side: de-interleaves straight into the two non-interleaved CoreAudio buffers.
static inline uint32_t PLRingReadSplit(PLRing *r, float *left, float *right, uint32_t frames) {
    uint64_t rd = r->readPos;                         // only the consumer writes this
    uint64_t w = PLAtomicLoad(&r->writePos);
    uint32_t avail = (uint32_t)(w - rd);
    if (frames > avail) frames = avail;
    uint32_t idx = (uint32_t)(rd % r->capacityFrames);
    for (uint32_t i = 0; i < frames; i++) {
        const float *f = r->data + (size_t)idx * 2;
        left[i] = f[0];
        right[i] = f[1];
        if (++idx == r->capacityFrames) idx = 0;
    }
    PLAtomicStore(&r->readPos, rd + frames);
    return frames;
}
