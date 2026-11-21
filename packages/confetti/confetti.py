#!/usr/bin/env python3
"""Confetti burst overlay for Hyprland (wlr-layer-shell, click-through)."""
import math
import random
import sys
import time

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import GLib, Gtk, GtkLayerShell  # noqa: E402

# usage: confetti [duration-seconds] [top|center|cannons]
DURATION = float(sys.argv[1]) if len(sys.argv) > 1 else 9.0
MODE = sys.argv[2] if len(sys.argv) > 2 else "top"
COLORS = [
    (0.97, 0.26, 0.35), (1.0, 0.76, 0.03), (0.18, 0.80, 0.44),
    (0.20, 0.60, 0.98), (0.61, 0.35, 0.96), (1.0, 0.45, 0.10),
    (0.95, 0.40, 0.75), (0.10, 0.85, 0.85),
]
GRAVITY = 900.0


class Piece:
    def __init__(self, x, y, vx, vy):
        self.x, self.y, self.vx, self.vy = x, y, vx, vy
        k = random.uniform(0.6, 1.5)
        self.w = random.uniform(7, 15) * k
        self.h = random.uniform(4, 9) * k
        self.rot = random.uniform(0, math.tau)
        self.vrot = random.uniform(-12, 12)
        self.flip = random.uniform(0, math.tau)
        self.vflip = random.uniform(1.5, 16) * random.choice((-1, 1))
        self.color = random.choice(COLORS)
        self.round = random.random() < 0.25
        self.sway = random.uniform(0, math.tau)
        self.sway_f = random.uniform(1.0, 4.5)
        self.sway_a = random.uniform(8, 110)
        self.term = random.uniform(240, 600)  # per-piece fall speed
        self.wind_k = random.uniform(0.3, 1.4)  # how much wind grabs it
        self.delay = 0.0
        self.drag = random.uniform(0.972, 0.99)  # light vs heavy paper

    def step(self, dt, t):
        if self.delay > 0:
            self.delay -= dt
            return
        self.vy += GRAVITY * dt
        d = self.drag ** (dt * 60)
        self.vx *= d
        self.vy *= d
        # face-on to the air (wide on screen) falls slower than edge-on
        face = abs(math.cos(self.flip))
        term = self.term * (1.25 - 0.75 * face)
        if self.vy > term:
            self.vy += (term - self.vy) * min(1.0, dt * 5)
        self.sway += dt * self.sway_f
        self.x += (self.vx + math.sin(self.sway) * self.sway_a
                   + wind(self.x, self.y, t) * self.wind_k) * dt
        self.y += self.vy * dt
        self.rot += self.vrot * dt
        self.flip += self.vflip * dt


def wind(x, y, t):
    # slow drifting gusts that vary across the screen
    return (70 * math.sin(x / 420 + t * 0.6)
            + 45 * math.sin(x / 160 - y / 300 + t * 1.7)
            + 25 * math.sin(y / 90 + t * 2.9))


