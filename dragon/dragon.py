#!/usr/bin/env python3
"""A dragon flies across the terminal and breathes fire.

Usage:  python3 dragon.py
Keys:   q / Ctrl-C  quit      space  fireball burst      f  toggle flame
"""

import math
import os
import random
import select
import signal
import sys
import termios
import time
import tty

# Dragon frames: 36 wide x 11 tall, facing right. One head (right),
# one big wing (left, raised in UP, lowered in DOWN). Mouth is the
# snout tip at row 4, col 33 (fire spawns just right of it).
UP = [
    "        /\\",
    "       /  \\",
    "      /    \\_",
    "     /       \\___          /\\",
    "    /           \\      ___/  \\__",
    "   /  \\_________\\___/ o     \\",
    "  /    \\            \\________\\",
    " /      \\______________________\\",
    "  \\     |      |           |   \\",
    "   \\___ |      |___      |___  \\",
    "          \\___/          \\___/",
]

DOWN = [
    "                             /\\",
    "                            /  \\",
    "         /\\               / o   \\",
    "        /  \\            /        \\",
    "       /    \\_        /  \\_______\\",
    "      /        \\_____/    \\        \\",
    "     /   \\___________\\      \\________\\",
    "    /     \\                   \\",
    "   /       \\__________________\\",
    "  /         |      |         |  \\",
    " /          \\___/           \\___/ ",
]

MOUTH_ROW, MOUTH_COL = 5, 35

BODY = (255, 170, 60)      # amber body
BELLY = (220, 120, 30)     # darker legs / underside rows
EYE = (255, 255, 255)

# Fire palette, hottest -> coldest. Index by remaining-life fraction.
FIRE = [
    (255, 236, 160), (255, 200, 80), (255, 140, 30),
    (230, 60, 15), (140, 20, 8), (70, 8, 5),
]
FIRE_CHARS = "*+·,·."


def rgb(c):
    return f"\x1b[38;2;{c[0]};{c[1]};{c[2]}m"


RESET = "\x1b[0m"
HIDE_CURSOR = "\x1b[?25l"
SHOW_CURSOR = "\x1b[?25h"
ALT_ENTER = "\x1b[?1049h"
ALT_EXIT = "\x1b[?1049l"
HOME = "\x1b[H"


class Particle:
    __slots__ = ("x", "y", "vx", "vy", "life", "max")

    def __init__(self, x, y, vx, vy, life):
        self.x, self.y, self.vx, self.vy = x, y, vx, vy
        self.life, self.max = life, life


