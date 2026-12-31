// The only native code in Bloodclack: key and mouse events, the sound shortcut, sound output
// and where it goes, the menu bar item.
//
// Privacy: a key or mouse event becomes "down or up" and a left-right position, then it is
// gone. Nothing here stores, logs or sends it, and nothing here opens a network connection.
// The one key that is kept is the shortcut the user picks.

#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#include <fcntl.h>
#include <math.h>
#include <os/lock.h>
#include <pthread.h>
#include <stdatomic.h>
#include <unistd.h>

enum { TRAVELS = 2, SLOTS = 16, MAX_FRAMES = 13000, VOICES = 24, QUEUE = 256 };
enum { DOWN = 0, UP = 1 };
enum { COMMAND_TOGGLE = 1, COMMAND_SHOW = 2, COMMAND_QUIT = 4, KEY_IS_DOWN = 8, SHORTCUT_PICKED = 16, SHORTCUT_KEPT = 32, PANEL_CLICKED = 64, PANEL_LEFT = 128, SHORTCUT_REMOVED = 256, OUTPUTS_CHANGED = 512 };
static const double kSampleRate = 48000.0;
static const UInt32 kBufferFrames = 128;
static const double kIdleSeconds = 20.0;
// A mouse button is smaller and nearer than a key.
static const float kMouseLevel = 0.5f;

// ---- Presses, written by the app and read by the audio thread

typedef struct {
    float pcm[TRAVELS][SLOTS][MAX_FRAMES];
    uint32_t frames[TRAVELS][SLOTS];
    uint32_t count[TRAVELS];
} Bank;

static Bank g_banks[2];
static atomic_int g_live_bank = 0;

static Bank *staged_bank(void) { return &g_banks[1 - atomic_load(&g_live_bank)]; }

void bc_mac_begin_presses(void) {
    staged_bank()->count[DOWN] = 0;
    staged_bank()->count[UP] = 0;
}

void bc_mac_add_press(uint32_t travel, const float *pcm, size_t frames) {
    Bank *bank = staged_bank();
    if (travel >= TRAVELS || bank->count[travel] >= SLOTS) return;
    uint32_t slot = bank->count[travel]++;
    uint32_t n = frames < MAX_FRAMES ? (uint32_t)frames : MAX_FRAMES;
    memcpy(bank->pcm[travel][slot], pcm, n * sizeof(float));
    bank->frames[travel][slot] = n;
}

void bc_mac_use_presses(void) { atomic_store(&g_live_bank, 1 - atomic_load(&g_live_bank)); }

// ---- Sound output

typedef struct { uint8_t travel; float pan, level; } Hit;
typedef struct { float pcm[MAX_FRAMES]; uint32_t frames, at; float left, right; } Voice;

static Hit g_hits[QUEUE];
static atomic_uint g_hit_head = 0, g_hit_tail = 0;
static os_unfair_lock g_hit_lock = OS_UNFAIR_LOCK_INIT;
static Voice g_voices[VOICES];
static uint32_t g_next_voice = 0, g_next_slot[TRAVELS] = {0, 0};
static _Atomic float g_gain = 1.0f, g_width = 0.35f;
static atomic_bool g_on = true, g_running = false;
static bool g_output_ready = false;
static _Atomic double g_last_hit = 0.0;
static os_unfair_lock g_output_lock = OS_UNFAIR_LOCK_INIT;
static AudioUnit g_output;
// The device that `g_output` plays on. Unknown (0) follows the Mac's own choice.
static AudioDeviceID g_device = kAudioObjectUnknown;

static double now_seconds(void) { return CACurrentMediaTime(); }

// The position of a key can give away which key it was, so no hit outlives its use: not in the
// queue, not in a finished voice, and not while there is no output to play it.
static void forget_hits(void) {
    os_unfair_lock_lock(&g_hit_lock);
    memset(g_hits, 0, sizeof g_hits);
    atomic_store(&g_hit_tail, atomic_load(&g_hit_head));
    os_unfair_lock_unlock(&g_hit_lock);
}

static void start_voice(Hit hit) {
    Bank *bank = &g_banks[atomic_load(&g_live_bank)];
    if (bank->count[hit.travel] == 0) return;
    uint32_t slot = g_next_slot[hit.travel]++ % bank->count[hit.travel];
    Voice *voice = &g_voices[g_next_voice++ % VOICES];
    voice->frames = bank->frames[hit.travel][slot];
    memcpy(voice->pcm, bank->pcm[hit.travel][slot], voice->frames * sizeof(float));
    voice->at = 0;
    // Constant power, so a key at the side is as loud as one in the middle.
    float angle = (float)M_PI_4 * (1.0f + hit.pan * atomic_load(&g_width));
    voice->left = cosf(angle) * (float)M_SQRT2 * hit.level;
    voice->right = sinf(angle) * (float)M_SQRT2 * hit.level;
}