class Confetti(Gtk.Window):
    def __init__(self):
        super().__init__()
        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_namespace(self, "confetti")
        GtkLayerShell.set_exclusive_zone(self, -1)
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)
        for edge in (GtkLayerShell.Edge.TOP, GtkLayerShell.Edge.BOTTOM,
                     GtkLayerShell.Edge.LEFT, GtkLayerShell.Edge.RIGHT):
            GtkLayerShell.set_anchor(self, edge, True)

        self.set_app_paintable(True)
        visual = self.get_screen().get_rgba_visual()
        if visual:
            self.set_visual(visual)

        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.connect("realize", lambda *_: self.input_shape_combine_region(cairo.Region()))

        self.pieces = []
        self.started = False
        self.t0 = time.monotonic()
        self.last = self.t0
        self.area.add_tick_callback(self.tick)

    def spawn(self):
        W, H = self.get_allocated_width(), self.get_allocated_height()
        if MODE == "top":
            reach = W / 2 / 1.1
            for _ in range(1300):
                # aimed cone, dense core + wild outliers (not an even fan)
                spread = 0.55 if random.random() < 0.6 else 1.3
                ang = math.pi / 2 + random.gauss(0, spread)
                # skewed speeds: mostly slow-mid, rare fast ones reach the edges
                f = min(1.25, random.betavariate(1.4, 3.0) * 2.2)
                f *= random.uniform(0.85, 1.15)
                vx = math.cos(ang) * reach * f * 2.2
                vy = math.sin(ang) * reach * f * 0.45
                p = Piece(W / 2 + random.uniform(-6, 6), -5, vx, vy)
                # single blast: ~0.1s spread, faster pieces leave first
                p.delay = (1.07 - f) * 0.09 + random.uniform(0, 0.02)
                self.pieces.append(p)
            return
        if MODE == "center":
            reach = W / 2 / 1.1  # drag stops a piece at ~1.1 * v px
            for _ in range(700):
                ang = random.uniform(0, math.tau)
                f = math.sqrt(random.uniform(0.02, 1.15))  # some overshoot edges
                vx = math.cos(ang) * reach * f
                vy = math.sin(ang) * reach * f * (H / W) * 1.4 - 350
                self.pieces.append(Piece(W / 2, H / 2, vx, vy))
            return
        # two cannons from bottom corners + a rain from the top
        for side in (0, 1):
            x0 = 0 if side == 0 else W
            for _ in range(220):
                ang = math.radians(random.uniform(55, 80))
                spd = random.uniform(900, 1700)
                vx = math.cos(ang) * spd * (1 if side == 0 else -1)
                vy = -math.sin(ang) * spd
                self.pieces.append(Piece(x0, H, vx, vy))
        for _ in range(250):
            self.pieces.append(Piece(random.uniform(0, W), random.uniform(-H * 0.6, -10),
                                     random.uniform(-60, 60), random.uniform(0, 200)))

    def tick(self, _widget, _clock):
        now = time.monotonic()
        if not self.started:
            # layer surface starts tiny; wait for the compositor's full-size configure
            win = self.get_window()
            mon = win and self.get_display().get_monitor_at_window(win)
            geo = mon.get_geometry() if mon else None
            w = self.get_allocated_width()
            if geo and w >= geo.width - 2:
                self.started = True
                self.t0 = self.last = now
                self.spawn()
            elif now - self.t0 > 3:
                Gtk.main_quit()
                return GLib.SOURCE_REMOVE
            self.last = now
            return GLib.SOURCE_CONTINUE
        dt = min(now - self.last, 1 / 30)
        self.last = now
        H = self.get_allocated_height()
        for p in self.pieces:
            p.step(dt, now - self.t0)
        self.pieces = [p for p in self.pieces if p.y < H + 40]
        self.area.queue_draw()
        if now - self.t0 > DURATION or (self.started and not self.pieces):
            Gtk.main_quit()
            return GLib.SOURCE_REMOVE
        return GLib.SOURCE_CONTINUE

    def on_draw(self, _w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        fade = max(0.0, min(1.0, (DURATION - (time.monotonic() - self.t0)) / 1.0))
        for p in self.pieces:
            if p.delay > 0:
                continue
            cr.save()
            cr.translate(p.x, p.y)
            cr.rotate(p.rot)
            sx = abs(math.cos(p.flip)) * 0.85 + 0.15
            shade = 0.7 + 0.3 * abs(math.cos(p.flip))
            r, g, b = p.color
            cr.set_source_rgba(r * shade, g * shade, b * shade, fade)
            if p.round:
                cr.scale(sx, 1)
                cr.arc(0, 0, p.h * 0.6, 0, math.tau)
            else:
                cr.rectangle(-p.w * sx / 2, -p.h / 2, p.w * sx, p.h)
            cr.fill()
            cr.restore()
        return False


win = Confetti()
win.show_all()
Gtk.main()
