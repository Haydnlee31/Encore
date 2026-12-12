#include "CaptureBridge.h"

#include <assert.h>
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void submit(EncoreRing *ring, const AudioBufferList *input, const AudioTimeStamp *stamp) {
    float sentinel = 0.625f;
    AudioBufferList output = {1, {{1, sizeof(sentinel), &sentinel}}};
    AudioTimeStamp now = {.mHostTime = 42, .mFlags = kAudioTimeStampHostTimeValid};
    assert(encoreCaptureIO(0, &now, input, stamp, &output, &now, ring) == noErr);
    assert(sentinel == 0.625f);
}

static void sendBuffer(EncoreRing *ring, float *samples, uint32_t frames, uint32_t channels, uint64_t hostTime) {
    AudioBufferList input = {1, {{channels, frames * channels * (uint32_t)sizeof(float), samples}}};
    AudioTimeStamp stamp = {.mHostTime = hostTime, .mFlags = kAudioTimeStampHostTimeValid};
    submit(ring, &input, &stamp);
}

static void layouts(void) {
    EncoreRing *ring = encoreRingCreate();
    assert(ring);
    EncoreBufferInfo info;
    assert(!encoreRingPeek(ring, &info));
    float mono[EncoreMaxFrames] = {0.5f};
    mono[EncoreMaxFrames - 1] = -0.75f;
    sendBuffer(ring, mono, EncoreMaxFrames, 1, 1234);
    const float *samples = encoreRingPeek(ring, &info);
    assert(samples && samples[0] == 0.5f && samples[EncoreMaxFrames - 1] == -0.75f);
    assert(info.frames == EncoreMaxFrames && info.hostTime == 1234 && info.queueDepth == 0);
    encoreRingPop(ring);
    assert(samples[0] == 0 && samples[EncoreMaxFrames - 1] == 0);
    assert(mono[0] == 0.5f && mono[EncoreMaxFrames - 1] == -0.75f);

    float stereo[] = {0.5f, -0.5f, 0.25f, 0.75f, -1, 0.5f};
    sendBuffer(ring, stereo, 3, 2, 1235);
    samples = encoreRingPeek(ring, &info);
    assert(samples && samples[0] == 0 && samples[1] == 0.5f && samples[2] == -0.25f);
    assert(info.frames == 3 && info.hostTime == 1235);
    encoreRingPop(ring);

    float left[] = {0.5f, 0.25f, -1};
    float right[] = {-0.5f, 0.75f, 0.5f};
    AudioBufferList *input = calloc(1, sizeof(AudioBufferList) + sizeof(AudioBuffer));
    assert(input);
    input->mNumberBuffers = 2;
    input->mBuffers[0] = (AudioBuffer){1, sizeof(left), left};
    input->mBuffers[1] = (AudioBuffer){1, sizeof(right), right};
    AudioTimeStamp stamp = {.mHostTime = 1236, .mFlags = kAudioTimeStampHostTimeValid};
    submit(ring, input, &stamp);
    samples = encoreRingPeek(ring, &info);
    assert(samples && samples[0] == 0 && samples[1] == 0.5f && samples[2] == -0.25f);
    assert(info.frames == 3 && info.hostTime == 1236 && info.drops == 0);
    encoreRingPop(ring);

    input->mBuffers[1].mDataByteSize -= sizeof(float);
    submit(ring, input, &stamp);
    input->mBuffers[1].mData = NULL;
    submit(ring, input, &stamp);
    input->mNumberBuffers = 3;
    submit(ring, input, &stamp);
    input->mNumberBuffers = 0;
    submit(ring, input, &stamp);
    input->mNumberBuffers = 1;
    input->mBuffers[0].mDataByteSize -= 1;
    submit(ring, input, &stamp);
    input->mBuffers[0].mDataByteSize += 1;
    submit(ring, NULL, &stamp);
    submit(ring, input, NULL);
    stamp.mFlags = kAudioTimeStampSampleTimeValid;
    submit(ring, input, &stamp);
    sendBuffer(ring, mono, 1, 1, 0);
    sendBuffer(ring, NULL, 1, 1, 1);
    sendBuffer(ring, mono, 0, 1, 1);
    sendBuffer(ring, mono, EncoreMaxFrames + 1, 1, 1);
    sendBuffer(ring, mono, 1, 3, 1);
    assert(encoreRingDrops(ring) == 13 && encoreRingPublished(ring) == 3);
    assert(!encoreRingPeek(ring, &info));
    free(input);
    encoreRingDestroy(ring);
}

