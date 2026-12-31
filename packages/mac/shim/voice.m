// AVAudioEngine and the Speech framework: writes down what is said near the microphone, on this Mac only. Which
// words are commands is decided in Blood. Everything runs on the main queue except the microphone's own callback.
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>
#include <os/lock.h>
#include <stdatomic.h>
#include <stdint.h>

enum { MIC_OFF, MIC_ASKING, MIC_DENIED, SPEECH_DENIED, MIC_MISSING, LANGUAGE_MISSING, DICTATION_OFF, MIC_ON };

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<NSData *> *events;
static SFSpeechAudioBufferRecognitionRequest *request; // Guarded by the lock, as the microphone adds to it.
static SFSpeechRecognizer *recognizer;
static SFSpeechRecognitionTask *task;
static AVAudioEngine *mic;
static NSTimer *timer;
static NSString *language;
static NSArray<NSString *> *phrases;
static NSString *text;
static CFAbsoluteTime text_at, phrases_at, retry_at;
static uint64_t number;
static bool wanted, allowed;
static atomic_int state;
static _Atomic float level;

static void emit(uint64_t n, NSString *said) {
    NSString *line = [NSString stringWithFormat:@"%llu\t%@", n, said];
    os_unfair_lock_lock(&lock);
    if (!events) events = [NSMutableArray new];
    if (events.count < 256) [events addObject:[line dataUsingEncoding:NSUTF8StringEncoding]];
    os_unfair_lock_unlock(&lock);
}

static void end_task(void) {
    os_unfair_lock_lock(&lock);
    SFSpeechAudioBufferRecognitionRequest *old = request;
    request = nil;
    os_unfair_lock_unlock(&lock);
    [old endAudio];
    [task cancel];
    task = nil;
    text = nil;
    phrases_at = 0;
}

// Starts a new transcript. Its results carry a new number, and late results of the one before are ignored.
static void begin_task(void) {
    end_task();
    uint64_t mine = ++number;
    SFSpeechAudioBufferRecognitionRequest *r = [SFSpeechAudioBufferRecognitionRequest new];
    // Never sends sound to Apple. Without this the framework would be free to.
    r.requiresOnDeviceRecognition = YES;
    r.shouldReportPartialResults = YES;
    r.addsPunctuation = NO;
    r.contextualStrings = phrases ?: @[];
    task = [recognizer recognitionTaskWithRequest:r resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        if (mine != number) return;
        NSString *said = result.bestTranscription.formattedString;
        if (said.length && ![said isEqualToString:text]) {
            text = said;
            text_at = CFAbsoluteTimeGetCurrent();
            emit(mine, said);
        }
        if (error || result.isFinal) {
            end_task();
            // Silence also ends in an error. The pause keeps a lasting fault from spinning.
            retry_at = CFAbsoluteTimeGetCurrent() + (error ? 0.5 : 0);
            if ([error.domain isEqualToString:@"kLSRErrorDomain"] && error.code == 201) {
                atomic_store(&state, DICTATION_OFF);
                retry_at += 3;
            }
        }
    }];
    os_unfair_lock_lock(&lock);
    request = r;
    os_unfair_lock_unlock(&lock);
}

// One buffer of sound, from the microphone or from the check.
static void hear(AVAudioPCMBuffer *sound) {
    os_unfair_lock_lock(&lock);
    SFSpeechAudioBufferRecognitionRequest *r = request;
    os_unfair_lock_unlock(&lock);
    [r appendAudioPCMBuffer:sound];
    if (!sound.floatChannelData || !sound.frameLength) return;
    double sum = 0;
    for (AVAudioFrameCount i = 0; i < sound.frameLength; i++) {
        float x = sound.floatChannelData[0][i * sound.stride];
        sum += x * x;
    }
    // -60 dB is an empty meter, -10 dB a full one.
    double db = 10 * log10(sum / sound.frameLength + 1e-12);
    atomic_store(&level, (float)fmin(fmax((db + 60) / 50, 0), 1));
}

