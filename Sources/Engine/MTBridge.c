#include "MTBridge.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdatomic.h>

typedef struct { float x, y; } mtPoint;
typedef struct { mtPoint pos, vel; } mtReadout;
typedef struct {
    int frame;
    double timestamp;
    int identifier, state, fingerID, handID;
    mtReadout normalized;
    float size;
    int zero1;
    float angle, majorAxis, minorAxis;
    mtReadout mm;
    int zero2[2];
    float unk2;
} MTFinger;

typedef void *MTDeviceRef;
typedef int (*MTContactCallback)(MTDeviceRef, MTFinger *, int, double, int);

static CFMutableArrayRef (*pCreateList)(void);
static void (*pRegister)(MTDeviceRef, MTContactCallback);
static void (*pUnregister)(MTDeviceRef, MTContactCallback);
static int (*pStart)(MTDeviceRef, int);
static int (*pStop)(MTDeviceRef);
static bool (*pIsBuiltIn)(MTDeviceRef);
static int (*pGetFamilyID)(MTDeviceRef, int *);
static int (*pGetDims)(MTDeviceRef, int *, int *);
static io_service_t (*pGetService)(MTDeviceRef);
static int (*pGetDeviceID)(MTDeviceRef, uint64_t *);
static CFTypeRef (*pCreateActuator)(uint64_t);
static int (*pOpenActuator)(CFTypeRef);
static int (*pCloseActuator)(CFTypeRef);
static int (*pActuate)(CFTypeRef, int32_t, uint32_t, float, float);

static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static CFMutableArrayRef gDevices;
static MTBTouchHandler gHandler;
static int gLoadState; // 0 = not tried, 1 = ok, -1 = failed

#define MTB_MAX_TOUCHES 32
#define MTB_MAX_DEVICES 8

// One per device, opened on its first tick.
static pthread_mutex_t gActuatorLock = PTHREAD_MUTEX_INITIALIZER;
static struct { uint64_t device; CFTypeRef actuator; } gActuators[MTB_MAX_DEVICES];
// Set by MTBStop, which runs on the main thread and can't wait for a slow first tick: the next tick closes them.
static atomic_bool gActuatorsStale;

static bool load(void) {
    if (gLoadState) return gLoadState > 0;
    gLoadState = -1;
    void *h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    if (!h) return false;
    pCreateList = dlsym(h, "MTDeviceCreateList");
    pRegister = dlsym(h, "MTRegisterContactFrameCallback");
    pUnregister = dlsym(h, "MTUnregisterContactFrameCallback");
    pStart = dlsym(h, "MTDeviceStart");
    pStop = dlsym(h, "MTDeviceStop");
    pIsBuiltIn = dlsym(h, "MTDeviceIsBuiltIn");
    pGetFamilyID = dlsym(h, "MTDeviceGetFamilyID");
    pGetDims = dlsym(h, "MTDeviceGetSensorSurfaceDimensions");
    pGetService = dlsym(h, "MTDeviceGetService");
    pGetDeviceID = dlsym(h, "MTDeviceGetDeviceID");
    pCreateActuator = dlsym(h, "MTActuatorCreateFromDeviceID");
    pOpenActuator = dlsym(h, "MTActuatorOpen");
    pCloseActuator = dlsym(h, "MTActuatorClose");
    pActuate = dlsym(h, "MTActuatorActuate");
    if (!pCreateList || !pRegister || !pStart) return false;
    gLoadState = 1;
    return true;
}

static int contactCallback(MTDeviceRef dev, MTFinger *fingers, int count, double ts, int frame) {
    (void)frame;
    pthread_mutex_lock(&gLock);
    MTBTouchHandler handler = gHandler;
    int32_t index = -1;
    if (gDevices) {
        CFIndex n = CFArrayGetCount(gDevices);
        for (CFIndex i = 0; i < n; i++) {
            if (CFArrayGetValueAtIndex(gDevices, i) == dev) { index = (int32_t)i; break; }
        }
    }
    pthread_mutex_unlock(&gLock);
    if (!handler || index < 0) return 0;

    MTBTouch buf[MTB_MAX_TOUCHES];
    int n = count < MTB_MAX_TOUCHES ? count : MTB_MAX_TOUCHES;
    for (int i = 0; i < n; i++) {
        buf[i].identifier = fingers[i].identifier;
        buf[i].state = fingers[i].state;
        buf[i].x = fingers[i].normalized.pos.x;
        buf[i].y = fingers[i].normalized.pos.y;
        buf[i].size = fingers[i].size;
        buf[i].angle = fingers[i].angle;
    }
    handler(index, buf, n, ts);
    return 0;
}

