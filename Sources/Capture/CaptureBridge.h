#ifndef ENCORE_CAPTURE_BRIDGE_H
#define ENCORE_CAPTURE_BRIDGE_H

#include <CoreAudio/CoreAudio.h>
#include <stdbool.h>
#include <stdint.h>

enum { EncoreRingSlots = 8, EncoreMaxFrames = 8192 };

typedef struct EncoreRing EncoreRing;

typedef struct {
    uint64_t hostTime;
    uint64_t drops;
    uint32_t frames;
    uint32_t queueDepth;
} EncoreBufferInfo;

EncoreRing *encoreRingCreate(void);
void encoreRingClose(EncoreRing *ring);
void encoreRingDestroy(EncoreRing *ring);
uint64_t encoreRingPublished(const EncoreRing *ring);
uint64_t encoreRingDrops(const EncoreRing *ring);
const float *encoreRingPeek(const EncoreRing *ring, EncoreBufferInfo *info);
void encoreRingPop(EncoreRing *ring);

OSStatus encoreCaptureIO(AudioObjectID device, const AudioTimeStamp *now,
                         const AudioBufferList *input, const AudioTimeStamp *inputTime,
                         AudioBufferList *output, const AudioTimeStamp *outputTime,
                         void *context);

static inline AudioDeviceIOProc encoreCaptureCallback(void) {
    return encoreCaptureIO;
}

#endif
