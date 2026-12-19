#!/usr/bin/env python3
"""Media tracker for the custom omniwm media widgets.

OmniWM's bundled Now Playing adapter feeds MediaRemote numbers straight into
NSJSONSerialization, so a player reporting a non-finite duration or playback
rate aborts it (EXC_CRASH inside _writeJSONNumber) and media goes dark for
the rest of the session. This tracker reads MediaRemote itself through
np_helper.m (which formats JSON by hand and drops every non-finite number) and
publishes the state as the `media_state` shell var, because Luau widgets
cannot read files:

  omniwmctl shell set media_state '{"ts":...,"playing":...,"title":...}'

MediaRemote only returns now-playing info to platform-signed processes, so
np_helper.m is compiled as a dylib and loaded inside /usr/bin/perl via
np_worker.pl (DynaLoader), the same mechanism OmniWM's own adapter uses. A
standalone helper runs with entitlements=0 and every query fails with
"Could not find the specified now playing client".

The custom widgets read ctx.data.vars.media_state and never touch
ctx.data.media, so the host no longer starts the crashing adapter at all.
Widgets cannot spawn shell commands (omniwm.run only accepts omniwmctl/shell
host actions), so this tracker is started from the terminal or a login item:

  nohup python3 ~/.config/omniwm/shell/widgets/media-bar/poll.py --loop \
    >/dev/null 2>&1 &

Usage:
  poll.py --loop            # singleton watcher; restarts the helper on failure
  poll.py --once [--publish]
  poll.py --cmd <play|pause|toggle|next|previous|shuffle|repeat|open|seek> [value]
Exit codes: 0 ok, 2 usage/env error (e.g. helper did not compile).
"""
import argparse
import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import time

VAR = "media_state"
HERE = os.path.dirname(os.path.abspath(__file__))
HELPER_SRC = os.path.join(HERE, "np_helper.m")
WORKER = os.path.join(HERE, "np_worker.pl")
PERL = "/usr/bin/perl"
STATE_DIR = os.path.expanduser("~/.local/state/omniwm/media")
LIB = os.path.join(STATE_DIR, "libnp-helper.dylib")
LOCK = os.path.join(STATE_DIR, "poll.lock")
LOG = os.path.join(STATE_DIR, "helper.log")
ART_DIR = os.path.expanduser("~/.config/omniwm/shell/media-artwork")
ART_REL = "media-artwork"


def find_ctl():
    ctl = shutil.which("omniwmctl")
    if ctl:
        return ctl
    for candidate in ("/opt/homebrew/bin/omniwmctl", "/usr/local/bin/omniwmctl"):
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


def ensure_helper():
    os.makedirs(STATE_DIR, exist_ok=True)
    for path in (HELPER_SRC, WORKER, PERL):
        if not os.path.isfile(path):
            print(f"missing {path}", file=sys.stderr)
            return False
    try:
        if os.path.getmtime(LIB) >= os.path.getmtime(HELPER_SRC):
            return True
    except OSError:
        pass
    compilers = [["clang"], ["xcrun", "clang"]]
    tmp = LIB + ".tmp"
    last = ""
    for compiler in compilers:
        cmd = compiler + ["-dynamiclib", "-O2", "-fobjc-arc",
                          "-framework", "Foundation", "-framework", "AppKit",
                          "-o", tmp, HELPER_SRC]
        try:
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
        except (OSError, subprocess.TimeoutExpired) as exc:
            last = str(exc)
            continue
        if result.returncode == 0:
            os.replace(tmp, LIB)
            return True
        last = (result.stderr or result.stdout or "").strip()
    print(f"could not compile {HELPER_SRC}: {last}", file=sys.stderr)
    return False


def publish(state):
    ctl = find_ctl()
    if not ctl:
        print("omniwmctl not on PATH; cannot publish", file=sys.stderr)
        return False
    try:
        result = subprocess.run([ctl, "shell", "set", VAR, state],
                                capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"omniwmctl failed: {exc}", file=sys.stderr)
        return False
    return result.returncode == 0


def worker_env(mode, **extra):
    env = dict(os.environ)
    env["NP_MODE"] = mode
    env["NP_ART_DIR"] = ART_DIR
    env["NP_ART_REL"] = ART_REL
    for key, value in extra.items():
        if value is None:
            env.pop(key, None)
        else:
            env[key] = str(value)
    return env


def helper_state():
    result = subprocess.run([PERL, WORKER, LIB],
                            env=worker_env("state"),
                            capture_output=True, text=True, timeout=8)
    lines = (result.stdout or "").strip().splitlines()
    return lines[-1] if lines else ""


def run_cmd(name, arg):
    if not ensure_helper():
        return 2
    env = worker_env("cmd", NP_CMD=name, NP_CMD_ARG=arg)
    try:
        result = subprocess.run([PERL, WORKER, LIB], env=env, timeout=8)
        return 0 if result.returncode == 0 else 2
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"media command failed: {exc}", file=sys.stderr)
        return 2


def loop():
    if not ensure_helper():
        return 2
    os.makedirs(STATE_DIR, exist_ok=True)
    lock_fd = open(LOCK, "w")
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0  # already running
    stop = {"flag": False}
    child = {"proc": None}

    def handle_signal(signum, frame):
        stop["flag"] = True
        proc = child["proc"]
        if proc and proc.poll() is None:
            proc.terminate()

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGINT, handle_signal)
    delay = 1.0
    while not stop["flag"]:
        try:
            log = open(LOG, "w")
        except OSError:
            log = subprocess.DEVNULL
        try:
            proc = subprocess.Popen(
                [PERL, WORKER, LIB],
                env=worker_env("watch"),
                stdout=subprocess.PIPE, stderr=log, text=True, bufsize=1)
        except OSError as exc:
            print(f"helper launch failed: {exc}", file=sys.stderr)
            time.sleep(delay)
            delay = min(delay * 2, 15.0)
            continue
        child["proc"] = proc
        last_pub = 0.0
        for raw in proc.stdout:
            line = raw.strip()
            if not line:
                continue
            try:
                value = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(value, dict):
                continue
            delay = 1.0
            if publish(line):
                last_pub = time.monotonic()
        if log is not subprocess.DEVNULL:
            try:
                log.close()
            except OSError:
                pass
        if stop["flag"]:
            break
        # Helper exited: never leave media dark; retry with backoff.
        if last_pub == 0.0:
            time.sleep(delay)
            delay = min(delay * 2, 15.0)
        else:
            time.sleep(1.0)
    proc = child["proc"]
    if proc and proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--loop", action="store_true")
    ap.add_argument("--once", action="store_true")
    ap.add_argument("--publish", action="store_true")
    ap.add_argument("--cmd", nargs="+")
    args = ap.parse_args(argv)
    if args.cmd:
        name = args.cmd[0]
        arg = args.cmd[1] if len(args.cmd) > 1 else None
        return run_cmd(name, arg)
    if args.loop:
        return loop()
    if args.once:
        if not ensure_helper():
            return 2
        line = helper_state()
        if not line:
            return 2
        if args.publish:
            return 0 if publish(line) else 2
        print(line)
        return 0
    ap.print_help()
    return 0


if __name__ == "__main__":
    sys.exit(main())
