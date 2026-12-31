// Vision: describes a decoded game picture every second or so, for telling whether the character is on a bike, on foot
// or in a car. That is decided in Blood. The pictures are the decoder's own buffers and are never copied or saved.
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <Vision/Vision.h>
#include <os/lock.h>
#include <stdatomic.h>
#include <stdint.h>
#include <time.h>

enum { PRINT = 768 };

typedef struct {
    uint64_t number;
    double person; // Height of the tallest person in the middle, as a share of the picture. 0 without one.
    double ms, cpu_ms; // What this look took.
    float print[PRINT]; // Pictures that look alike have prints that point the same way.
} Look;

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static Look newest;
static bool fresh;
static _Atomic uint64_t every_ns, next_ns;
static atomic_bool busy;

static void look(CVPixelBufferRef picture) {
    uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), cpu = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID);
    VNGenerateImageFeaturePrintRequest *print = [VNGenerateImageFeaturePrintRequest new];
    // Saved prints only compare with prints of the same revision.
    print.revision = VNGenerateImageFeaturePrintRequestRevision2;
    // The character or vehicle is in the middle. Map, prompts and most scenery stay outside.
    print.regionOfInterest = CGRectMake(0.25, 0.05, 0.5, 0.8);
    print.imageCropAndScaleOption = VNImageCropAndScaleOptionScaleFill;
    VNDetectHumanRectanglesRequest *people = [VNDetectHumanRectanglesRequest new];
    people.upperBodyOnly = NO;
    VNImageRequestHandler *vision = [[VNImageRequestHandler alloc] initWithCVPixelBuffer:picture options:@{}];
    if (![vision performRequests:@[print, people] error:nil]) return;
    VNFeaturePrintObservation *found = (VNFeaturePrintObservation *)print.results.firstObject;
    if (found.elementType != VNElementTypeFloat || found.elementCount != PRINT) return;
    double tallest = 0;
    for (VNDetectedObjectObservation *p in people.results) {
        CGRect b = p.boundingBox;
        if (CGRectGetMinX(b) < 0.62 && CGRectGetMaxX(b) > 0.38) tallest = fmax(tallest, b.size.height);
    }
    os_unfair_lock_lock(&lock);
    newest.number++;
    newest.person = tallest;
    memcpy(newest.print, found.data.bytes, sizeof newest.print);
    newest.ms = (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1e6;
    newest.cpu_ms = (clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu) / 1e6;
    fresh = true;
    os_unfair_lock_unlock(&lock);
}

// Every decoded picture passes here. Nearly always this is a comparison and nothing else.
void lr_scene_offer(CVPixelBufferRef picture) {
    uint64_t every = atomic_load_explicit(&every_ns, memory_order_relaxed);
    if (!every) return;
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (now < atomic_load_explicit(&next_ns, memory_order_relaxed) || atomic_exchange(&busy, true)) return;
    atomic_store(&next_ns, now + every);
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("scene", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)); });
    CVPixelBufferRetain(picture);
    dispatch_async(queue, ^{
        @autoreleasepool { look(picture); }
        CVPixelBufferRelease(picture);
        atomic_store(&busy, false);
    });
}

// Looks at one picture in this many milliseconds; 0 stops.
void lr_scene_watch(uint32_t every_ms) {
    atomic_store(&every_ns, (uint64_t)every_ms * 1000000);
    atomic_store(&next_ns, 0);
}

// Copies the newest look; false if it was already taken.
bool lr_scene_next(Look *out) {
    os_unfair_lock_lock(&lock);
    bool yes = fresh;
    if (yes) *out = newest;
    fresh = false;
    os_unfair_lock_unlock(&lock);
    return yes;
}
