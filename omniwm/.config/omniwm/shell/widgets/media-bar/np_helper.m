// SPDX-License-Identifier: GPL-2.0-only
// Local Now Playing source for the custom media widgets.
//
// OmniWM's bundled adapter copies MediaRemote numbers straight into
// NSJSONSerialization; a player reporting inf/NaN (livestream duration,
// missing playback rate) throws inside _writeJSONNumber and aborts it.
// This helper formats JSON itself and drops every non-finite number.
//
// Usage:
//   np-helper watch [artDir [artRel]]   JSON line per change + heartbeat
//   np-helper state [artDir [artRel]]   one JSON line, then exit
//   np-helper cmd <name> [value]        send a MediaRemote command
//   np-helper selftest                  emit a synthetic inf/NaN state

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#include <math.h>
#include <string.h>

typedef void (^MRInfoBlock)(CFDictionaryRef info);
typedef void (^MRBoolBlock)(Boolean playing);
typedef void (^MRPidBlock)(int pid);
typedef void (*MRGetInfoFn)(dispatch_queue_t, MRInfoBlock);
typedef void (*MRGetPlayingFn)(dispatch_queue_t, MRBoolBlock);
typedef void (*MRGetPidFn)(dispatch_queue_t, MRPidBlock);
typedef void (*MRRegisterFn)(dispatch_queue_t);
typedef Boolean (*MRSendFn)(int, NSDictionary *);
typedef void (*MRSeekFn)(double);

static dispatch_queue_t gQueue;
static MRGetInfoFn gGetInfo;
static MRGetPlayingFn gGetPlaying;
static MRGetPidFn gGetPid;
static MRRegisterFn gRegister;
static MRSendFn gSend;
static MRSeekFn gSeek;
static NSString *gArtDir;
static NSString *gArtRel;
static NSString *gArtPath;
static uint64_t gArtHash;
static uint64_t gQuerySeq;

static NSString *JStr(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return @"\"\"";
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length + 8];
    [out appendString:@"\""];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        switch (c) {
            case '"': [out appendString:@"\\\""]; break;
            case '\\': [out appendString:@"\\\\"]; break;
            case '\n': [out appendString:@"\\n"]; break;
            case '\r': [out appendString:@"\\r"]; break;
            case '\t': [out appendString:@"\\t"]; break;
            default:
                if (c < 0x20) [out appendFormat:@"\\u%04x", (unsigned)c];
                else [out appendFormat:@"%C", c];
        }
    }
    [out appendString:@"\""];
    return out;
}

static NSString *JNum(double d) {
    if (!isfinite(d)) return nil;
    if (d == 0) d = 0; // normalise -0
    return [NSString stringWithFormat:@"%.3f", d];
}