bool MTBAvailable(void) { return load(); }

int32_t MTBStart(MTBTouchHandler handler) {
    if (!load()) return -1;
    MTBStop();
    CFMutableArrayRef list = pCreateList();
    if (!list) return 0;
    pthread_mutex_lock(&gLock);
    gDevices = list;
    gHandler = handler;
    pthread_mutex_unlock(&gLock);
    CFIndex n = CFArrayGetCount(list);
    for (CFIndex i = 0; i < n; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        pRegister(dev, contactCallback);
        pStart(dev, 0);
    }
    return (int32_t)n;
}

/// Frees the slot for `device`, or for any when it's 0.
static void resetActuator(int32_t slot, uint64_t device) {
    if (gActuators[slot].actuator) {
        pCloseActuator(gActuators[slot].actuator);
        CFRelease(gActuators[slot].actuator);
    }
    gActuators[slot].actuator = NULL;
    gActuators[slot].device = device;
}

static bool openActuator(int32_t slot) {
    CFTypeRef actuator = pCreateActuator(gActuators[slot].device);
    if (!actuator) return false;
    if (pOpenActuator(actuator) != 0) {
        CFRelease(actuator);
        return false;
    }
    gActuators[slot].actuator = actuator;
    return true;
}

bool MTBTick(uint64_t device, int32_t pattern) {
    if (!load() || !pCreateActuator || !pOpenActuator || !pCloseActuator || !pActuate) return false;
    if (!device) return false;
    pthread_mutex_lock(&gActuatorLock);
    if (atomic_exchange(&gActuatorsStale, false)) {
        for (int32_t i = 0; i < MTB_MAX_DEVICES; i++) resetActuator(i, 0);
    }
    int32_t slot = 0; // this device's, or else the first free one, or else the last
    while (slot < MTB_MAX_DEVICES - 1 && gActuators[slot].device && gActuators[slot].device != device) slot++;
    bool ok = gActuators[slot].device == device && gActuators[slot].actuator
        && pActuate(gActuators[slot].actuator, pattern, 0, 0, 0) == 0;
    if (!ok) {
        resetActuator(slot, device); // stale, e.g. after the trackpad slept: open it again
        ok = openActuator(slot) && pActuate(gActuators[slot].actuator, pattern, 0, 0, 0) == 0;
    }
    pthread_mutex_unlock(&gActuatorLock);
    return ok;
}

void MTBStop(void) {
    pthread_mutex_lock(&gLock);
    CFMutableArrayRef list = gDevices;
    gDevices = NULL;
    gHandler = NULL;
    pthread_mutex_unlock(&gLock);
    // A device that's connected again needs a new one.
    atomic_store(&gActuatorsStale, true);
    if (!list) return;
    CFIndex n = CFArrayGetCount(list);
    for (CFIndex i = 0; i < n; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (pUnregister) pUnregister(dev, contactCallback);
        if (pStop) pStop(dev);
    }
    // The old list is intentionally not released: MultitouchSupport may still be
    // delivering a final frame on its own thread. Rescans are rare, so the leak is tiny.
}

int32_t MTBDeviceCount(void) {
    pthread_mutex_lock(&gLock);
    int32_t n = gDevices ? (int32_t)CFArrayGetCount(gDevices) : 0;
    pthread_mutex_unlock(&gLock);
    return n;
}

int32_t MTBProbeDeviceCount(void) {
    if (!load()) return -1;
    CFMutableArrayRef list = pCreateList();
    if (!list) return 0;
    int32_t n = (int32_t)CFArrayGetCount(list);
    CFRelease(list);
    return n;
}

bool MTBGetDeviceInfo(int32_t index, MTBDeviceInfo *out) {
    if (!out) return false;
    pthread_mutex_lock(&gLock);
    bool ok = gDevices && index >= 0 && index < CFArrayGetCount(gDevices);
    if (ok) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(gDevices, index);
        int family = 0, w = 0, h = 0;
        if (pGetFamilyID) pGetFamilyID(dev, &family);
        if (pGetDims) pGetDims(dev, &w, &h);
        out->index = index;
        out->builtIn = pIsBuiltIn ? pIsBuiltIn(dev) : false;
        out->familyID = family;
        out->width = w;
        out->height = h;
        // Its pointer events carry the multitouch device's own registry ID as their sender.
        out->senderID = 0;
        io_service_t service = pGetService ? pGetService(dev) : 0;
        if (service) IORegistryEntryGetRegistryEntryID(service, &out->senderID);
        out->deviceID = 0;
        if (pGetDeviceID) pGetDeviceID(dev, &out->deviceID);
    }
    pthread_mutex_unlock(&gLock);
    return ok;
}