class Dragon:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.x = -36.0
        self.speed = 7.0            # cols per second
        self.t = 0.0
        self.particles = []
        self.flame = True
        self.stars = [(random.randrange(w), random.randrange(h),
                       random.random()) for _ in range(max(10, w * h // 120))]
        self.frame = "up"
        self.flap_t = 0.0

    def resize(self, w, h):
        self.w, self.h = w, h
        self.stars = [(random.randrange(w), random.randrange(h),
                       random.random()) for _ in range(max(10, w * h // 120))]

    def y(self):
        return max(0, min(self.h - 11, self.h // 2 + round(math.sin(self.t * 1.3) * 1.5)))

    def mouth(self):
        return self.x + MOUTH_COL + 1, self.y() + MOUTH_ROW

    def breathe(self, dt):
        if not self.flame:
            return
        mx, my = self.mouth()
        for _ in range(3):
            self.particles.append(Particle(
                mx, my + random.uniform(-0.4, 0.4),
                random.uniform(4.0, 9.0), random.uniform(-1.2, 1.2),
                random.uniform(0.7, 1.3)))

    def burst(self):
        mx, my = self.mouth()
        for _ in range(50):
            self.particles.append(Particle(
                mx, my + random.uniform(-1.0, 1.0),
                random.uniform(6.0, 16.0), random.uniform(-2.5, 2.5),
                random.uniform(0.9, 1.8)))

    def step(self, dt):
        self.t += dt
        self.x += self.speed * dt
        if self.x > self.w + 4:
            self.x = -36.0
        self.flap_t += dt
        if self.flap_t > 0.14:
            self.flap_t = 0.0
            self.frame = "down" if self.frame == "up" else "up"
        self.breathe(dt)
        keep = []
        for p in self.particles:
            p.life -= dt
            if p.life <= 0:
                continue
            p.vy += 2.2 * dt          # flame drifts up, then falls
            p.vx *= (1 - 1.6 * dt)    # drag
            p.x += p.vx * dt
            p.y += p.vy * dt
            if 0 <= p.x < self.w and 0 <= p.y < self.h:
                keep.append(p)
        self.particles = keep

    def art(self):
        return UP if self.frame == "up" else DOWN

    def render(self):
        grid = [[" "] * self.w for _ in range(self.h)]
        cols = [[None] * self.w for _ in range(self.h)]
        for sx, sy, ph in self.stars:
            if 0 <= sx < self.w and 0 <= sy < self.h:
                if math.sin(self.t * 2 + ph * 6.28) > 0.3:
                    grid[sy][sx], cols[sy][sx] = "·", (120, 120, 130)
        dy = self.y()
        for r, row in enumerate(self.art()):
            yy = dy + r
            if not (0 <= yy < self.h):
                continue
            for c, ch in enumerate(row):
                xx = int(round(self.x)) + c
                if 0 <= xx < self.w and ch != " ":
                    grid[yy][xx] = ch
                    cols[yy][xx] = EYE if ch == "o" else (BELLY if r >= 7 else BODY)
        for p in self.particles:
            xi, yi = int(p.x), int(p.y)
            if 0 <= xi < self.w and 0 <= yi < self.h:
                frac = p.life / p.max
                idx = min(len(FIRE) - 1, int((1 - frac) * len(FIRE)))
                grid[yi][xi] = FIRE_CHARS[idx]
                cols[yi][xi] = FIRE[idx]
        lines = []
        for r in range(self.h):
            out, cur = [], None
            for c in range(self.w):
                if cols[r][c] != cur:
                    out.append(rgb(cols[r][c]) if cols[r][c] else RESET)
                    cur = cols[r][c]
                out.append(grid[r][c])
            lines.append("".join(out) + RESET)
        return "\n".join(lines)


def read_key():
    try:
        r, _, _ = select.select([sys.stdin], [], [], 0)
    except (ValueError, OSError):
        return None
    if not r:
        return None
    ch = os.read(0, 1)
    return ch.decode(errors="ignore") if ch else None


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--frames":
        d = Dragon(80, 24)
        for name in ("up", "down"):
            d.frame = name
            print(f"[{name}]")
            for row in d.art():
                print(repr(row))
            print()
        return

    if not sys.stdin.isatty():
        sys.exit("dragon.py needs a terminal (tty).")

    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    win = os.get_terminal_size()
    dragon = Dragon(win.columns, win.lines)
    resized = []

    def on_resize(*_):
        resized.append(True)

    signal.signal(signal.SIGWINCH, on_resize)
    signal.signal(signal.SIGINT, lambda *_: sys.exit(130))

    try:
        tty.setraw(fd)
        sys.stdout.write(ALT_ENTER + HIDE_CURSOR)
        sys.stdout.flush()
        prev = time.monotonic()
        while True:
            now = time.monotonic()
            dt = min(now - prev, 0.1)
            prev = now
            if resized:
                resized.clear()
                win = os.get_terminal_size()
                dragon.resize(win.columns, win.lines)
            key = read_key()
            if key in ("q", "\x03"):
                break
            elif key == " ":
                dragon.burst()
            elif key in ("f", "F"):
                dragon.flame = not dragon.flame
            dragon.step(dt)
            sys.stdout.write(HOME + dragon.render())
            sys.stdout.flush()
            time.sleep(max(0.0, 1 / 30 - dt))
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        sys.stdout.write(SHOW_CURSOR + ALT_EXIT)
        sys.stdout.flush()


if __name__ == "__main__":
    main()