static NSString *imageExtForData(NSData *data) {
    const unsigned char *b = data.bytes;
    NSUInteger n = data.length;
    if (n >= 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return @"png";
    if (n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return @"jpg";
    if (n >= 4 && b[0] == 'G' && b[1] == 'I' && b[2] == 'F') return @"gif";
    if (n >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0) return @"webp";
    if (n >= 12 && memcmp(b + 4, "ftyp", 4) == 0) return @"heic";
    return @"png";
}

static NSString *writeArtwork(NSData *data) {
    if (!gArtDir || !gArtRel || data.length == 0) return nil;
    const unsigned char *b = data.bytes;
    NSUInteger n = data.length;
    uint64_t hash = 1469598103934665603ULL;
    for (NSUInteger i = 0; i < n; i++) {
        hash ^= (uint64_t)b[i];
        hash *= 1099511628211ULL;
    }
    if (hash == gArtHash && gArtPath) return gArtPath;
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:gArtDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *name = [NSString stringWithFormat:@"cover-%016llx.%@", hash, imageExtForData(data)];
    NSString *full = [gArtDir stringByAppendingPathComponent:name];
    if (![data writeToFile:full atomically:YES]) return gArtPath;
    // Keep only the newest cover so the shell folder does not grow.
    NSArray<NSString *> *existing = [fm contentsOfDirectoryAtPath:gArtDir error:nil];
    for (NSString *entry in existing) {
        if ([entry hasPrefix:@"cover-"] && ![entry isEqualToString:name]) {
            [fm removeItemAtPath:[gArtDir stringByAppendingPathComponent:entry] error:nil];
        }
    }
    gArtHash = hash;
    gArtPath = [gArtRel stringByAppendingPathComponent:name];
    return gArtPath;
}

static BOOL finiteNumber(id value, double *out) {
    if (![value isKindOfClass:[NSNumber class]]) return NO;
    double d = [value doubleValue];
    if (!isfinite(d)) return NO;
    if (out) *out = d;
    return YES;
}

static void emitLine(NSDictionary *info, Boolean playing, int pid, BOOL synthetic) {
    double now = [[NSDate date] timeIntervalSince1970];
    NSDictionary *dict = info ?: @{};

    id titleV = dict[@"kMRMediaRemoteNowPlayingInfoTitle"];
    id artistV = dict[@"kMRMediaRemoteNowPlayingInfoArtist"];
    id albumV = dict[@"kMRMediaRemoteNowPlayingInfoAlbum"];
    NSString *title = [titleV isKindOfClass:[NSString class]] ? titleV : @"";
    NSString *artist = [artistV isKindOfClass:[NSString class]] ? artistV : @"";
    NSString *album = [albumV isKindOfClass:[NSString class]] ? albumV : @"";

    NSString *appName = @"";
    NSString *bundle = @"";
    if (pid > 0) {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app) {
            appName = app.localizedName ?: @"";
            bundle = app.bundleIdentifier ?: @"";
        }
    }

    double dur = 0, elapsed = 0, rate = 0, rateOut = 0;
    BOOL hasDur = finiteNumber(dict[@"kMRMediaRemoteNowPlayingInfoDuration"], &dur) && dur > 0;
    BOOL live = NO;
    if (!hasDur) {
        id dv = dict[@"kMRMediaRemoteNowPlayingInfoDuration"];
        if ([dv isKindOfClass:[NSNumber class]]) {
            double raw = [dv doubleValue];
            if (isinf(raw) && raw > 0) live = YES;
        }
    }
    BOOL hasElapsed = finiteNumber(dict[@"kMRMediaRemoteNowPlayingInfoElapsedTime"], &elapsed) && elapsed >= 0;
    BOOL hasRate = finiteNumber(dict[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"], &rateOut);
    if (hasRate) rate = rateOut;
    else rate = playing ? 1 : 0;

    double sampledAt = now;
    id ts = dict[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    if ([ts isKindOfClass:[NSDate class]]) {
        double t = [(NSDate *)ts timeIntervalSince1970];
        if (isfinite(t) && t > 0) sampledAt = t;
    } else if (finiteNumber(ts, &rateOut) && rateOut > 0) {
        sampledAt = rateOut;
    }

    id shuffleV = dict[@"kMRMediaRemoteNowPlayingInfoShuffleMode"];
    id repeatV = dict[@"kMRMediaRemoteNowPlayingInfoRepeatMode"];

    NSString *art = nil;
    id artV = dict[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    if ([artV isKindOfClass:[NSData class]]) {
        @try {
            art = writeArtwork(artV);
        } @catch (NSException *e) {
            art = nil;
        }
    }

    NSMutableString *line = [NSMutableString stringWithString:@"{"];
    [line appendFormat:@"\"ts\":%@", JNum(now)];
    [line appendFormat:@",\"playing\":%@", playing ? @"true" : @"false"];
    [line appendFormat:@",\"pid\":%d", pid];
    [line appendFormat:@",\"title\":%@", JStr(title)];
    [line appendFormat:@",\"artist\":%@", JStr(artist)];
    [line appendFormat:@",\"album\":%@", JStr(album)];
    [line appendFormat:@",\"app\":%@", JStr(appName)];
    [line appendFormat:@",\"bundle\":%@", JStr(bundle)];
    if (hasDur) [line appendFormat:@",\"duration\":%@", JNum(dur)];
    if (hasElapsed) [line appendFormat:@",\"elapsed\":%@", JNum(elapsed)];
    [line appendFormat:@",\"rate\":%@", JNum(rate)];
    [line appendFormat:@",\"sampledAt\":%@", JNum(sampledAt)];
    if (live) [line appendString:@",\"live\":true"];
    if (shuffleV && finiteNumber(shuffleV, &dur)) {
        [line appendFormat:@",\"shuffle\":%@", dur != 0 ? @"true" : @"false"];
    }
    if (repeatV && finiteNumber(repeatV, &dur)) {
        long mode = (long)dur;
        NSString *name = mode == 1 ? @"one" : (mode == 2 ? @"all" : @"off");
        [line appendFormat:@",\"repeat\":%@", JStr(name)];
    }
    if (art) [line appendFormat:@",\"artwork\":%@", JStr(art)];
    if (synthetic) [line appendString:@",\"synthetic\":true"];
    [line appendString:@"}"];

    NSData *out = [line dataUsingEncoding:NSUTF8StringEncoding];
    fwrite(out.bytes, 1, out.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void beginQuery(void) {
    if (!gGetInfo) {
        emitLine(@{}, NO, 0, NO);
        return;
    }
    uint64_t seq = ++gQuerySeq;
    __block BOOL done = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), gQueue, ^{
        if (!done && gQuerySeq == seq) {
            done = YES;
            emitLine(@{}, NO, 0, NO);
        }
    });
    gGetInfo(gQueue, ^(CFDictionaryRef infoRef) {
        if (done) { return; }
        NSDictionary *info = infoRef ? [(__bridge NSDictionary *)infoRef copy] : @{};
        if (!gGetPlaying) {
            done = YES;
            emitLine(info, NO, 0, NO);
            return;
        }
        gGetPlaying(gQueue, ^(Boolean playing) {
            if (done) { return; }
            if (!gGetPid) {
                done = YES;
                emitLine(info, playing, 0, NO);
                return;
            }
            gGetPid(gQueue, ^(int pid) {
                if (done) { return; }
                done = YES;
                emitLine(info, playing, pid, NO);
            });
        });
    });
}

static BOOL loadMediaRemote(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (!h) return NO;
    gRegister = (MRRegisterFn)dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications");
    gGetInfo = (MRGetInfoFn)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
    gGetPlaying = (MRGetPlayingFn)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    gGetPid = (MRGetPidFn)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationPID");
    gSend = (MRSendFn)dlsym(h, "MRMediaRemoteSendCommand");
    gSeek = (MRSeekFn)dlsym(h, "MRMediaRemoteSetElapsedTime");
    return gGetInfo != NULL;
}

static int runWatch(void) {
    gQueue = dispatch_queue_create("com.rg8.omniwm.media-helper", DISPATCH_QUEUE_SERIAL);
    if (!loadMediaRemote()) {
        emitLine(@{}, NO, 0, NO);
        return 2;
    }
    if (gRegister) gRegister(gQueue);
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    NSArray<NSString *> *names = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ];
    for (NSString *name in names) {
        [nc addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
            (void)note;
            dispatch_async(gQueue, ^{ beginQuery(); });
        }];
    }
    dispatch_async(gQueue, ^{ beginQuery(); });
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gQueue);
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
        (uint64_t)(15 * NSEC_PER_SEC), (uint64_t)(2 * NSEC_PER_SEC));
    dispatch_source_set_event_handler(timer, ^{ beginQuery(); });
    dispatch_resume(timer);
    dispatch_main();
    return 0;
}

static int runState(void) {
    gQueue = dispatch_queue_create("com.rg8.omniwm.media-helper", DISPATCH_QUEUE_SERIAL);
    if (!loadMediaRemote()) {
        emitLine(@{}, NO, 0, NO);
        return 2;
    }
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block NSDictionary *info = nil;
    __block Boolean playing = NO;
    __block int pid = 0;
    gGetInfo(gQueue, ^(CFDictionaryRef infoRef) {
        if (infoRef) info = [(__bridge NSDictionary *)infoRef copy];
        if (gGetPlaying) {
            gGetPlaying(gQueue, ^(Boolean p) {
                playing = p;
                if (gGetPid) {
                    gGetPid(gQueue, ^(int v) {
                        pid = v;
                        dispatch_semaphore_signal(sem);
                    });
                } else {
                    dispatch_semaphore_signal(sem);
                }
            });
        } else {
            dispatch_semaphore_signal(sem);
        }
    });
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) != 0) {
        emitLine(@{}, NO, 0, NO);
        return 0;
    }
    emitLine(info ?: @{}, playing, pid, NO);
    return 0;
}

