// Checks haptic ticks against trackpads made up here, so nothing vibrates. Run with Scripts/check-edge-sliders.sh.
#include "../Sources/Engine/MTBridge.c"
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#define CHECK(x) do { if (!(x)) { fprintf(stderr, "check-ticks.c:%d: %s\n", __LINE__, #x); exit(1); } } while (0)

// A made-up trackpad is its device ID, and so is its actuator.
static uint64_t gConnected[2], gTicked;
static int gOpened, gClosed;
static dispatch_semaphore_t gOpening, gMayOpen; // while set, opening an actuator waits

static CFMutableArrayRef createList(void) {
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, NULL);
    for (int i = 0; i < 2; i++) if (gConnected[i]) CFArrayAppendValue(list, (void *)gConnected[i]);
    return list;
}
static void registerCallback(MTDeviceRef dev, MTContactCallback callback) { (void)dev; (void)callback; }
static int start(MTDeviceRef dev, int mode) { (void)dev; (void)mode; return 0; }
static int getDeviceID(MTDeviceRef dev, uint64_t *id) { *id = (uint64_t)dev; return 0; }
static CFTypeRef createActuator(uint64_t id) {
    return id == gConnected[0] || id == gConnected[1] ? CFNumberCreate(NULL, kCFNumberSInt64Type, &id) : NULL;
}
static int openIt(CFTypeRef actuator) {
    (void)actuator;
    if (gOpening) {
        dispatch_semaphore_signal(gOpening);
        dispatch_semaphore_wait(gMayOpen, DISPATCH_TIME_FOREVER);
    }
    gOpened++;
    return 0;
}
static int closeIt(CFTypeRef actuator) { (void)actuator; gClosed++; return 0; }
static int actuate(CFTypeRef actuator, int32_t pattern, uint32_t a, float b, float c) {
    (void)pattern; (void)a; (void)b; (void)c;
    return CFNumberGetValue(actuator, kCFNumberSInt64Type, &gTicked) ? 0 : 1;
}
static void handler(int32_t index, const MTBTouch *touches, int32_t count, double time) {
    (void)index; (void)touches; (void)count; (void)time;
}
static void connect(uint64_t first, uint64_t second) {
    gConnected[0] = first;
    gConnected[1] = second;
    MTBStart(handler);
}

int main(void) {
    alarm(10); // ends the check if something waits forever
    pCreateList = createList; pRegister = registerCallback; pStart = start; pGetDeviceID = getDeviceID;
    pCreateActuator = createActuator; pOpenActuator = openIt; pCloseActuator = closeIt; pActuate = actuate;
    gLoadState = 1;

    // Opened once, however many ticks follow, and again once the trackpads were listed again.
    connect(7, 0);
    CHECK(MTBTick(7, 1) && MTBTick(7, 1) && gTicked == 7 && gOpened == 1 && gClosed == 0);
    connect(7, 0);
    CHECK(MTBTick(7, 1) && gOpened == 2 && gClosed == 1);

    // Listing them again doesn't wait for a tick that's still opening one: that would hold up the pointer.
    connect(7, 0);
    gOpening = dispatch_semaphore_create(0);
    gMayOpen = dispatch_semaphore_create(0);
    dispatch_group_t tick = dispatch_group_create();
    dispatch_group_async(tick, dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{ MTBTick(7, 1); });
    dispatch_semaphore_wait(gOpening, DISPATCH_TIME_FOREVER);
    connect(7, 0); // hangs if it waits
    dispatch_semaphore_signal(gMayOpen);
    dispatch_group_wait(tick, DISPATCH_TIME_FOREVER);
    gOpening = NULL;

    // A tick stays with its trackpad when another one takes its place in the list, and is dropped when it's gone.
    connect(7, 8);
    CHECK(MTBTick(7, 1) && gTicked == 7 && MTBTick(8, 1) && gTicked == 8);
    connect(8, 7);
    MTBDeviceInfo info;
    CHECK(MTBGetDeviceInfo(0, &info) && info.deviceID == 8 && MTBGetDeviceInfo(1, &info) && info.deviceID == 7);
    CHECK(MTBTick(7, 1) && gTicked == 7 && MTBTick(8, 1) && gTicked == 8);
    connect(8, 0);
    CHECK(!MTBTick(7, 1) && gTicked == 8 && !MTBTick(0, 1));
    connect(8, 7);
    CHECK(MTBTick(7, 1) && gTicked == 7);

    // More trackpads than there's room for still tick, without leaving the others open.
    for (uint64_t id = 1; id <= 3 * MTB_MAX_DEVICES; id++) {
        gConnected[0] = id;
        CHECK(MTBTick(id, 1) && gTicked == id && gOpened - gClosed <= MTB_MAX_DEVICES);
    }

    puts("Haptic ticks OK");
}