// Leaves normal levels alone and rounds off peaks when loud keys overlap.
static float soft_limit(float x) {
    float size = fabsf(x);
    return size <= 0.7f ? x : copysignf(0.7f + 0.3f * tanhf((size - 0.7f) / 0.3f), x);
}

static OSStatus render(void *ctx, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                       UInt32 bus, UInt32 frames, AudioBufferList *out) {
    uint32_t tail = atomic_load(&g_hit_tail);
    while (tail != atomic_load(&g_hit_head)) {
        Hit *hit = &g_hits[tail++ % QUEUE];
        start_voice(*hit);
        *hit = (Hit){0};
    }
    atomic_store(&g_hit_tail, tail);

    float *left = out->mBuffers[0].mData, *right = out->mBuffers[1].mData;
    memset(left, 0, frames * sizeof(float));
    memset(right, 0, frames * sizeof(float));
    for (int v = 0; v < VOICES; v++) {
        Voice *voice = &g_voices[v];
        for (UInt32 i = 0; i < frames && voice->at < voice->frames; i++, voice->at++) {
            left[i] += voice->pcm[voice->at] * voice->left;
            right[i] += voice->pcm[voice->at] * voice->right;
        }
        if (voice->at >= voice->frames) voice->left = voice->right = 0;
    }
    float gain = atomic_load(&g_gain);
    for (UInt32 i = 0; i < frames; i++) {
        left[i] = soft_limit(left[i] * gain);
        right[i] = soft_limit(right[i] * gain);
    }
    return noErr;
}

// Without a device it follows the Mac's output, including when the user changes that.
static bool open_output(AudioDeviceID device) {
    OSType kind = device ? kAudioUnitSubType_HALOutput : kAudioUnitSubType_DefaultOutput;
    AudioComponentDescription want = {kAudioUnitType_Output, kind, kAudioUnitManufacturer_Apple, 0, 0};
    AudioComponent component = AudioComponentFindNext(NULL, &want);
    if (!component || AudioComponentInstanceNew(component, &g_output) != noErr) return false;
    g_device = device;
    if (device) AudioUnitSetProperty(g_output, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, sizeof device);
    AudioStreamBasicDescription format = {
        .mSampleRate = kSampleRate,
        .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
        .mBytesPerPacket = 4, .mFramesPerPacket = 1, .mBytesPerFrame = 4, .mChannelsPerFrame = 2, .mBitsPerChannel = 32,
    };
    AURenderCallbackStruct callback = {render, NULL};
    AudioUnitSetProperty(g_output, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, sizeof format);
    AudioUnitSetProperty(g_output, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback, sizeof callback);
    // A short buffer keeps the delay low. A device that refuses keeps its own size.
    AudioUnitSetProperty(g_output, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &kBufferFrames, sizeof kBufferFrames);
    g_output_ready = AudioUnitInitialize(g_output) == noErr;
    return g_output_ready;
}

static void start_output(void) {
    os_unfair_lock_lock(&g_output_lock);
    if (g_output && !atomic_load(&g_running)) {
        // A Mac that had no output device at launch may have one now.
        if (!g_output_ready) g_output_ready = AudioUnitInitialize(g_output) == noErr;
        atomic_store(&g_running, g_output_ready && AudioOutputUnitStart(g_output) == noErr);
    }
    if (!atomic_load(&g_running)) forget_hits();
    os_unfair_lock_unlock(&g_output_lock);
}

// A running output stops the Mac from sleeping, so it must not outlive the typing.
static void stop_output_when_idle(void) {
    os_unfair_lock_lock(&g_output_lock);
    bool idle = !atomic_load(&g_on) || now_seconds() - atomic_load(&g_last_hit) > kIdleSeconds;
    if (atomic_load(&g_running) && idle) {
        AudioOutputUnitStop(g_output);
        atomic_store(&g_running, false);
        forget_hits();
    }
    os_unfair_lock_unlock(&g_output_lock);
}