static int runCommand(const char *name, const char *arg) {
    if (!loadMediaRemote()) return 2;
    NSString *cmd = [NSString stringWithUTF8String:name];
    if ([cmd isEqualToString:@"seek"]) {
        if (!gSeek || !arg) return 2;
        gSeek(atof(arg));
        return 0;
    }
    if ([cmd isEqualToString:@"open"]) {
        if (!gGetPid) return 2;
        gQueue = dispatch_queue_create("com.rg8.omniwm.media-helper", DISPATCH_QUEUE_SERIAL);
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block int pid = 0;
        gGetPid(gQueue, ^(int v) {
            pid = v;
            dispatch_semaphore_signal(sem);
        });
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
        if (pid <= 0) return 1;
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (!app) return 1;
        return [app activateWithOptions:NSApplicationActivateAllWindows] ? 0 : 1;
    }
    if (!gSend) return 2;
    int code = -1;
    if ([cmd isEqualToString:@"play"]) code = 0;
    else if ([cmd isEqualToString:@"pause"]) code = 1;
    else if ([cmd isEqualToString:@"toggle"]) code = 2;
    else if ([cmd isEqualToString:@"next"]) code = 4;
    else if ([cmd isEqualToString:@"previous"]) code = 5;
    else if ([cmd isEqualToString:@"shuffle"]) code = 6;
    else if ([cmd isEqualToString:@"repeat"]) code = 7;
    if (code < 0) return 2;
    gSend(code, nil);
    return 0;
}