static void overflow(void) {
    EncoreRing *ring = encoreRingCreate();
    assert(ring);
    EncoreBufferInfo info;
    for (uint64_t pass = 0; pass < 1024; ++pass) {
        uint64_t base = pass * (EncoreRingSlots + 3) + 1;
        for (uint32_t offset = 0; offset < EncoreRingSlots + 3; ++offset) {
            float sample = base + offset;
            sendBuffer(ring, &sample, 1, 1, base + offset);
        }
        assert(encoreRingPublished(ring) == (pass + 1) * EncoreRingSlots);
        assert(encoreRingDrops(ring) == (pass + 1) * 3);
        for (uint32_t offset = 0; offset < EncoreRingSlots; ++offset) {
            const float *samples = encoreRingPeek(ring, &info);
            assert(samples && samples[0] == base + offset);
            assert(samples == encoreRingPeek(ring, &info));
            assert(info.hostTime == base + offset && info.frames == 1);
            assert(info.queueDepth == EncoreRingSlots - offset - 1 && info.drops == (pass + 1) * 3);
            encoreRingPop(ring);
        }
        assert(!encoreRingPeek(ring, &info));
    }
    encoreRingClose(ring);
    float sample = 1;
    sendBuffer(ring, &sample, 1, 1, 456);
    assert(!encoreRingPeek(ring, &info) && encoreRingPublished(ring) == 8192 && encoreRingDrops(ring) == 3072);
    encoreRingDestroy(ring);
}

enum { StressPackets = 100000, StressFrames = 127 };

typedef struct {
    EncoreRing *ring;
    uint64_t attempts;
} Stress;

static void *produce(void *context) {
    Stress *stress = context;
    float data[StressFrames];
    for (uint64_t packet = 1; packet <= StressPackets; ++packet) {
        uint32_t frames = packet % StressFrames + 1;
        for (uint32_t frame = 0; frame < frames; ++frame) data[frame] = packet * 128 + frame;
        do {
            stress->attempts++;
            sendBuffer(stress->ring, data, frames, 1, packet);
            if (encoreRingPublished(stress->ring) == packet) break;
            sched_yield();
        } while (true);
    }
    return NULL;
}

static void parallel(void) {
    Stress stress = {encoreRingCreate(), 0};
    assert(stress.ring);
    pthread_t producer;
    assert(pthread_create(&producer, NULL, produce, &stress) == 0);
    EncoreBufferInfo info;
    uint64_t drops = 0;
    for (uint64_t packet = 1; packet <= StressPackets; ++packet) {
        const float *data;
        while (!(data = encoreRingPeek(stress.ring, &info))) sched_yield();
        assert(info.hostTime == packet && info.frames == packet % StressFrames + 1);
        assert(info.queueDepth < EncoreRingSlots && info.drops >= drops);
        drops = info.drops;
        for (uint32_t frame = 0; frame < info.frames; ++frame) assert(data[frame] == packet * 128 + frame);
        encoreRingPop(stress.ring);
    }
    assert(pthread_join(producer, NULL) == 0);
    assert(!encoreRingPeek(stress.ring, &info));
    assert(encoreRingPublished(stress.ring) == StressPackets);
    assert(encoreRingDrops(stress.ring) == stress.attempts - StressPackets);
    encoreRingDestroy(stress.ring);
}

int main(void) {
    alarm(60);
    layouts();
    overflow();
    parallel();
    puts("PASS capture ring: layouts, timestamp validity, 13 rejected buffers, 3072 forced drops, 100000 concurrent packets");
    return 0;
}