static void play(uint8_t travel, float pan, float level) {
    if (!atomic_load(&g_on)) return;
    // Before the hit is queued, so the idle check cannot stop the output and lose it.
    atomic_store(&g_last_hit, now_seconds());
    os_unfair_lock_lock(&g_hit_lock);
    uint32_t head = atomic_load(&g_hit_head);
    if (head - atomic_load(&g_hit_tail) < QUEUE) {
        g_hits[head % QUEUE] = (Hit){travel, pan, level};
        atomic_store(&g_hit_head, head + 1);
    }
    os_unfair_lock_unlock(&g_hit_lock);
    if (!atomic_load(&g_running)) start_output();
}

// ---- Where the sound goes

// A device as the app sees it. Its id is made from the name that macOS keeps for it between
// restarts, so the settings can hold a number and not a hardware address.
typedef struct { AudioDeviceID device; uint64_t id; char name[96]; uint32_t delay_ms; bool is_macs; } Output;
enum { MOST_OUTPUTS = 32 };
static _Atomic uint64_t g_wanted_output = 0;

static bool read_audio(AudioObjectID object, AudioObjectPropertySelector what, AudioObjectPropertyScope scope, void *out, UInt32 size) {
    AudioObjectPropertyAddress address = {what, scope, kAudioObjectPropertyElementMain};
    return AudioObjectGetPropertyData(object, &address, 0, NULL, &size, out) == noErr;
}

static UInt32 audio_number(AudioObjectID object, AudioObjectPropertySelector what, AudioObjectPropertyScope scope) {
    UInt32 value = 0;
    return read_audio(object, what, scope, &value, sizeof value) ? value : 0;
}

static NSString *audio_text(AudioObjectID object, AudioObjectPropertySelector what) {
    CFStringRef text = NULL;
    return read_audio(object, what, kAudioObjectPropertyScopeGlobal, &text, sizeof text) && text ? CFBridgingRelease(text) : @"";
}

static uint64_t id_of(NSString *uid) {
    uint64_t hash = 0xcbf29ce484222325u;
    for (const char *c = uid.UTF8String; *c; c++) hash = (hash ^ (uint8_t)*c) * 0x100000001b3u;
    return hash ? hash : 1;
}

// From the app to the ear, as the device reports it. 0 when a virtual device cannot know.
static uint32_t delay_of(AudioDeviceID device) {
    const AudioObjectPropertyScope out = kAudioObjectPropertyScopeOutput;
    UInt32 transport = audio_number(device, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal);
    if (transport == kAudioDeviceTransportTypeVirtual || transport == kAudioDeviceTransportTypeAggregate) return 0;
    AudioObjectPropertyAddress streams = {kAudioDevicePropertyStreams, out, kAudioObjectPropertyElementMain};
    AudioStreamID first = kAudioObjectUnknown;
    UInt32 size = sizeof first;
    Float64 rate = 0;
    // A device with several streams fills only the first; the rest does not matter here.
    AudioObjectGetPropertyData(device, &streams, 0, NULL, &size, &first);
    if (!read_audio(device, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, &rate, sizeof rate) || rate <= 0) return 0;
    UInt32 frames = audio_number(device, kAudioDevicePropertyLatency, out) + audio_number(device, kAudioDevicePropertySafetyOffset, out) + kBufferFrames;
    if (first) frames += audio_number(first, kAudioStreamPropertyLatency, kAudioObjectPropertyScopeGlobal);
    return (uint32_t)lround(frames * 1000.0 / rate);
}

static uint32_t list_outputs(Output *found) {
    AudioDeviceID devices[64];
    AudioObjectPropertyAddress all = {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    UInt32 size = sizeof devices;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &all, 0, NULL, &size, devices) != noErr) return 0;
    AudioDeviceID macs = audio_number(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal);
    uint32_t count = 0;
    for (UInt32 i = 0; i < size / sizeof *devices && count < MOST_OUTPUTS; i++) {
        if (!audio_number(devices[i], kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput)) continue;
        if (audio_number(devices[i], kAudioDevicePropertyIsHidden, kAudioObjectPropertyScopeGlobal)) continue;
        Output *output = &found[count++];
        *output = (Output){.device = devices[i], .id = id_of(audio_text(devices[i], kAudioDevicePropertyDeviceUID)), .delay_ms = delay_of(devices[i]), .is_macs = devices[i] == macs};
        NSString *name = audio_text(devices[i], kAudioObjectPropertyName);
        [name getBytes:output->name maxLength:sizeof output->name - 1 usedLength:NULL encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0, name.length) remainingRange:NULL];
    }
    return count;
}

