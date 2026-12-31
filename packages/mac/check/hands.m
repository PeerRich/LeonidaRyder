// Prints the finger joints the webcam shim finds in picture files, scaled to webcam size: one line per hand with
// the file, its aspect and 21 times x, y and confidence. For trying the gesture without a camera.
#include "../shim/camera.m"
#import <AppKit/AppKit.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) {
            // Without files: a grey picture, where there is nobody to find.
            CVPixelBufferRef grey = NULL;
            CVPixelBufferCreate(NULL, 640, 480, kCVPixelFormatType_32BGRA, NULL, &grey);
            CVPixelBufferLockBaseAddress(grey, 0);
            memset(CVPixelBufferGetBaseAddress(grey), 128, CVPixelBufferGetDataSize(grey));
            CVPixelBufferUnlockBaseAddress(grey, 0);
            Hands found = {0};
            find_hands([[VNImageRequestHandler alloc] initWithCVPixelBuffer:grey options:@{}], &found);
            printf("Hands in an empty picture: %llu\n%s\n", found.count, found.count ? "FAILED" : "ok");
            return found.count != 0;
        }
        for (int i = 1; i < argc; i++) {
            NSImage *image = [[NSImage alloc] initWithContentsOfFile:@(argv[i])];
            CGImageRef picture = [image CGImageForProposedRect:NULL context:nil hints:nil];
            if (!picture) { printf("%s cannot be read\n", argv[i]); continue; }
            double aspect = (double)CGImageGetWidth(picture) / CGImageGetHeight(picture);
            size_t h = 480, w = (size_t)(480 * aspect);
            CVPixelBufferRef frame = NULL;
            CVPixelBufferCreate(NULL, w, h, kCVPixelFormatType_32BGRA, (__bridge CFDictionaryRef)@{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}}, &frame);
            CVPixelBufferLockBaseAddress(frame, 0);
            CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
            CGContextRef c = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(frame), w, h, 8, CVPixelBufferGetBytesPerRow(frame), rgb,
                (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
            CGContextDrawImage(c, CGRectMake(0, 0, w, h), picture);
            CGContextRelease(c);
            CGColorSpaceRelease(rgb);
            CVPixelBufferUnlockBaseAddress(frame, 0);
            Hands found = {0};
            CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
            find_hands([[VNImageRequestHandler alloc] initWithCVPixelBuffer:frame options:@{}], &found);
            fprintf(stderr, "%s: %llu hands, %.0f ms\n", argv[i], found.count, (CFAbsoluteTimeGetCurrent() - start) * 1000);
            for (uint64_t n = 0; n < found.count; n++) {
                printf("%s %.3f", argv[i], (double)w / h);
                for (int j = 0; j < 21; j++) printf(" %.4f %.4f %.2f", found.joints[n][j][0], found.joints[n][j][1], found.joints[n][j][2]);
                printf("\n");
            }
            CVPixelBufferRelease(frame);
        }
    }
    return 0;
}
