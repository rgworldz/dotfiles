#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static char g_path[512];
static AudioDeviceID g_device = 0;
static int g_source_bound = 0;

static AudioObjectPropertyAddress g_volume_addr = {
  'vmvc',
  kAudioDevicePropertyScopeOutput,
  kAudioObjectPropertyElementMain
};

static AudioObjectPropertyAddress g_mute_addr = {
  kAudioDevicePropertyMute,
  kAudioDevicePropertyScopeOutput,
  kAudioObjectPropertyElementMain
};

static AudioObjectPropertyAddress g_source_addr = {
  kAudioDevicePropertyDataSource,
  kAudioDevicePropertyScopeOutput,
  kAudioObjectPropertyElementMain
};

static AudioDeviceID default_output(void) {
  AudioDeviceID device = 0;
  UInt32 size = sizeof(device);
  AudioObjectPropertyAddress addr = {
    kAudioHardwarePropertyDefaultOutputDevice,
    kAudioObjectPropertyScopeGlobal,
    kAudioObjectPropertyElementMain
  };
  OSStatus status = AudioObjectGetPropertyData(
    kAudioObjectSystemObject, &addr, 0, NULL, &size, &device
  );
  if (status != noErr) return 0;
  return device;
}

static void copy_device_name(AudioDeviceID device, char* buf, size_t buflen) {
  buf[0] = '\0';
  CFStringRef name = NULL;
  UInt32 size = sizeof(name);
  AudioObjectPropertyAddress addr = {
    kAudioObjectPropertyName,
    kAudioObjectPropertyScopeGlobal,
    kAudioObjectPropertyElementMain
  };
  if (AudioObjectGetPropertyData(device, &addr, 0, NULL, &size, &name) != noErr || !name) {
    return;
  }
  CFStringGetCString(name, buf, (CFIndex)buflen, kCFStringEncodingUTF8);
  CFRelease(name);
  for (char* p = buf; *p; ++p) {
    if (*p == '\n' || *p == '\r') *p = ' ';
  }
}

static void copy_source_token(AudioDeviceID device, char* buf, size_t buflen) {
  snprintf(buf, buflen, "none");
  if (!AudioObjectHasProperty(device, &g_source_addr)) return;

  UInt32 source = 0;
  UInt32 size = sizeof(source);
  if (AudioObjectGetPropertyData(device, &g_source_addr, 0, NULL, &size, &source) != noErr) {
    return;
  }
  if (source == 0) return;

  char token[5] = {
    (char)((source >> 24) & 0xff),
    (char)((source >> 16) & 0xff),
    (char)((source >> 8) & 0xff),
    (char)(source & 0xff),
    '\0'
  };
  for (int i = 0; i < 4; ++i) {
    if (token[i] < 32 || token[i] > 126) token[i] = '?';
  }
  snprintf(buf, buflen, "%s", token);
}

static void write_state(void) {
  if (!g_device) return;

  Float32 volume = 0;
  UInt32 muted = 0;
  UInt32 size = sizeof(volume);
  // Some outputs (HDMI, DisplayPort, AirPlay) have no software volume. Without
  // this check a failed read leaves volume at 0 and the bar shows "very low".
  if (AudioObjectGetPropertyData(g_device, &g_volume_addr, 0, NULL, &size, &volume) != noErr) {
    return;
  }
  size = sizeof(muted);
  if (AudioObjectGetPropertyData(g_device, &g_mute_addr, 0, NULL, &size, &muted) != noErr) {
    muted = 0;
  }

  char name[256];
  char source[8];
  copy_device_name(g_device, name, sizeof name);
  copy_source_token(g_device, source, sizeof source);

  char tmp[512];
  snprintf(tmp, sizeof tmp, "%s.tmp", g_path);
  FILE* file = fopen(tmp, "w");
  if (!file) return;
  fprintf(file, "2 %d %d %s %s\n", muted ? 1 : 0, (int)(volume * 100.0f + 0.5f), source, name);
  fclose(file);
  if (rename(tmp, g_path) != 0) return;

  CFNotificationCenterRef center = CFNotificationCenterGetDistributedCenter();
  CFNotificationCenterPostNotification(
    center, CFSTR("com.rg8.sketchybar.volume"), NULL, NULL, true
  );
}

static OSStatus on_change(AudioObjectID id, UInt32 count,
                          const AudioObjectPropertyAddress* addrs, void* context) {
  (void)id;
  (void)count;
  (void)addrs;
  (void)context;
  write_state();
  return noErr;
}

static void unbind_device(void) {
  if (!g_device) return;
  AudioObjectRemovePropertyListener(g_device, &g_volume_addr, on_change, NULL);
  AudioObjectRemovePropertyListener(g_device, &g_mute_addr, on_change, NULL);
  if (g_source_bound) {
    AudioObjectRemovePropertyListener(g_device, &g_source_addr, on_change, NULL);
    g_source_bound = 0;
  }
}

static void bind_device(AudioDeviceID device) {
  if (device == g_device) {
    write_state();
    return;
  }
  unbind_device();
  g_device = device;
  if (!g_device) return;
  AudioObjectAddPropertyListener(g_device, &g_volume_addr, on_change, NULL);
  AudioObjectAddPropertyListener(g_device, &g_mute_addr, on_change, NULL);
  if (AudioObjectHasProperty(g_device, &g_source_addr)) {
    AudioObjectAddPropertyListener(g_device, &g_source_addr, on_change, NULL);
    g_source_bound = 1;
  }
  write_state();
}

static OSStatus on_device(AudioObjectID id, UInt32 count,
                          const AudioObjectPropertyAddress* addrs, void* context) {
  (void)id;
  (void)count;
  (void)addrs;
  (void)context;
  bind_device(default_output());
  return noErr;
}

int main(int argc, char** argv) {
  // sbar.exec sets an alarm(60) in child processes before execvp.
  // We must clear the alarm and ignore SIGALRM/SIGPIPE so this daemon stays alive.
  alarm(0);
  signal(SIGALRM, SIG_IGN);
  signal(SIGPIPE, SIG_IGN);

  const char* path = argc > 1 ? argv[1] : "/tmp/sketchybar-volume-state";
  strncpy(g_path, path, sizeof g_path - 1);

  char pid_path[512];
  snprintf(pid_path, sizeof pid_path, "%s.pid", path);
  FILE* pid_file = fopen(pid_path, "w");
  if (pid_file) {
    fprintf(pid_file, "%d\n", getpid());
    fclose(pid_file);
  }

  AudioObjectPropertyAddress device_addr = {
    kAudioHardwarePropertyDefaultOutputDevice,
    kAudioObjectPropertyScopeGlobal,
    kAudioObjectPropertyElementMain
  };
  AudioObjectAddPropertyListener(kAudioObjectSystemObject, &device_addr, on_device, NULL);
  bind_device(default_output());
  CFRunLoopRun();
  return 0;
}