// Unknown when the user follows the Mac, or when the picked device is not connected.
static AudioDeviceID wanted_device(void) {
    uint64_t wanted = atomic_load(&g_wanted_output);
    if (!wanted) return kAudioObjectUnknown;
    Output found[MOST_OUTPUTS];
    uint32_t count = list_outputs(found);
    for (uint32_t i = 0; i < count; i++) if (found[i].id == wanted) return found[i].device;
    return kAudioObjectUnknown;
}

static void move_output(void) {
    AudioDeviceID device = wanted_device();
    os_unfair_lock_lock(&g_output_lock);
    if (!g_output || device != g_device) {
        if (g_output) {
            AudioOutputUnitStop(g_output);
            AudioUnitUninitialize(g_output);
            AudioComponentInstanceDispose(g_output);
        }
        g_output = NULL;
        g_output_ready = false;
        atomic_store(&g_running, false);
        forget_hits();
        open_output(device);
    }
    os_unfair_lock_unlock(&g_output_lock);
}

// A wireless device can take a while to answer, so the window does not wait for it.
static dispatch_queue_t output_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("bloodclack.output", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

// 0 follows the Mac. A device that is not connected plays on the Mac's output until it is back.
void bc_mac_use_output(uint64_t id) {
    atomic_store(&g_wanted_output, id);
    dispatch_async(output_queue(), ^{ move_output(); });
}

// The list as of the last look. Main thread only.
static Output g_outputs[MOST_OUTPUTS];
static uint32_t g_output_count = 0;

uint32_t bc_mac_look_for_outputs(void) { return g_output_count = list_outputs(g_outputs); }
uint64_t bc_mac_output_id(uint32_t i) { return i < g_output_count ? g_outputs[i].id : 0; }
uint32_t bc_mac_output_delay(uint32_t i) { return i < g_output_count ? g_outputs[i].delay_ms : 0; }
bool bc_mac_output_is_macs(uint32_t i) { return i < g_output_count && g_outputs[i].is_macs; }

static atomic_bool g_mouse = false;
static _Atomic double g_last_click = -1.0;

// A click on the key on screen has already sounded when mouse clicks are on.
void bc_mac_play(uint32_t travel) {
    if (now_seconds() - atomic_load(&g_last_click) < 0.15) return;
    play(travel == UP ? UP : DOWN, 0.0f, 1.0f);
}

void bc_mac_set_mouse(bool on) { atomic_store(&g_mouse, on); }

void bc_mac_set_output(bool on, float gain, float width) {
    atomic_store(&g_on, on);
    atomic_store(&g_gain, gain);
    atomic_store(&g_width, width);
}

// ---- Telling the app that something happened

static int g_pipe[2] = {-1, -1};
static atomic_uint g_news = 0;
static atomic_bool g_window_open = true;

static void wake_app(void) {
    char byte = 1;
    (void)!write(g_pipe[1], &byte, 1);
}

int32_t bc_mac_news_fd(void) { return g_pipe[0]; }

uint32_t bc_mac_take_news(void) {
    char drain[64];
    while (read(g_pipe[0], drain, sizeof drain) > 0) {}
    return atomic_fetch_and(&g_news, KEY_IS_DOWN);
}

// With the window closed there is no key to animate, so typing need not wake the app.
void bc_mac_set_window_open(bool open) {
    atomic_store(&g_window_open, open);
    if (open) [NSApp activateIgnoringOtherApps:YES];
}

static void watch_outputs(void) {
    const AudioObjectPropertySelector changes[] = {kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice};
    for (size_t i = 0; i < sizeof changes / sizeof *changes; i++) {
        AudioObjectPropertyAddress address = {changes[i], kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
        AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &address, output_queue(), ^(UInt32 count, const AudioObjectPropertyAddress *changed) {
            move_output();
            atomic_fetch_or(&g_news, OUTPUTS_CHANGED);
            wake_app();
        });
    }
}

// ---- Keys

// Left edge of each key on a US layout, 0 to 14, by key code. Other layouts share the codes.
static const float kColumns[128] = {
    [0] = 1.7, [1] = 2.7, [2] = 3.7, [3] = 4.7, [4] = 6.7, [5] = 5.7, [6] = 2.2, [7] = 3.2, [8] = 4.2, [9] = 5.2,
    [10] = 0.3, [11] = 6.2, [12] = 1.5, [13] = 2.5, [14] = 3.5, [15] = 4.5, [16] = 6.5, [17] = 5.5, [18] = 1, [19] = 2,
    [20] = 3, [21] = 4, [22] = 6, [23] = 5, [24] = 12, [25] = 9, [26] = 7, [27] = 11, [28] = 8, [29] = 10,
    [30] = 12.5, [31] = 9.5, [32] = 7.5, [33] = 11.5, [34] = 8.5, [35] = 10.5, [36] = 13, [37] = 9.7, [38] = 7.7, [39] = 11.7,
    [40] = 8.7, [41] = 10.7, [42] = 13.5, [43] = 9.2, [44] = 11.2, [45] = 7.2, [46] = 8.2, [47] = 10.2, [48] = 0.5, [49] = 6.5,
    [50] = 0.2, [51] = 13.2, [53] = 0.2, [54] = 10, [55] = 3, [56] = 0.7, [57] = 0.6, [58] = 2, [59] = 1, [60] = 12.7,
    [61] = 11, [62] = 12, [63] = 0.2, [123] = 12, [124] = 14, [125] = 13, [126] = 13,
};

static float pan_of(int64_t key) {
    float column = key >= 0 && key < 128 ? kColumns[key] : 0.0f;
    return column == 0.0f ? 0.0f : (column - 7.0f) / 7.0f;
}

// A modifier sends one kind of event for down and up; its own flag tells which it was.
static bool modifier_is_down(int64_t key, CGEventFlags flags) {
    switch (key) {
        case 54: return flags & 0x10;
        case 55: return flags & 0x08;
        case 56: return flags & 0x02;
        case 58: return flags & 0x20;
        case 59: return flags & 0x01;
        case 60: return flags & 0x04;
        case 61: return flags & 0x40;
        case 62: return flags & 0x2000;
        case 63: return flags & kCGEventFlagMaskSecondaryFn;
        default: return true;
    }
}

static const int64_t kCapsLockHold = 90 * NSEC_PER_MSEC;
static CFMachPortRef g_tap;

static void on_mouse(CGEventType type, CGEventRef event) {
    if (!atomic_load(&g_mouse) || !atomic_load(&g_on)) return;
    CGRect screen = CGDisplayBounds(CGMainDisplayID());
    float across = (float)((CGEventGetLocation(event).x - screen.origin.x) / screen.size.width);
    bool down = type == kCGEventLeftMouseDown || type == kCGEventRightMouseDown;
    atomic_store(&g_last_click, now_seconds());
    play(down ? DOWN : UP, fmaxf(-1.0f, fminf(1.0f, 2.0f * across - 1.0f)), kMouseLevel);
}

static void on_key(bool down, float pan) {
    play(down ? DOWN : UP, pan, 1.0f);
    if (!atomic_load(&g_window_open)) return;
    if (down) atomic_fetch_or(&g_news, KEY_IS_DOWN);
    else atomic_fetch_and(&g_news, ~KEY_IS_DOWN);
    wake_app();
}

static CGEventRef on_event(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *ctx) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        CGEventTapEnable(g_tap, true);
        return event;
    }
    if (type != kCGEventKeyDown && type != kCGEventKeyUp && type != kCGEventFlagsChanged) {
        on_mouse(type, event);
        return event;
    }
    if (type == kCGEventKeyDown && CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat)) return event;
    int64_t key = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    bool down = type == kCGEventKeyDown || (type == kCGEventFlagsChanged && modifier_is_down(key, CGEventGetFlags(event)));
    float pan = pan_of(key);
    on_key(down, pan);
    if (key == kVK_CapsLock) {
        // macOS reports a change of Caps Lock, never its release.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kCapsLockHold), dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{ on_key(false, pan); });
    }
    return event;
}

