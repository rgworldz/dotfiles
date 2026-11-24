#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <unistd.h>

/* Writes the cursor position about 25 times a second.
 * SketchyBar 2.24 does not send mouse.entered when the pointer enters an
 * item from below the bar, so the battery item reads this file instead. */
int main(int argc, char** argv) {
  const char* path = argc > 1 ? argv[1] : "/tmp/sketchybar-mouse-point.xy";
  char tmp[512];
  char pid_path[512];
  snprintf(tmp, sizeof tmp, "%s.tmp", path);
  snprintf(pid_path, sizeof pid_path, "%s.pid", path);

  FILE* pid_file = fopen(pid_path, "w");
  if (pid_file) {
    fprintf(pid_file, "%d\n", getpid());
    fclose(pid_file);
  }

  for (;;) {
    CGEventRef event = CGEventCreate(NULL);
    CGPoint point = CGEventGetLocation(event);
    if (event) CFRelease(event);

    FILE* file = fopen(tmp, "w");
    if (file) {
      fprintf(file, "%.1f %.1f\n", point.x, point.y);
      fclose(file);
      rename(tmp, path);
    }
    usleep(40000);
  }
}
