// AVFoundation: decodes the PS5's Opus packets and plays them. Called from the session thread only.
#import <AVFoundation/AVFoundation.h>
#include <stdatomic.h>
#include <stdint.h>

static AVAudioEngine *engine;
static AVAudioPlayerNode *player;
static AVAudioConverter *decoder;
static AVAudioFormat *opus, *pcm;
static atomic_int queued;

// Start once this many 10 ms packets wait, and drop packets beyond the limit so that sound never lags.
enum { START_AT = 3, QUEUE_MAX = 10 };

void lr_audio_close(void) {
    [player stop];
    [engine stop];
    engine = nil;
    player = nil;
    decoder = nil;
    atomic_store(&queued, 0);
}

static bool open_audio(uint32_t rate, uint32_t channels, uint32_t frame_size) {
    AudioStreamBasicDescription d = {.mSampleRate = rate, .mFormatID = kAudioFormatOpus, .mFramesPerPacket = frame_size, .mChannelsPerFrame = channels};
    opus = [[AVAudioFormat alloc] initWithStreamDescription:&d];
    pcm = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:channels];
    if (!opus || !pcm) return false;
    decoder = [[AVAudioConverter alloc] initFromFormat:opus toFormat:pcm];
    engine = [AVAudioEngine new];
    player = [AVAudioPlayerNode new];
    if (!decoder) return false;
    [engine attachNode:player];
    [engine connect:player to:engine.mainMixerNode format:pcm];
    return [engine startAndReturnError:nil];
}

bool lr_audio_play(const uint8_t *data, size_t n, uint32_t rate, uint32_t channels, uint32_t frame_size) {
    @autoreleasepool {
        if (!engine && !open_audio(rate, channels, frame_size)) return false;
        // The output device changed: the engine stops itself and has to be started again.
        if (!engine.isRunning) {
            atomic_store(&queued, 0);
            if (![engine startAndReturnError:nil]) return false;
        }
        AVAudioCompressedBuffer *in = [[AVAudioCompressedBuffer alloc] initWithFormat:opus packetCapacity:1 maximumPacketSize:n];
        memcpy(in.data, data, n);
        in.byteLength = (AVAudioPacketCount)n;
        in.packetCount = 1;
        in.packetDescriptions[0] = (AudioStreamPacketDescription){0, 0, (UInt32)n};
        AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:pcm frameCapacity:frame_size * 2];
        __block bool given = false;
        NSError *error = nil;
        AVAudioConverterOutputStatus s = [decoder convertToBuffer:out error:&error withInputFromBlock:^(AVAudioPacketCount want, AVAudioConverterInputStatus *status) {
            *status = given ? AVAudioConverterInputStatus_NoDataNow : AVAudioConverterInputStatus_HaveData;
            AVAudioBuffer *next = given ? nil : in;
            given = true;
            return next;
        }];
        if (s == AVAudioConverterOutputStatus_Error) return false;
        if (out.frameLength == 0 || atomic_load(&queued) >= QUEUE_MAX) return true;
        int waiting = atomic_fetch_add(&queued, 1) + 1;
        [player scheduleBuffer:out completionHandler:^{
            if (atomic_load(&queued) > 0) atomic_fetch_sub(&queued, 1);
        }];
        if (!player.isPlaying && waiting >= START_AT) [player play];
        return true;
    }
}
