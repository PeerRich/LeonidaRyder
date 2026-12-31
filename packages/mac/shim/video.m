// VideoToolbox: turns the PS5's H.264/H.265 (Annex B) into BGRA pixel buffers for Blood's window.
// Every function may be called from any thread.
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <VideoToolbox/VideoToolbox.h>
#include <os/lock.h>
#include <stdint.h>

void lr_scene_offer(CVPixelBufferRef picture);

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static CVPixelBufferRef newest;
static uint32_t frames, failures;

// Only the session thread touches these.
static CMVideoFormatDescriptionRef format;
static VTDecompressionSessionRef session;
static bool hevc;

static void on_frame(void *a, void *b, OSStatus status, VTDecodeInfoFlags f, CVImageBufferRef image, CMTime t, CMTime d) {
    os_unfair_lock_lock(&lock);
    CVPixelBufferRef old = NULL;
    if (status == noErr && image) {
        old = newest;
        newest = CVPixelBufferRetain(image);
        frames++;
    } else {
        failures++;
    }
    os_unfair_lock_unlock(&lock);
    if (old) CVPixelBufferRelease(old);
    if (status == noErr && image) lr_scene_offer(image);
}

typedef struct { const uint8_t *p; size_t n; } Unit;

// Splits Annex B into units without their start codes.
static size_t split(const uint8_t *d, size_t n, Unit *out, size_t max) {
    size_t count = 0, i = 0, start = 0;
    bool open = false;
    while (i + 3 <= n) {
        if (d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 1) {
            if (open && count < max) {
                size_t end = i;
                while (end > start && d[end - 1] == 0) end--;
                out[count++] = (Unit){d + start, end - start};
            }
            i += 3;
            start = i;
            open = true;
        } else {
            i++;
        }
    }
    if (open && count < max && n > start) out[count++] = (Unit){d + start, n - start};
    return count;
}

static void close_session(void) {
    if (session) {
        VTDecompressionSessionInvalidate(session);
        CFRelease(session);
        session = NULL;
    }
    if (format) {
        CFRelease(format);
        format = NULL;
    }
}

static bool open_session(const uint8_t *d, size_t n) {
    Unit units[32];
    size_t count = split(d, n, units, 32), sets = 0;
    const uint8_t *ptr[8];
    size_t len[8];
    for (size_t i = 0; i < count && sets < 8; i++) {
        if (units[i].n < 2) continue;
        int kind = hevc ? (units[i].p[0] >> 1) & 0x3F : units[i].p[0] & 0x1F;
        if (hevc ? (kind >= 32 && kind <= 34) : (kind == 7 || kind == 8)) {
            ptr[sets] = units[i].p;
            len[sets++] = units[i].n;
        }
    }
    close_session();
    OSStatus s = hevc
        ? CMVideoFormatDescriptionCreateFromHEVCParameterSets(NULL, sets, ptr, len, 4, NULL, &format)
        : CMVideoFormatDescriptionCreateFromH264ParameterSets(NULL, sets, ptr, len, 4, &format);
    if (s != noErr) return false;
    NSDictionary *want = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferMetalCompatibilityKey: @YES,
        (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
    };
    VTDecompressionOutputCallbackRecord callback = {on_frame, NULL};
    if (VTDecompressionSessionCreate(NULL, format, NULL, (__bridge CFDictionaryRef)want, &callback, &session) != noErr) return false;
    VTSessionSetProperty(session, kVTDecompressionPropertyKey_RealTime, kCFBooleanTrue);
    return true;
}

// `header`: parameter sets, which start a new decoder. Otherwise one whole frame.
bool lr_video_feed(const uint8_t *d, size_t n, bool header, bool is_hevc) {
    if (header) {
        hevc = is_hevc;
        return open_session(d, n);
    }
    if (!session) return false;
    Unit units[64];
    size_t count = split(d, n, units, 64), size = 0;
    for (size_t i = 0; i < count; i++) size += units[i].n + 4;
    if (!size) return false;
    CMBlockBufferRef block = NULL;
    if (CMBlockBufferCreateWithMemoryBlock(NULL, NULL, size, NULL, NULL, 0, size, kCMBlockBufferAssureMemoryNowFlag, &block)) return false;
    size_t at = 0;
    for (size_t i = 0; i < count; i++) {
        uint32_t be = CFSwapInt32HostToBig((uint32_t)units[i].n);
        CMBlockBufferReplaceDataBytes(&be, block, at, 4);
        CMBlockBufferReplaceDataBytes(units[i].p, block, at + 4, units[i].n);
        at += units[i].n + 4;
    }
    CMSampleBufferRef sample = NULL;
    OSStatus s = CMSampleBufferCreateReady(NULL, block, format, 1, 0, NULL, 1, &size, &sample);
    CFRelease(block);
    if (s != noErr) return false;
    s = VTDecompressionSessionDecodeFrame(session, sample, kVTDecodeFrame_EnableAsynchronousDecompression | kVTDecodeFrame_1xRealTimePlayback, NULL, NULL);
    CFRelease(sample);
    return s == noErr;
}

// The newest picture not taken yet, or 0. The caller releases it.
uint64_t lr_video_take(void) {
    os_unfair_lock_lock(&lock);
    CVPixelBufferRef p = newest;
    newest = NULL;
    os_unfair_lock_unlock(&lock);
    return (uint64_t)(uintptr_t)p;
}

void lr_video_release(uint64_t p) {
    if (p) CVPixelBufferRelease((CVPixelBufferRef)(uintptr_t)p);
}

uint32_t lr_video_frames(void) {
    os_unfair_lock_lock(&lock);
    uint32_t n = frames;
    os_unfair_lock_unlock(&lock);
    return n;
}

void lr_video_close(void) {
    close_session();
    lr_video_release(lr_video_take());
}