static int runSelftest(void) {
    NSDictionary *fake = @{
        @"kMRMediaRemoteNowPlayingInfoTitle": @"Synthetic Track",
        @"kMRMediaRemoteNowPlayingInfoArtist": @"NaN Orchestra",
        @"kMRMediaRemoteNowPlayingInfoAlbum": @"Inf",
        @"kMRMediaRemoteNowPlayingInfoDuration": @(INFINITY),
        @"kMRMediaRemoteNowPlayingInfoElapsedTime": @(NAN),
        @"kMRMediaRemoteNowPlayingInfoPlaybackRate": @(INFINITY),
        @"kMRMediaRemoteNowPlayingInfoShuffleMode": @1,
        @"kMRMediaRemoteNowPlayingInfoRepeatMode": @2,
        @"kMRMediaRemoteNowPlayingInfoTimestamp": [NSDate date],
    };
    emitLine(fake, YES, 0, YES);
    return 0;
}

// Entry point for np_worker.pl (DynaLoader). MediaRemote only returns now
// playing info to platform-signed processes, so this dylib must run inside
// /usr/bin/perl rather than its own binary. Mode and args come from env:
//   NP_MODE=watch|state|cmd|selftest
//   NP_ART_DIR, NP_ART_REL, NP_CMD, NP_CMD_ARG
__attribute__((visibility("default")))
int np_main(void *cv) {
    (void)cv;
    @autoreleasepool {
        NSDictionary *env = [[NSProcessInfo processInfo] environment];
        NSString *mode = env[@"NP_MODE"] ?: @"state";
        NSString *dir = env[@"NP_ART_DIR"];
        NSString *rel = env[@"NP_ART_REL"];
        if (dir.length) gArtDir = dir;
        if (rel.length) gArtRel = rel;
        if ([mode isEqualToString:@"watch"]) {
            return runWatch();
        }
        if ([mode isEqualToString:@"state"]) {
            return runState();
        }
        if ([mode isEqualToString:@"cmd"]) {
            NSString *cmd = env[@"NP_CMD"] ?: @"";
            NSString *arg = env[@"NP_CMD_ARG"];
            return runCommand(cmd.UTF8String, arg.length ? arg.UTF8String : NULL);
        }
        if ([mode isEqualToString:@"selftest"]) {
            return runSelftest();
        }
        fprintf(stderr, "unknown mode: %s\n", mode.UTF8String);
        return 2;
    }
}
