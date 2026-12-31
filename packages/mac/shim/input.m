// GameController: the state of a real controller and of held keys, plus keeping the display awake.
// Called from the main thread.
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#include <stdint.h>

typedef struct {
    uint32_t buttons;
    float l2, r2, left_x, left_y, right_x, right_y;
} PadState;

// Fills in the first controller's state; false when none is connected. The bits are those of `pad`.
bool lr_pad_read(PadState *out) {
    GCController.shouldMonitorBackgroundEvents = NO;
    GCExtendedGamepad *g = nil;
    for (GCController *c in GCController.controllers) if ((g = c.extendedGamepad)) break;
    if (!g) return false;
    GCControllerButtonInput *touchpad = nil;
    if ([g isKindOfClass:GCDualSenseGamepad.class]) touchpad = ((GCDualSenseGamepad *)g).touchpadButton;
    GCControllerButtonInput *all[16] = {
        g.buttonA, g.buttonB, g.buttonX, g.buttonY, g.dpad.left, g.dpad.right, g.dpad.up, g.dpad.down,
        g.leftShoulder, g.rightShoulder, g.leftThumbstickButton, g.rightThumbstickButton,
        g.buttonMenu, g.buttonOptions, touchpad, g.buttonHome,
    };
    out->buttons = 0;
    for (int i = 0; i < 16; i++) if (all[i].isPressed) out->buttons |= 1u << i;
    out->l2 = g.leftTrigger.value;
    out->r2 = g.rightTrigger.value;
    out->left_x = g.leftThumbstick.xAxis.value;
    out->left_y = g.leftThumbstick.yAxis.value;
    out->right_x = g.rightThumbstick.xAxis.value;
    out->right_y = g.rightThumbstick.yAxis.value;
    return true;
}

// Whether the key with this USB HID code is held.
bool lr_key_held(uint32_t code) {
    return [GCKeyboard.coalescedKeyboard.keyboardInput buttonForKeyCode:code].isPressed;
}

// Nobody touches the mouse on a bike, so the display would go to sleep.
void lr_keep_awake(bool on) {
    static id activity;
    if (on && !activity) {
        activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityIdleDisplaySleepDisabled | NSActivityUserInitiated reason:@"Ryding"];
    } else if (!on && activity) {
        [NSProcessInfo.processInfo endActivity:activity];
        activity = nil;
    }
}