static CFRunLoopRef g_loop;
static dispatch_semaphore_t g_loop_ready;

static void *run_loop(void *ctx) {
    pthread_setname_np("bloodclack.keys");
    g_loop = CFRunLoopGetCurrent();
    CFRunLoopTimerRef timer = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 5, 5, 0, 0, ^(CFRunLoopTimerRef t) {
        stop_output_when_idle();
    });
    CFRunLoopTimerSetTolerance(timer, 2);
    CFRunLoopAddTimer(g_loop, timer, kCFRunLoopCommonModes);
    dispatch_semaphore_signal(g_loop_ready);
    CFRunLoopRun();
    return NULL;
}

void bc_mac_ask_key_access(void) {
    CGRequestListenEventAccess();
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"]];
}

// Returns true once keys arrive. Safe to call again until it does.
bool bc_mac_listen(void) {
    if (g_tap) return true;
    if (!CGPreflightListenEventAccess()) return false;
    CGEventMask mask = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventKeyUp) | CGEventMaskBit(kCGEventFlagsChanged)
        | CGEventMaskBit(kCGEventLeftMouseDown) | CGEventMaskBit(kCGEventLeftMouseUp) | CGEventMaskBit(kCGEventRightMouseDown) | CGEventMaskBit(kCGEventRightMouseUp);
    g_tap = CGEventTapCreate(kCGSessionEventTap, kCGTailAppendEventTap, kCGEventTapOptionListenOnly, mask, on_event, NULL);
    if (!g_tap) return false;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, g_tap, 0);
    CFRunLoopAddSource(g_loop, source, kCFRunLoopCommonModes);
    CFRelease(source);
    return true;
}

