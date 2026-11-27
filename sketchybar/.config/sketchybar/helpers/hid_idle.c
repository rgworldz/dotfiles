#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>

// Prints seconds since the last HID input (keyboard, mouse, trackpad).
// One-shot helper: run it, read one number, exit.
int main(void) {
  CFTimeInterval idle = CGEventSourceSecondsSinceLastEventType(
    kCGEventSourceStateCombinedSessionState, kCGAnyInputEventType
  );
  if (idle < 0) idle = 0;
  printf("%.0f\n", idle);
  return 0;
}
