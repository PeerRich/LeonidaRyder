// Encodes test pictures and sound the way a PS5 sends them and runs them through the shims.
#import <AVFoundation/AVFoundation.h>
#import <VideoToolbox/VideoToolbox.h>

bool lr_video_feed(const uint8_t *d, size_t n, bool header, bool is_hevc);
uint64_t lr_video_take(void);
void lr_video_release(uint64_t p);
uint32_t lr_video_frames(void);
void lr_video_close(void);
bool lr_audio_play(const uint8_t *data, size_t n, uint32_t rate, uint32_t channels, uint32_t frame_size);
void lr_audio_close(void);

static NSMutableData *header, *frame;

static void append_unit(NSMutableData *to, const uint8_t *p, size_t n) {
    [to appendBytes:"\0\0\0\1" length:4];
    [to appendBytes:p length:n];
}

static void encoded(void *a, void *b, OSStatus s, VTEncodeInfoFlags f, CMSampleBufferRef sample) {
    CMFormatDescriptionRef d = CMSampleBufferGetFormatDescription(sample);
    bool hevc = CMFormatDescriptionGetMediaSubType(d) == kCMVideoCodecType_HEVC;
    if (!header) {
        header = [NSMutableData new];
        for (size_t i = 0; i < (hevc ? 3 : 2); i++) {
            const uint8_t *p;
            size_t n;
            if (hevc) CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(d, i, &p, &n, NULL, NULL);
            else CMVideoFormatDescriptionGetH264ParameterSetAtIndex(d, i, &p, &n, NULL, NULL);
            append_unit(header, p, n);
        }
    }
    CMBlockBufferRef block = CMSampleBufferGetDataBuffer(sample);
    size_t size = CMBlockBufferGetDataLength(block);
    NSMutableData *raw = [NSMutableData dataWithLength:size];
    CMBlockBufferCopyDataBytes(block, 0, size, raw.mutableBytes);
    frame = [NSMutableData new];
    for (size_t at = 0; at + 4 <= size;) {
        uint32_t n = CFSwapInt32BigToHost(*(uint32_t *)((uint8_t *)raw.bytes + at));
        append_unit(frame, (uint8_t *)raw.bytes + at + 4, n);
        at += 4 + n;
    }
}

static int check_video(bool hevc) {
    header = nil;
    uint32_t before = lr_video_frames();
    VTCompressionSessionRef enc;
    if (VTCompressionSessionCreate(NULL, 1280, 720, hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264, NULL, NULL, NULL, encoded, NULL, &enc)) return 1;
    VTSessionSetProperty(enc, kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse);
    int blue = 0;
    for (int i = 0; i < 30; i++) {
        CVPixelBufferRef in;
        CVPixelBufferCreate(NULL, 1280, 720, kCVPixelFormatType_32BGRA, NULL, &in);
        CVPixelBufferLockBaseAddress(in, 0);
        uint32_t *px = CVPixelBufferGetBaseAddress(in);
        for (size_t j = 0; j < CVPixelBufferGetBytesPerRow(in) / 4 * 720; j++) px[j] = 0xFF2020E0;
        CVPixelBufferUnlockBaseAddress(in, 0);
        VTCompressionSessionEncodeFrame(enc, in, CMTimeMake(i, 60), kCMTimeInvalid, NULL, NULL, NULL);
        VTCompressionSessionCompleteFrames(enc, kCMTimeInvalid);
        CVPixelBufferRelease(in);
        if (i == 0 && !lr_video_feed(header.bytes, header.length, true, hevc)) return 2;
        if (!lr_video_feed(frame.bytes, frame.length, false, hevc)) return 3;
        usleep(8000);
        uint64_t out = lr_video_take();
        if (out) {
            CVPixelBufferRef p = (CVPixelBufferRef)(uintptr_t)out;
            CVPixelBufferLockBaseAddress(p, kCVPixelBufferLock_ReadOnly);
            blue = ((uint8_t *)CVPixelBufferGetBaseAddress(p))[0];
            CVPixelBufferUnlockBaseAddress(p, kCVPixelBufferLock_ReadOnly);
            lr_video_release(out);
        }
    }
    usleep(50000);
    uint32_t got = lr_video_frames() - before;
    lr_video_close();
    // A truncated frame and noise must not crash the decoder.
    lr_video_feed(frame.bytes, frame.length / 2, false, hevc);
    printf("%s: %u of 30 frames, blue %d (sent 224)\n", hevc ? "H.265" : "H.264", got, blue);
    return got == 30 && abs(blue - 224) < 12 ? 0 : 4;
}

static int check_audio(void) {
    AVAudioFormat *pcm = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
    AudioStreamBasicDescription d = {.mSampleRate = 48000, .mFormatID = kAudioFormatOpus, .mFramesPerPacket = 480, .mChannelsPerFrame = 2};
    AVAudioFormat *opus = [[AVAudioFormat alloc] initWithStreamDescription:&d];
    AVAudioConverter *enc = [[AVAudioConverter alloc] initFromFormat:pcm toFormat:opus];
    int played = 0;
    for (int i = 0; i < 40; i++) {
        AVAudioPCMBuffer *in = [[AVAudioPCMBuffer alloc] initWithPCMFormat:pcm frameCapacity:480];
        in.frameLength = 480;
        // Too quiet to hear.
        for (int c = 0; c < 2; c++) for (int j = 0; j < 480; j++) in.floatChannelData[c][j] = 0.0005 * sin((i * 480 + j) * 0.0576);
        AVAudioCompressedBuffer *out = [[AVAudioCompressedBuffer alloc] initWithFormat:opus packetCapacity:4 maximumPacketSize:1500];
        __block bool given = false;
        [enc convertToBuffer:out error:nil withInputFromBlock:^(AVAudioPacketCount n, AVAudioConverterInputStatus *s) {
            *s = given ? AVAudioConverterInputStatus_NoDataNow : AVAudioConverterInputStatus_HaveData;
            AVAudioBuffer *next = given ? nil : in;
            given = true;
            return next;
        }];
        for (AVAudioPacketCount p = 0; p < out.packetCount; p++) {
            AudioStreamPacketDescription q = out.packetDescriptions[p];
            played += lr_audio_play((uint8_t *)out.data + q.mStartOffset, q.mDataByteSize, 48000, 2, 480);
        }
        usleep(10000);
    }
    lr_audio_close();
    printf("Opus: %d packets played\n", played);
    return played >= 35 ? 0 : 5;
}

int main(void) {
    @autoreleasepool {
        int bad = check_video(false) | check_video(true) | check_audio();
        puts(bad ? "FAILED" : "ok");
        return bad;
    }
}