// ---- The sound shortcut. Main thread only.
//
// A shortcut is one number: the key code plus Carbon's modifier bits, which start above it.
// 0 means none. macOS sends a registered shortcut without any permission.

enum { KEY_CODE = 0x7F };
static EventHotKeyRef g_hot_key;
static id g_recorder, g_resign;
static atomic_uint g_picked = 0;

static void tell(uint32_t news) {
    atomic_fetch_or(&g_news, news);
    wake_app();
}

static OSStatus on_hot_key(EventHandlerCallRef next, EventRef event, void *ctx) {
    tell(COMMAND_TOGGLE);
    return noErr;
}

static void drop_hot_key(void) {
    if (g_hot_key) UnregisterEventHotKey(g_hot_key);
    g_hot_key = NULL;
}

// Replaces the shortcut. False when another app holds the keys for itself.
bool bc_mac_use_shortcut(uint32_t shortcut) {
    static EventHandlerRef handler;
    if (!handler) {
        EventTypeSpec pressed = {kEventClassKeyboard, kEventHotKeyPressed};
        InstallEventHandler(GetEventDispatcherTarget(), on_hot_key, 1, &pressed, NULL, &handler);
    }
    drop_hot_key();
    if (shortcut == 0) return true;
    EventHotKeyID name = {.signature = 'BLUD', .id = 1};
    return RegisterEventHotKey(shortcut & KEY_CODE, shortcut & ~KEY_CODE, name, GetEventDispatcherTarget(), 0, &g_hot_key) == noErr;
}

static uint32_t carbon_modifiers(NSEventModifierFlags flags) {
    return (flags & NSEventModifierFlagCommand ? cmdKey : 0) | (flags & NSEventModifierFlagShift ? shiftKey : 0)
        | (flags & NSEventModifierFlagOption ? optionKey : 0) | (flags & NSEventModifierFlagControl ? controlKey : 0);
}

static NSEvent *record(NSEvent *event) {
    if (event.isARepeat) return nil;
    uint32_t modifiers = carbon_modifiers(event.modifierFlags);
    bool plain = modifiers == 0;
    if (plain && event.keyCode == kVK_Escape) {
        tell(SHORTCUT_KEPT);
        return nil;
    }
    bool remove = plain && (event.keyCode == kVK_Delete || event.keyCode == kVK_ForwardDelete);
    if (remove) {
        tell(SHORTCUT_REMOVED);
        return nil;
    }
    atomic_store(&g_picked, (event.keyCode & KEY_CODE) | modifiers);
    tell(SHORTCUT_PICKED);
    return nil;
}

// While on, key presses in the window become shortcut picks and go no further.
void bc_mac_record_shortcut(bool on) {
    if (g_recorder) [NSEvent removeMonitor:g_recorder];
    if (g_resign) [NSNotificationCenter.defaultCenter removeObserver:g_resign];
    g_recorder = g_resign = nil;
    if (!on) return;
    // The old shortcut must reach the recorder instead of switching the sound.
    drop_hot_key();
    g_recorder = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) { return record(event); }];
    g_resign = [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        tell(SHORTCUT_KEPT);
    }];
}

uint32_t bc_mac_picked_shortcut(void) { return atomic_load(&g_picked); }