static void close_mic(void) {
    [mic.inputNode removeTapOnBus:0];
    [mic stop];
    mic = nil;
    atomic_store(&level, 0);
}

static bool open_mic(void) {
    if (![AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio]) return false;
    mic = [AVAudioEngine new];
    AVAudioFormat *format = [mic.inputNode outputFormatForBus:0];
    if (format.sampleRate == 0 || format.channelCount == 0) { mic = nil; return false; }
    [mic.inputNode installTapOnBus:0 bufferSize:1024 format:format block:^(AVAudioPCMBuffer *sound, AVAudioTime *when) { hear(sound); }];
    if ([mic startAndReturnError:nil]) return true;
    close_mic();
    return false;
}

static bool open_language(void) {
    if (!recognizer) recognizer = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:language]];
    if (recognizer.supportsOnDeviceRecognition) return true;
    recognizer = nil;
    return false;
}

// Runs four times a second: starts what is missing, and begins a new transcript after each pause in speaking.
static void tend(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!wanted || !allowed || now < retry_at) return;
    if (!open_language()) { end_task(); close_mic(); atomic_store(&state, LANGUAGE_MISSING); retry_at = now + 3; return; }
    // The engine stops by itself when the microphone changes.
    if (mic && !mic.isRunning) close_mic();
    if (!mic && !open_mic()) { end_task(); atomic_store(&state, MIC_MISSING); retry_at = now + 2; return; }
    bool paused = text && now - text_at > 1.2;
    bool changed = phrases_at && !text && now - phrases_at > 1;
    if (!task || paused || changed) begin_task();
    if (task) atomic_store(&state, MIC_ON);
}

static void ask(void) {
    // macOS ends a program that asks without a reason in its Info.plist.
    if (![NSBundle.mainBundle objectForInfoDictionaryKey:@"NSSpeechRecognitionUsageDescription"]) { atomic_store(&state, SPEECH_DENIED); return; }
    atomic_store(&state, MIC_ASKING);
    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus speech) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!wanted) return;
            if (speech != SFSpeechRecognizerAuthorizationStatusAuthorized) { atomic_store(&state, SPEECH_DENIED); return; }
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!wanted) return;
                    allowed = yes;
                    if (yes) tend(); else atomic_store(&state, MIC_DENIED);
                });
            }];
        });
    }];
}

static NSString *string(const uint8_t *bytes, size_t n) { return [[NSString alloc] initWithBytes:bytes length:n encoding:NSUTF8StringEncoding] ?: @""; }

// Listens in a language such as en-US, with one phrase to expect per line. Call it again to change either.
void lr_voice_listen(const uint8_t *locale, size_t locale_n, const uint8_t *lines, size_t lines_n) {
    NSString *l = string(locale, locale_n);
    phrases = [string(lines, lines_n) componentsSeparatedByString:@"\n"];
    phrases_at = CFAbsoluteTimeGetCurrent();
    if (![l isEqualToString:language]) {
        end_task();
        language = l;
        recognizer = nil;
        retry_at = 0;
    }
    if (wanted) return;
    wanted = true;
    retry_at = 0;
    timer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) { tend(); }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    ask();
}

void lr_voice_stop(void) {
    wanted = false;
    allowed = false;
    [timer invalidate];
    timer = nil;
    number++;
    end_task();
    close_mic();
    atomic_store(&state, MIC_OFF);
}

int32_t lr_voice_state(void) { return atomic_load(&state); }

// How loud it is, from 0 to 1.
float lr_voice_level(void) { return atomic_load(&level); }

// Copies the next transcript into `out`: its number, a tab and all its words so far. 0 when there is none.
size_t lr_voice_next(uint8_t *out, size_t room) {
    os_unfair_lock_lock(&lock);
    NSData *e = events.firstObject;
    if (e) [events removeObjectAtIndex:0];
    os_unfair_lock_unlock(&lock);
    if (e.length > room) return 0;
    if (e) memcpy(out, e.bytes, e.length);
    return e.length;
}
