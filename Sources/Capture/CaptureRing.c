#define __STDC_WANT_LIB_EXT1__ 1
#include "CaptureBridge.h"

#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(ATOMIC_LLONG_LOCK_FREE == 2 && ATOMIC_BOOL_LOCK_FREE == 2,
               "The audio callback requires native lock-free atomics");

typedef struct {
    uint64_t hostTime;
    uint32_t frames;
    float samples[EncoreMaxFrames];
} EncoreSlot;

struct EncoreRing {
    _Atomic uint64_t published;
    _Atomic uint64_t dropped;
    _Atomic uint64_t consumed;
    _Atomic bool closed;
    EncoreSlot slots[EncoreRingSlots];
};

EncoreRing *encoreRingCreate(void) {
    EncoreRing *ring = malloc(sizeof(*ring));
    if (!ring) return NULL;
    memset_s(ring, sizeof(*ring), 0, sizeof(*ring));
    atomic_init(&ring->published, 0);
    atomic_init(&ring->dropped, 0);
    atomic_init(&ring->consumed, 0);
    atomic_init(&ring->closed, false);
    return ring;
}

void encoreRingClose(EncoreRing *ring) {
    atomic_store_explicit(&ring->closed, true, memory_order_release);
}

void encoreRingDestroy(EncoreRing *ring) {
    memset_s(ring, sizeof(*ring), 0, sizeof(*ring));
    free(ring);
}

uint64_t encoreRingPublished(const EncoreRing *ring) {
    return atomic_load_explicit(&ring->published, memory_order_acquire);
}

uint64_t encoreRingDrops(const EncoreRing *ring) {
    return atomic_load_explicit(&ring->dropped, memory_order_relaxed);
}

const float *encoreRingPeek(const EncoreRing *ring, EncoreBufferInfo *info) {
    if (atomic_load_explicit(&ring->closed, memory_order_acquire)) return NULL;
    uint64_t consumed = atomic_load_explicit(&ring->consumed, memory_order_relaxed);
    uint64_t published = encoreRingPublished(ring);
    if (consumed == published) return NULL;
    const EncoreSlot *slot = &ring->slots[consumed % EncoreRingSlots];
    info->hostTime = slot->hostTime;
    info->drops = encoreRingDrops(ring);
    info->frames = slot->frames;
    info->queueDepth = (uint32_t)(published - consumed - 1);
    return slot->samples;
}

void encoreRingPop(EncoreRing *ring) {
    uint64_t consumed = atomic_load_explicit(&ring->consumed, memory_order_relaxed);
    EncoreSlot *slot = &ring->slots[consumed % EncoreRingSlots];
    memset_s(slot->samples, sizeof(slot->samples), 0, slot->frames * sizeof(float));
    atomic_store_explicit(&ring->consumed, consumed + 1, memory_order_release);
}

static uint32_t copyMono(EncoreSlot *slot, const AudioBufferList *input) {
    if (!input || input->mNumberBuffers < 1 || input->mNumberBuffers > 2) return 0;
    const AudioBuffer *first = &input->mBuffers[0];
    uint32_t channels = first->mNumberChannels;
    if (!first->mData || channels < 1 || channels > 2) return 0;
    uint32_t stride = channels * sizeof(float);
    uint32_t frames = first->mDataByteSize / stride;
    if (!frames || frames > EncoreMaxFrames || first->mDataByteSize % stride) return 0;

    const float *left = first->mData;
    const float *right;
    if (input->mNumberBuffers == 2) {
        const AudioBuffer *second = &input->mBuffers[1];
        if (channels != 1 || !second->mData || second->mNumberChannels != 1 ||
            first->mDataByteSize != second->mDataByteSize) return 0;
        right = second->mData;
    } else if (channels == 2) {
        right = left + 1;
    } else {
        memcpy(slot->samples, left, frames * sizeof(float));
        return frames;
    }
    for (uint32_t frame = 0; frame < frames; ++frame) {
        slot->samples[frame] = 0.5f * (left[frame * channels] + right[frame * channels]);
    }
    return frames;
}

OSStatus encoreCaptureIO(AudioObjectID device, const AudioTimeStamp *now,
                         const AudioBufferList *input, const AudioTimeStamp *inputTime,
                         AudioBufferList *output, const AudioTimeStamp *outputTime,
                         void *context) {
    (void)device;
    (void)now;
    (void)output;
    (void)outputTime;
    EncoreRing *ring = context;
    if (!ring || atomic_load_explicit(&ring->closed, memory_order_acquire)) return noErr;
    uint64_t published = atomic_load_explicit(&ring->published, memory_order_relaxed);
    uint64_t consumed = atomic_load_explicit(&ring->consumed, memory_order_acquire);
    if (published - consumed < EncoreRingSlots && inputTime &&
        (inputTime->mFlags & kAudioTimeStampHostTimeValid) && inputTime->mHostTime) {
        EncoreSlot *slot = &ring->slots[published % EncoreRingSlots];
        uint32_t frames = copyMono(slot, input);
        if (frames) {
            slot->hostTime = inputTime->mHostTime;
            slot->frames = frames;
            atomic_store_explicit(&ring->published, published + 1, memory_order_release);
            return noErr;
        }
    }
    atomic_fetch_add_explicit(&ring->dropped, 1, memory_order_relaxed);
    return noErr;
}