static NSString *named_key(uint32_t code) {
    static NSDictionary<NSNumber *, NSString *> *names;
    if (!names) names = @{
        @(kVK_Space): @"Space", @(kVK_Return): @"Return", @(kVK_Tab): @"Tab", @(kVK_Escape): @"Esc", @(kVK_Delete): @"Delete",
        @(kVK_ForwardDelete): @"Del", @(kVK_ANSI_KeypadEnter): @"Enter", @(kVK_Home): @"Home", @(kVK_End): @"End",
        @(kVK_PageUp): @"PgUp", @(kVK_PageDown): @"PgDn", @(kVK_LeftArrow): @"Left", @(kVK_RightArrow): @"Right",
        @(kVK_UpArrow): @"Up", @(kVK_DownArrow): @"Down",
        @(kVK_F1): @"F1", @(kVK_F2): @"F2", @(kVK_F3): @"F3", @(kVK_F4): @"F4", @(kVK_F5): @"F5", @(kVK_F6): @"F6", @(kVK_F7): @"F7",
        @(kVK_F8): @"F8", @(kVK_F9): @"F9", @(kVK_F10): @"F10", @(kVK_F11): @"F11", @(kVK_F12): @"F12", @(kVK_F13): @"F13",
        @(kVK_F14): @"F14", @(kVK_F15): @"F15", @(kVK_F16): @"F16", @(kVK_F17): @"F17", @(kVK_F18): @"F18", @(kVK_F19): @"F19",
        @(kVK_F20): @"F20",
    };
    return names[@(code)];
}

// What the current keyboard layout prints on the key.
static NSString *printed_key(uint32_t code) {
    TISInputSourceRef layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    if (!layout) return nil;
    CFDataRef data = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData);
    UniChar letters[4];
    UniCharCount count = 0;
    UInt32 dead = 0;
    if (data) UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(data), (UInt16)code, kUCKeyActionDisplay, 0, LMGetKbdType(), kUCKeyTranslateNoDeadKeysMask, &dead, 4, &count, letters);
    CFRelease(layout);
    return count > 0 ? [NSString stringWithCharacters:letters length:count].uppercaseString : nil;
}

static uint32_t copy_text(const char *text, uint8_t *out, size_t room) {
    size_t n = text ? strlen(text) : 0;
    if (n > room) return 0;
    memcpy(out, text, n);
    return (uint32_t)n;
}

uint32_t bc_mac_output_name(uint32_t i, uint8_t *out, size_t room) {
    return i < g_output_count ? copy_text(g_outputs[i].name, out, room) : 0;
}

// Writes the name of the shortcut's key, without its modifiers, and returns its length.
uint32_t bc_mac_key_name(uint32_t shortcut, uint8_t *out, size_t room) {
    uint32_t code = shortcut & KEY_CODE;
    NSString *name = named_key(code) ?: printed_key(code) ?: @"?";
    return copy_text(name.UTF8String, out, room);
}

// ---- Menu bar

// The app's mark in one colour: a drop with a switch stem's cross in it. Only its outline is left
// when the sound is off.
static NSImage *mark_image(bool on) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        const CGFloat line = on ? 0 : 1.3, radius = 5.7 - line / 2, tip = 17.2 - line;
        const NSPoint middle = NSMakePoint(9, 6.6);
        // The sides leave the round part where they touch it.
        const CGFloat lean = asin(radius / (tip - middle.y)) * 180 / M_PI;
        NSBezierPath *drop = [NSBezierPath bezierPath];
        [drop moveToPoint:NSMakePoint(middle.x, tip)];
        [drop appendBezierPathWithArcWithCenter:middle radius:radius startAngle:lean endAngle:180 - lean clockwise:YES];
        [drop closePath];
        NSBezierPath *cross = [NSBezierPath bezierPathWithRect:NSMakeRect(middle.x - 3, middle.y - 0.9, 6, 1.8)];
        [cross appendBezierPathWithRect:NSMakeRect(middle.x - 0.9, middle.y - 3, 1.8, 6)];
        [NSColor.blackColor set];
        if (!on) {
            drop.lineWidth = line;
            drop.lineJoinStyle = NSLineJoinStyleRound;
            [drop stroke];
            [cross fill];
            return YES;
        }
        [drop fill];
        NSGraphicsContext.currentContext.compositingOperation = NSCompositingOperationClear;
        [cross fill];
        return YES;
    }];
    image.template = YES;
    return image;
}

@interface BloodclackMenu : NSObject
@property(strong) NSStatusItem *item;
@property(strong) NSMenuItem *toggle;
@property(strong) NSMenu *menu;
@end

