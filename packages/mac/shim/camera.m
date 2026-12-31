// AVFoundation and Vision: where the ryder's shoulders, head and, if asked, finger joints are. Pictures never leave this file
// except as a preview for the window; the steering is worked out in Blood.
#import <AVFoundation/AVFoundation.h>
#import <Vision/Vision.h>
#include <os/lock.h>
#include <stdint.h>

enum { CAM_OFF, CAM_ASKING, CAM_DENIED, CAM_MISSING, CAM_ON };

// Points are 0...1 with y upwards; a confidence of 0 means not seen.
typedef struct {
    uint64_t number;
    double left[3], right[3], head[3];
    double face_left[3], face_right[3];
    double aspect;
} Pose;

// Up to two hands. Each is the wrist, then thumb, index, middle, ring and little finger from the palm to the tip.
typedef struct {
    uint64_t number;
    uint64_t count;
    double joints[2][21][3];
} Hands;

@interface Eye : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@end

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static Eye *eye;
static AVCaptureSession *session;
static dispatch_queue_t queue;
static int state;
static bool wanted;
static Pose pose;
static Hands hands;
static bool watch_hands;
static CVPixelBufferRef preview;

static void set_state(int s) {
    os_unfair_lock_lock(&lock);
    state = s;
    os_unfair_lock_unlock(&lock);
}

static void body_point(VNHumanBodyPoseObservation *o, VNHumanBodyPoseObservationJointName name, double out[3]) {
    VNRecognizedPoint *p = [o recognizedPointForJointName:name error:nil];
    if (!p) return;
    out[0] = p.location.x;
    out[1] = p.location.y;
    out[2] = p.confidence;
}

static void find_hands(VNImageRequestHandler *vision, Hands *out) {
    VNHumanHandPoseObservationJointName names[21] = {
        VNHumanHandPoseObservationJointNameWrist,
        VNHumanHandPoseObservationJointNameThumbCMC, VNHumanHandPoseObservationJointNameThumbMP,
        VNHumanHandPoseObservationJointNameThumbIP, VNHumanHandPoseObservationJointNameThumbTip,
        VNHumanHandPoseObservationJointNameIndexMCP, VNHumanHandPoseObservationJointNameIndexPIP,
        VNHumanHandPoseObservationJointNameIndexDIP, VNHumanHandPoseObservationJointNameIndexTip,
        VNHumanHandPoseObservationJointNameMiddleMCP, VNHumanHandPoseObservationJointNameMiddlePIP,
        VNHumanHandPoseObservationJointNameMiddleDIP, VNHumanHandPoseObservationJointNameMiddleTip,
        VNHumanHandPoseObservationJointNameRingMCP, VNHumanHandPoseObservationJointNameRingPIP,
        VNHumanHandPoseObservationJointNameRingDIP, VNHumanHandPoseObservationJointNameRingTip,
        VNHumanHandPoseObservationJointNameLittleMCP, VNHumanHandPoseObservationJointNameLittlePIP,
        VNHumanHandPoseObservationJointNameLittleDIP, VNHumanHandPoseObservationJointNameLittleTip,
    };
    VNDetectHumanHandPoseRequest *request = [VNDetectHumanHandPoseRequest new];
    request.maximumHandCount = 2;
    [vision performRequests:@[request] error:nil];
    for (VNHumanHandPoseObservation *h in request.results) {
        if (out->count == 2) break;
        for (int i = 0; i < 21; i++) {
            VNRecognizedPoint *p = [h recognizedPointForJointName:names[i] error:nil];
            if (!p) continue;
            double *to = out->joints[out->count][i];
            to[0] = p.location.x;
            to[1] = p.location.y;
            to[2] = p.confidence;
        }
        out->count++;
    }
}

static void eye_point(VNFaceObservation *f, VNFaceLandmarkRegion2D *r, double out[3]) {
    if (!r.pointCount) return;
    double x = 0, y = 0;
    for (NSUInteger i = 0; i < r.pointCount; i++) {
        x += r.normalizedPoints[i].x;
        y += r.normalizedPoints[i].y;
    }
    out[0] = f.boundingBox.origin.x + x / r.pointCount * f.boundingBox.size.width;
    out[1] = f.boundingBox.origin.y + y / r.pointCount * f.boundingBox.size.height;
    out[2] = f.confidence;
}

