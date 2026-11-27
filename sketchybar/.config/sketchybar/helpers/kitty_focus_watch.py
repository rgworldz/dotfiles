# Runs under kitty's Python (`kitty +runpy`). One process asks kitty for the
# focused pane and tells sketchybar only when the title changes.
#
# A full `ls` wakes kitty itself (~2ms). At 20Hz that was several percent of a
# core all the time. While kitty is frontmost we poll at 5Hz, which still
# notices a pane switch within a fifth of a second. While another app is
# frontmost we only re-read a one-line file and do not touch kitty at all.
import json
import os
import subprocess
import time

PID_PATH = "/tmp/sketchybar-kitty-focus.pid"
FRONT_APP_PATH = "/tmp/sketchybar-front-app"
ACTIVE_SECONDS = 0.2
IDLE_SECONDS = 0.5
SOCKET_REFRESH_SECONDS = 5.0
SHELLS = {
    "fish",
    "zsh",
    "bash",
    "sh",
    "dash",
    "ksh",
    "tcsh",
    "csh",
    "nu",
    "login",
}


def sketchybar_bin():
    candidate = "/opt/homebrew/bin/sketchybar"
    if os.access(candidate, os.X_OK):
        return candidate
    return "sketchybar"


SKETCHYBAR = sketchybar_bin()


def trigger(title):
    try:
        subprocess.run(
            [SKETCHYBAR, "--trigger", "kitty_pane", "TITLE=" + title],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
            check=False,
        )
        return True
    except (OSError, subprocess.TimeoutExpired):
        return False


def front_is_kitty():
    # Missing file means sketchybar has not published the front app yet.
    # Keep polling so the bar still tracks panes during startup.
    try:
        with open(FRONT_APP_PATH, encoding="utf-8") as handle:
            name = handle.read().strip().lower()
    except OSError:
        return True
    return name == "kitty"


def short_cwd(cwd, home):
    if cwd == home:
        return "~"
    prefix = home + "/"
    if home and cwd.startswith(prefix):
        return "~" + cwd[len(home) :]
    return cwd


def display_title(window, home):
    # Same choice as items/window_title.lua: a shell shows the directory, anything
    # else (fx, for example) shows the program name.
    cwd = window.get("cwd") or (window.get("env") or {}).get("PWD") or ""
    processes = window.get("foreground_processes") or []
    commands = " ".join(
        " ".join(str(part) for part in (process.get("cmdline") or []))
        for process in processes
    )
    commands = commands + " " + str(window.get("last_reported_cmdline") or "")
    if "codex" in commands.lower() and window.get("at_prompt") is not True:
        return "Codex"
    if processes:
        process = max(processes, key=lambda item: item.get("pid") or 0)
        cmdline = [str(part) for part in (process.get("cmdline") or [])]
        raw = cmdline[0].rsplit("/", 1)[-1].lower() if cmdline else ""
        name = raw.lstrip("-")
        if name in SHELLS:
            return short_cwd(cwd, home) if cwd else (window.get("title") or "")
        if name in ("node", "python", "python3"):
            script = cmdline[1] if len(cmdline) > 1 and cmdline[1] else name
            return script.rsplit("/", 1)[-1]
        if name:
            return name
        if cwd:
            return short_cwd(cwd, home)
        return window.get("title") or ""
    if cwd:
        return short_cwd(cwd, home)
    return window.get("title") or ""


def window_signature(window):
    processes = window.get("foreground_processes") or []
    commands = []
    for process in sorted(processes, key=lambda item: item.get("pid") or 0):
        cmdline = process.get("cmdline") or []
        commands.append("\0".join(str(part) for part in cmdline))
    return "\0".join(
        [
            str(window.get("id") or ""),
            str(window.get("cwd") or ""),
            "1" if window.get("at_prompt") else "0",
            str(window.get("last_reported_cmdline") or ""),
            "\n".join(commands),
        ]
    )


def list_sockets():
    temp_dir = os.environ.get("TMPDIR", "").rstrip("/")
    if not temp_dir:
        return []
    try:
        names = os.listdir(temp_dir)
    except OSError:
        return []
    found = []
    for name in names:
        if name.startswith("kitty-") and name.endswith(".sock"):
            path = os.path.join(temp_dir, name)
            if os.path.exists(path):
                found.append("unix:" + path)
    return found


class PanePoller:
    def __init__(self, remote_control):
        self.remote_control = remote_control
        self.encrypter = remote_control.NoEncryption()
        self.addresses = []
        self.next_socket_scan = 0.0

    def refresh_sockets(self, force=False):
        now = time.monotonic()
        if not force and self.addresses and now < self.next_socket_scan:
            return
        self.addresses = list_sockets()
        self.next_socket_scan = now + SOCKET_REFRESH_SECONDS

    def focused_window(self):
        self.refresh_sockets()
        stale = False
        for address in self.addresses:
            try:
                response = self.remote_control.do_io(
                    address,
                    self.remote_control.create_basic_command("ls", {}),
                    False,
                    2.0,
                    self.encrypter,
                )
            except Exception:
                stale = True
                continue
            if not isinstance(response, dict) or not response.get("ok"):
                continue
            data = response.get("data")
            if isinstance(data, str):
                try:
                    data = json.loads(data)
                except json.JSONDecodeError:
                    continue
            window = focused_from_tree(data)
            if window is not None:
                return window
        if stale:
            self.next_socket_scan = 0.0
        return None


def focused_from_tree(data):
    if not isinstance(data, list):
        return None
    for os_window in data:
        if not isinstance(os_window, dict) or not os_window.get("is_focused"):
            continue
        for tab in os_window.get("tabs") or []:
            if not isinstance(tab, dict) or not tab.get("is_active"):
                continue
            for window in tab.get("windows") or []:
                if isinstance(window, dict) and window.get("is_focused"):
                    return window
    return None


def main():
    import kitty.remote_control as remote_control

    with open(PID_PATH, "w", encoding="utf-8") as pid_file:
        pid_file.write(str(os.getpid()))

    home = os.environ.get("HOME", "")
    poller = PanePoller(remote_control)
    last = None
    while True:
        try:
            if not front_is_kitty():
                last = None
                time.sleep(IDLE_SECONDS)
                continue
            window = poller.focused_window()
            signature = window_signature(window) if window else ""
            if signature and signature != last:
                title = display_title(window, home).replace("\n", " ").strip()
                if title and trigger(title):
                    last = signature
        except Exception:
            # One bad response must not kill the watcher. The bar falls back
            # to the slow routine tick, and the next loop tries again.
            last = None
        time.sleep(ACTIVE_SECONDS)


if __name__ == "__main__":
    main()