@implementation BloodclackMenu
- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSMenu *menu = [NSMenu new];
    self.toggle = [self add:@"Sound" to:menu command:COMMAND_TOGGLE];
    [self add:@"Show Bloodclack" to:menu command:COMMAND_SHOW];
    [menu addItem:NSMenuItem.separatorItem];
    [self add:@"Quit Bloodclack" to:menu command:COMMAND_QUIT];
    self.menu = menu;
    self.item.button.target = self;
    self.item.button.action = @selector(click:);
    [self.item.button sendActionOn:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown];
    return self;
}
// A click opens the panel; a right click or Control-click opens the plain menu.
- (void)click:(id)sender {
    NSEvent *event = NSApp.currentEvent;
    bool wants_menu = event.type == NSEventTypeRightMouseDown || (event.type == NSEventTypeLeftMouseDown && event.modifierFlags & NSEventModifierFlagControl);
    if (!wants_menu) {
        tell(PANEL_CLICKED);
        return;
    }
    self.item.menu = self.menu;
    [self.item.button performClick:nil];
    self.item.menu = nil;
}
- (NSMenuItem *)add:(NSString *)title to:(NSMenu *)menu command:(NSInteger)command {
    NSMenuItem *entry = [menu addItemWithTitle:title action:@selector(send:) keyEquivalent:@""];
    entry.target = self;
    entry.tag = command;
    return entry;
}
- (void)send:(NSMenuItem *)entry {
    tell((uint32_t)entry.tag);
}
- (void)showOn:(BOOL)on {
    self.toggle.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    NSImage *image = mark_image(on);
    image.accessibilityDescription = on ? @"Bloodclack, sound on" : @"Bloodclack, sound off";
    self.item.button.image = image;
}
@end

static BloodclackMenu *g_menu;

// Main thread only, once the window has started the Mac application.
void bc_mac_show_menu(bool on) {
    if (!g_menu) g_menu = [BloodclackMenu new];
    [g_menu showOn:on];
}

// Writes the lower left corner of a panel of `w` by `h` points that hangs under the drop, with
// `margin` clear points around it.
void bc_mac_panel_place(float w, float h, float margin, float *out, size_t count) {
    NSWindow *item = g_menu.item.button.window;
    if (count < 2 || !item) return;
    NSRect screen = (item.screen ?: NSScreen.mainScreen).visibleFrame;
    CGFloat x = NSMidX(item.frame) - w / 2;
    x = fmax(NSMinX(screen) + 8, fmin(x, NSMaxX(screen) - w - 8));
    out[0] = (float)(x - margin);
    out[1] = (float)(NSMinY(item.frame) - 6 - h - margin);
}

static id g_outside, g_inside;

void bc_mac_watch_outside_panel(bool on) {
    if (g_outside) [NSEvent removeMonitor:g_outside];
    if (g_inside) [NSEvent removeMonitor:g_inside];
    g_outside = g_inside = nil;
    if (!on) return;
    NSEventMask clicks = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown;
    g_outside = [NSEvent addGlobalMonitorForEventsMatchingMask:clicks handler:^(NSEvent *event) { tell(PANEL_LEFT); }];
    // The drop closes the panel itself, and the panel is the app's only NSPanel.
    g_inside = [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *event) {
        bool stays = event.window == g_menu.item.button.window || [event.window isKindOfClass:NSPanel.class];
        if (!stays) tell(PANEL_LEFT);
        return event;
    }];
}

// ---- Clipboard

void bc_mac_copy_text(const uint8_t *text, size_t length) {
    NSString *string = [[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding];
    if (!string) return;
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:string forType:NSPasteboardTypeString];
}

// Writes the clipboard's text and returns its length, or 0 when there is none or it does not fit.
uint32_t bc_mac_copied_text(uint8_t *out, size_t room) {
    return copy_text([NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString].UTF8String, out, room);
}

// ---- Start

bool bc_mac_start(void) {
    if (pipe(g_pipe) != 0) return false;
    fcntl(g_pipe[0], F_SETFL, O_NONBLOCK);
    fcntl(g_pipe[1], F_SETFL, O_NONBLOCK);
    g_loop_ready = dispatch_semaphore_create(0);
    pthread_t thread;
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_set_qos_class_np(&attributes, QOS_CLASS_USER_INTERACTIVE, 0);
    if (pthread_create(&thread, &attributes, run_loop, NULL) != 0) return false;
    dispatch_semaphore_wait(g_loop_ready, DISPATCH_TIME_FOREVER);
    watch_outputs();
    os_unfair_lock_lock(&g_output_lock);
    bool opened = open_output(kAudioObjectUnknown);
    os_unfair_lock_unlock(&g_output_lock);
    return opened;
}

// Writes the path of the app's resources and returns its length, or 0 when it does not fit.
uint32_t bc_mac_resources(uint8_t *out, size_t room) {
    return copy_text(NSBundle.mainBundle.resourcePath.fileSystemRepresentation, out, room);
}
