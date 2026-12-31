// Runs the voice shim on sound files instead of the microphone and prints what it wrote down, one line per file
// with every step of the transcript.
// Usage: check-voice LANGUAGE PHRASES_FILE SOUND...
#include "../shim/voice.m"

static void run(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 4) {
            // Without files: whether it copes with a Mac that has no microphone.
            language = @"en-US";
            wanted = allowed = true;
            tend();
            int32_t s = lr_voice_state();
            printf("Microphone: %s\n", s == MIC_ON ? "listening" : s == MIC_MISSING ? "none found" : s == LANGUAGE_MISSING ? "no speech model" : "FAILED");
            lr_voice_stop();
            return lr_voice_state() != MIC_OFF || (s != MIC_ON && s != MIC_MISSING && s != LANGUAGE_MISSING);
        }
        language = @(argv[1]);
        phrases = [[NSString stringWithContentsOfFile:@(argv[2]) encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"];
        if (!open_language()) { printf("This Mac has no speech model for %s\n", argv[1]); return 3; }
        for (int i = 3; i < argc; i++) {
            AVAudioFile *file = [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:@(argv[i])] error:nil];
            if (!file) { printf("%s cannot be read\n", argv[i]); continue; }
            begin_task();
            AVAudioPCMBuffer *part = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:1024];
            // At the speed of speech, then silence until nothing new has come for a while.
            while ([file readIntoBuffer:part error:nil] && part.frameLength) {
                hear(part);
                run(part.frameLength / file.processingFormat.sampleRate);
                part = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:1024];
            }
            double end = CFAbsoluteTimeGetCurrent();
            AVAudioPCMBuffer *silence = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:1024];
            silence.frameLength = 1024;
            for (int k = 0; k < 1024; k++) silence.floatChannelData[0][k] = 0;
            while (CFAbsoluteTimeGetCurrent() - fmax(end, text_at) < 1.2) { hear(silence); run(1024 / file.processingFormat.sampleRate); }
            uint8_t out[4096];
            size_t n;
            printf("%s", [@(argv[i]).lastPathComponent stringByDeletingPathExtension].UTF8String);
            while ((n = lr_voice_next(out, sizeof out))) printf("\t%.*s", (int)n - (int)((uint8_t *)memchr(out, '\t', n) - out) - 1, (char *)memchr(out, '\t', n) + 1);
            printf("\t%.0f ms after the end\n", text ? (text_at - end) * 1000 : 0.0);
            fflush(stdout);
        }
    }
    return 0;
}
