// Runs the scene shim on pictures the size of a PS5 stream and says what a look costs. With picture files as
// arguments it prints each one's print and the height of the person in the middle instead.
#include "../shim/scene.m"
#import <AppKit/AppKit.h>
#include <sys/resource.h>

static CVPixelBufferRef picture(NSString *file) {
    CVPixelBufferRef b = NULL;
    CVPixelBufferCreate(NULL, 1920, 1080, kCVPixelFormatType_32BGRA, (__bridge CFDictionaryRef)@{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}, (id)kCVPixelBufferMetalCompatibilityKey: @YES}, &b);
    CVPixelBufferLockBaseAddress(b, 0);
    uint8_t *p = CVPixelBufferGetBaseAddress(b);
    size_t row = CVPixelBufferGetBytesPerRow(b);
    if (file) {
        NSImage *image = [[NSImage alloc] initWithContentsOfFile:file];
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef c = CGBitmapContextCreate(p, 1920, 1080, 8, row, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGContextDrawImage(c, CGRectMake(0, 0, 1920, 1080), [image CGImageForProposedRect:NULL context:nil hints:nil]);
        CGContextRelease(c);
        CGColorSpaceRelease(rgb);
    } else {
        for (size_t y = 0; y < 1080; y++) for (size_t x = 0; x < 1920; x++) {
            uint8_t *q = p + y * row + x * 4;
            q[0] = x / 8; q[1] = y / 5; q[2] = (x / 64 + y / 64) % 2 * 200; q[3] = 255;
        }
    }
    CVPixelBufferUnlockBaseAddress(b, 0);
    return b;
}

static bool wait_for(Look *out) {
    for (int i = 0; i < 20000; i++) { if (lr_scene_next(out)) return true; usleep(500); }
    return false;
}

// Of the whole program, as Vision has threads of its own.
static double processor_ms(void) {
    struct rusage u;
    getrusage(RUSAGE_SELF, &u);
    return (u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1e3 + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e3;
}

static int by_size(const void *a, const void *b) { double d = *(double *)a - *(double *)b; return d < 0 ? -1 : d > 0; }

int main(int argc, char **argv) {
    @autoreleasepool {
        static Look l;
        lr_scene_watch(1);
        for (int i = 1; i < argc; i++) {
            CVPixelBufferRef b = picture(@(argv[i]));
            while (atomic_load(&busy)) usleep(100);
            usleep(1500);
            lr_scene_offer(b);
            if (!wait_for(&l)) return 1;
            printf("%s %.3f", argv[i], l.person);
            for (int k = 0; k < PRINT; k++) printf(" %.5f", l.print[k]);
            printf("\n");
            CVPixelBufferRelease(b);
        }
        if (argc > 1) return 0;
        CVPixelBufferRef b = picture(nil);
        double ms[41], cpu = 0;
        for (int i = 0; i < 41; i++) {
            while (atomic_load(&busy)) usleep(100);
            usleep(50000);
            lr_scene_offer(b);
            if (!wait_for(&l)) { puts("No look\nFAILED"); return 1; }
            ms[i] = l.ms;
            if (i == 0) cpu = processor_ms();
        }
        printf("First look: %.0f ms\n", ms[0]);
        double after = processor_ms();
        qsort(ms + 1, 40, sizeof *ms, by_size);
        printf("Each look: %.1f ms in the background, %.1f ms of processor time\n", ms[20], (after - cpu) / 40);
        // Stopped, or not yet time: the cost for every decoded picture.
        lr_scene_watch(0);
        uint64_t t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        for (int i = 0; i < 1000000; i++) lr_scene_offer(b);
        printf("Switched off: %.1f ns for each game picture\n", (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - t) / 1e6);
        usleep(50000);
        bool quiet = !lr_scene_next(&l);
        puts(quiet && ms[20] < 200 ? "ok" : "FAILED");
        return !quiet || ms[20] >= 200;
    }
}