@implementation Eye
- (void)captureOutput:(AVCaptureOutput *)o didOutputSampleBuffer:(CMSampleBufferRef)sample fromConnection:(AVCaptureConnection *)c {
    CVPixelBufferRef image = CMSampleBufferGetImageBuffer(sample);
    if (!image) return;
    VNDetectHumanBodyPoseRequest *body = [VNDetectHumanBodyPoseRequest new];
    VNDetectFaceLandmarksRequest *face = [VNDetectFaceLandmarksRequest new];
    VNImageRequestHandler *vision = [[VNImageRequestHandler alloc] initWithCVPixelBuffer:image options:@{}];
    [vision performRequests:@[body] error:nil];
    Pose p = {0};
    p.aspect = (double)CVPixelBufferGetWidth(image) / CVPixelBufferGetHeight(image);
    if (body.results.count) {
        VNHumanBodyPoseObservation *b = body.results[0];
        body_point(b, VNHumanBodyPoseObservationJointNameLeftShoulder, p.left);
        body_point(b, VNHumanBodyPoseObservationJointNameRightShoulder, p.right);
        body_point(b, VNHumanBodyPoseObservationJointNameNose, p.head);
    }
    // The face is slower to find, so look for it only when the shoulders are out of view.
    if (p.left[2] < 0.3 || p.right[2] < 0.3) {
        [vision performRequests:@[face] error:nil];
        if (face.results.count) {
            VNFaceObservation *f = face.results[0];
            eye_point(f, f.landmarks.leftEye, p.face_left);
            eye_point(f, f.landmarks.rightEye, p.face_right);
        }
    }
    os_unfair_lock_lock(&lock);
    bool fingers = watch_hands;
    os_unfair_lock_unlock(&lock);
    Hands found = {0};
    if (fingers) find_hands(vision, &found);
    os_unfair_lock_lock(&lock);
    p.number = pose.number + 1;
    pose = p;
    found.number = p.number;
    hands = found;
    CVPixelBufferRef old = preview;
    preview = CVPixelBufferRetain(image);
    os_unfair_lock_unlock(&lock);
    if (old) CVPixelBufferRelease(old);
}
@end

static void open_camera(void) {
    if (!wanted || session) return;
    AVCaptureDevice *device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    AVCaptureDeviceInput *input = device ? [AVCaptureDeviceInput deviceInputWithDevice:device error:nil] : nil;
    if (!input) {
        set_state(CAM_MISSING);
        return;
    }
    AVCaptureSession *s = [AVCaptureSession new];
    AVCaptureVideoDataOutput *output = [AVCaptureVideoDataOutput new];
    output.videoSettings = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferMetalCompatibilityKey: @YES,
        (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
    };
    output.alwaysDiscardsLateVideoFrames = YES;
    [output setSampleBufferDelegate:eye queue:dispatch_queue_create("com.peerrich.LeonidaRyder.vision", NULL)];
    if ([s canSetSessionPreset:AVCaptureSessionPreset640x480]) s.sessionPreset = AVCaptureSessionPreset640x480;
    if (![s canAddInput:input] || ![s canAddOutput:output]) {
        set_state(CAM_MISSING);
        return;
    }
    [s addInput:input];
    [s addOutput:output];
    [s startRunning];
    session = s;
    set_state(CAM_ON);
}

// The first call asks the user for permission.
void lr_cam_run(bool on) {
    if (!queue) {
        if (!on) return;
        queue = dispatch_queue_create("com.peerrich.LeonidaRyder.camera", NULL);
        eye = [Eye new];
    }
    if (on) set_state(CAM_ASKING);
    dispatch_async(queue, ^{
        wanted = on;
        if (!on) {
            [session stopRunning];
            session = nil;
            set_state(CAM_OFF);
            return;
        }
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(queue, ^{
                if (granted) open_camera();
                else set_state(CAM_DENIED);
            });
        }];
    });
}

int32_t lr_cam_state(void) {
    os_unfair_lock_lock(&lock);
    int s = state;
    os_unfair_lock_unlock(&lock);
    return s;
}

void lr_cam_pose(Pose *out) {
    os_unfair_lock_lock(&lock);
    *out = pose;
    os_unfair_lock_unlock(&lock);
}

// Looking for hands costs time, so it only happens on request.
void lr_cam_watch_hands(bool on) {
    os_unfair_lock_lock(&lock);
    watch_hands = on;
    os_unfair_lock_unlock(&lock);
}

void lr_cam_hands(Hands *out) {
    os_unfair_lock_lock(&lock);
    *out = hands;
    os_unfair_lock_unlock(&lock);
}

// The newest preview picture not taken yet, or 0. The caller releases it with lr_video_release.
uint64_t lr_cam_take(void) {
    os_unfair_lock_lock(&lock);
    CVPixelBufferRef p = preview;
    preview = NULL;
    os_unfair_lock_unlock(&lock);
    return (uint64_t)(uintptr_t)p;
}
