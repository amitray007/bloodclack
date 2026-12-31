// The only native code in Bloodclack: key events, sound output, the menu bar item.
//
// Privacy: a key event becomes "down or up" and a left-right position, then the key code is
// gone. Nothing here stores, logs or sends it, and nothing here opens a network connection.

#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>
#include <fcntl.h>
#include <math.h>
#include <os/lock.h>
#include <pthread.h>
#include <stdatomic.h>
#include <unistd.h>

enum { TRAVELS = 2, SLOTS = 16, MAX_FRAMES = 13000, VOICES = 24, QUEUE = 256 };
enum { DOWN = 0, UP = 1 };
enum { COMMAND_TOGGLE = 1, COMMAND_SHOW = 2, COMMAND_QUIT = 4, KEY_IS_DOWN = 8 };
static const double kSampleRate = 48000.0;
static const UInt32 kBufferFrames = 128;
static const double kIdleSeconds = 20.0;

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

typedef struct { uint8_t travel; float pan; } Hit;
typedef struct { float pcm[MAX_FRAMES]; uint32_t frames, at; float left, right; } Voice;

static Hit g_hits[QUEUE];
static atomic_uint g_hit_head = 0, g_hit_tail = 0;
static os_unfair_lock g_hit_lock = OS_UNFAIR_LOCK_INIT;
static Voice g_voices[VOICES];
static uint32_t g_next_voice = 0, g_next_slot[TRAVELS] = {0, 0};
static _Atomic float g_gain = 1.0f, g_width = 0.35f;
static atomic_bool g_on = true, g_running = false;
static _Atomic double g_last_hit = 0.0;
static os_unfair_lock g_output_lock = OS_UNFAIR_LOCK_INIT;
static AudioUnit g_output;

static double now_seconds(void) { return CACurrentMediaTime(); }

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
    voice->left = cosf(angle) * (float)M_SQRT2;
    voice->right = sinf(angle) * (float)M_SQRT2;
}

// Leaves normal levels alone and rounds off peaks when loud keys overlap.
static float soft_limit(float x) {
    float size = fabsf(x);
    return size <= 0.7f ? x : copysignf(0.7f + 0.3f * tanhf((size - 0.7f) / 0.3f), x);
}

static OSStatus render(void *ctx, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                       UInt32 bus, UInt32 frames, AudioBufferList *out) {
    uint32_t tail = atomic_load(&g_hit_tail);
    while (tail != atomic_load(&g_hit_head)) start_voice(g_hits[tail++ % QUEUE]);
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
    }
    float gain = atomic_load(&g_gain);
    for (UInt32 i = 0; i < frames; i++) {
        left[i] = soft_limit(left[i] * gain);
        right[i] = soft_limit(right[i] * gain);
    }
    return noErr;
}

// Follows the default output device, including when the user changes it.
static bool open_output(void) {
    AudioComponentDescription want = {kAudioUnitType_Output, kAudioUnitSubType_DefaultOutput, kAudioUnitManufacturer_Apple, 0, 0};
    AudioComponent component = AudioComponentFindNext(NULL, &want);
    if (!component || AudioComponentInstanceNew(component, &g_output) != noErr) return false;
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
    return AudioUnitInitialize(g_output) == noErr;
}

static void start_output(void) {
    os_unfair_lock_lock(&g_output_lock);
    if (g_output && !atomic_load(&g_running)) atomic_store(&g_running, AudioOutputUnitStart(g_output) == noErr);
    os_unfair_lock_unlock(&g_output_lock);
}

// A running output stops the Mac from sleeping, so it must not outlive the typing.
static void stop_output_when_idle(void) {
    os_unfair_lock_lock(&g_output_lock);
    bool idle = !atomic_load(&g_on) || now_seconds() - atomic_load(&g_last_hit) > kIdleSeconds;
    if (atomic_load(&g_running) && idle) {
        AudioOutputUnitStop(g_output);
        atomic_store(&g_running, false);
    }
    os_unfair_lock_unlock(&g_output_lock);
}

static void play(uint8_t travel, float pan) {
    if (!atomic_load(&g_on)) return;
    os_unfair_lock_lock(&g_hit_lock);
    uint32_t head = atomic_load(&g_hit_head);
    if (head - atomic_load(&g_hit_tail) < QUEUE) {
        g_hits[head % QUEUE] = (Hit){travel, pan};
        atomic_store(&g_hit_head, head + 1);
    }
    os_unfair_lock_unlock(&g_hit_lock);
    atomic_store(&g_last_hit, now_seconds());
    if (!atomic_load(&g_running)) start_output();
}

void bc_mac_play(uint32_t travel) { play(travel == UP ? UP : DOWN, 0.0f); }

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

static CFMachPortRef g_tap;

static CGEventRef on_key(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *ctx) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        CGEventTapEnable(g_tap, true);
        return event;
    }
    if (type == kCGEventKeyDown && CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat)) return event;
    int64_t key = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    bool down = type == kCGEventKeyDown || (type == kCGEventFlagsChanged && modifier_is_down(key, CGEventGetFlags(event)));
    play(down ? DOWN : UP, pan_of(key));
    if (atomic_load(&g_window_open)) {
        if (down) atomic_fetch_or(&g_news, KEY_IS_DOWN);
        else atomic_fetch_and(&g_news, ~KEY_IS_DOWN);
        wake_app();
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
    CGEventMask mask = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventKeyUp) | CGEventMaskBit(kCGEventFlagsChanged);
    g_tap = CGEventTapCreate(kCGSessionEventTap, kCGTailAppendEventTap, kCGEventTapOptionListenOnly, mask, on_key, NULL);
    if (!g_tap) return false;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, g_tap, 0);
    CFRunLoopAddSource(g_loop, source, kCFRunLoopCommonModes);
    CFRelease(source);
    return true;
}

// ---- Menu bar

@interface BloodclackMenu : NSObject
@property(strong) NSStatusItem *item;
@property(strong) NSMenuItem *toggle;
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
    self.item.menu = menu;
    return self;
}
- (NSMenuItem *)add:(NSString *)title to:(NSMenu *)menu command:(NSInteger)command {
    NSMenuItem *entry = [menu addItemWithTitle:title action:@selector(send:) keyEquivalent:@""];
    entry.target = self;
    entry.tag = command;
    return entry;
}
- (void)send:(NSMenuItem *)entry {
    atomic_fetch_or(&g_news, (unsigned)entry.tag);
    wake_app();
}
- (void)showOn:(BOOL)on {
    self.toggle.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    NSImage *image = [NSImage imageWithSystemSymbolName:on ? @"keyboard.fill" : @"keyboard" accessibilityDescription:on ? @"Bloodclack, sound on" : @"Bloodclack, sound off"];
    image.template = YES;
    self.item.button.image = image;
}
@end

static BloodclackMenu *g_menu;

// Main thread only, once the window has started the Mac application.
void bc_mac_show_menu(bool on) {
    if (!g_menu) g_menu = [BloodclackMenu new];
    [g_menu showOn:on];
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
    return open_output();
}

// Writes the path of the app's resources and returns its length, or 0 when it does not fit.
uint32_t bc_mac_resources(uint8_t *out, size_t room) {
    const char *path = NSBundle.mainBundle.resourcePath.fileSystemRepresentation;
    size_t n = path ? strlen(path) : 0;
    if (n > room) return 0;
    memcpy(out, path, n);
    return (uint32_t)n;
}
