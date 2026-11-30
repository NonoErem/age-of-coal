#!/usr/bin/env python3
"""Makes every sound of the game from scratch (no recordings), into audio/*.ogg.

Run from the project folder:  python3 tools/make_sounds.py
Needs numpy, scipy and ffmpeg. The output is deterministic (fixed seeds), so re-running gives the same files.
Loops are made seamless by cross-fading their tail into their head.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")


# ---------- building blocks ----------

def rng(seed):
    return np.random.default_rng(seed)


def white(n, r):
    return r.standard_normal(n)


def pink(n, r):
    # Voss-like: filter white noise with a 1/f approximation (Paul Kellet's filter).
    w = white(n, r)
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    return signal.lfilter(b, a, w) * 8.0


def brown(n, r):
    w = white(n, r)
    out = signal.lfilter([1.0], [1.0, -0.995], w)
    out -= signal.lfilter([1.0], [1.0, -0.9995], out) * 0.0  # keep it simple
    return out / (np.max(np.abs(out)) + 1e-9)


def lowpass(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def highpass(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bandpass(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def smooth_curve(n, points, r, lo, hi):
    """A slow random curve between lo and hi, through `points` control points (periodic, for loops)."""
    ctrl = r.uniform(lo, hi, points)
    ctrl = np.append(ctrl, ctrl[0])
    xs = np.linspace(0, n, points + 1)
    t = np.arange(n)
    # cosine interpolation between control points
    idx = np.minimum((t / n * points).astype(int), points - 1)
    f = (t - xs[idx]) / (xs[idx + 1] - xs[idx])
    f = (1 - np.cos(f * np.pi)) / 2
    return ctrl[idx] * (1 - f) + ctrl[idx + 1] * f


def env(n, attack, decay):
    """Attack in samples, then exponential decay with time constant `decay` seconds."""
    t = np.arange(n) / SR
    e = np.exp(-t / decay)
    a = max(1, int(attack))
    e[:a] *= np.linspace(0, 1, a)
    return e


def metal_hit(r, freq, length=0.5, decay=0.12, bright=1.0):
    """A struck piece of metal: a few inharmonic partials plus a click."""
    n = int(length * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, d in [(1.0, 1.0, 1.0), (2.76, 0.5 * bright, 0.6), (5.40, 0.3 * bright, 0.4), (8.93, 0.15 * bright, 0.25)]:
        f = freq * ratio * r.uniform(0.99, 1.01)
        out += amp * np.sin(2 * np.pi * f * t + r.uniform(0, 6.28)) * np.exp(-t / (decay * d))
    click = white(n, r) * np.exp(-t / 0.004) * 0.6
    return out + highpass(click, 1500)


def thud(r, freq=70, length=0.4, decay=0.08):
    n = int(length * SR)
    t = np.arange(n) / SR
    sweep = freq * (1 + 1.5 * np.exp(-t / 0.02))
    body = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * np.exp(-t / decay)
    knock = lowpass(white(n, r), 900) * np.exp(-t / 0.015)
    return body + knock * 0.8


def mx(*parts):
    """Adds sounds of different lengths (the shorter ones are padded with silence)."""
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def reverb(x, seconds=0.8, wet=0.3, r=None, damp=3000):
    r = r or rng(99)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = white(n, r) * np.exp(-t / (seconds / 5))
    ir = lowpass(ir, damp)
    ir[0] = 0
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    w = signal.fftconvolve(x, ir)[: len(x)]
    return x * (1 - wet) + w * wet


def place(buf, snd, at, gain=1.0):
    """Adds snd into buf at sample index `at`, wrapping around (for loops)."""
    n = len(buf)
    at = at % n
    end = at + len(snd)
    if end <= n:
        buf[at:end] += snd * gain
    else:
        k = n - at
        buf[at:] += snd[:k] * gain
        buf[: end - n] += snd[k:] * gain


def make_loop(x, fade_s=1.0):
    """x is longer than the loop by fade_s: the extra tail is cross-faded into the head."""
    f = int(fade_s * SR)
    body = x[:-f].copy()
    tail = x[-f:]
    ramp = np.linspace(0, 1, f)
    body[:f] = body[:f] * ramp + tail * (1 - ramp)
    return body


def norm(x, peak=0.8):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def rms_norm(x, target=0.12, peak=0.9):
    r = np.sqrt(np.mean(x ** 2)) + 1e-9
    x = x / r * target
    m = np.max(np.abs(x))
    if m > peak:
        x = x / m * peak
    return x


def fade_out(x, s=0.05):
    n = int(s * SR)
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def save(name, x, quality=3):
    os.makedirs(OUT, exist_ok=True)
    x = np.clip(x, -1, 1)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wavfile.write(tmp.name, SR, (x * 32767).astype(np.int16))
        path = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp.name, "-c:a", "libvorbis", "-q:a", str(quality), path], check=True)
    os.unlink(tmp.name)
    print("  %-14s %5.1fs %6.1f kB" % (name, len(x) / SR, os.path.getsize(path) / 1024))


# ---------- loops ----------

def wind():
    r = rng(1)
    L, F = 24.0, 2.0
    n = int((L + F) * SR)
    base = pink(n, r)
    gust = smooth_curve(n, 9, r, 0.25, 1.0)
    tone = smooth_curve(n, 7, r, 300, 900)
    # a time-varying band: filter in blocks with the cutoff of each block
    out = np.zeros(n)
    blk = 2048
    zi = None
    for i in range(0, n, blk):
        c = float(np.mean(tone[i:i + blk]))
        b, a = signal.butter(2, [c * 0.5 / (SR / 2), c * 1.6 / (SR / 2)], "band")
        if zi is None:
            zi = signal.lfilter_zi(b, a) * 0
        seg, zi = signal.lfilter(b, a, base[i:i + blk], zi=zi)
        out[i:i + blk] = seg
    out = out * gust + lowpass(brown(n, r), 120) * 0.6
    return rms_norm(make_loop(out, F), 0.10)


def mines():
    r = rng(2)
    L, F = 16.0, 1.0
    n = int((L + F) * SR)
    rumble = lowpass(brown(n, r), 110) * 1.4 * smooth_curve(n, 5, r, 0.6, 1.0)
    buf = rumble
    # picks and hammers on rock, irregular
    t = 0.2
    while t < L + F - 0.5:
        hit = metal_hit(r, r.uniform(900, 1500), 0.25, 0.04, 0.7)
        hit = lowpass(hit, 3500)
        place(buf, hit, int(t * SR), r.uniform(0.12, 0.3))
        t += r.choice([0.55, 0.6, 0.65, 1.3, 1.9])
    # ore carts rolling on rails now and then
    for start in [3.0, 10.5]:
        m = int(2.4 * SR)
        cart = bandpass(white(m, r), 150, 700) * np.hanning(m) * 0.5
        for k in range(6):
            place(cart, metal_hit(r, 420, 0.15, 0.03, 0.4), int((0.25 + k * 0.33) * SR), 0.18)
        place(buf, cart, int(start * SR), 0.9)
    # a stone tumbling down a chute
    m = int(1.2 * SR)
    chute = bandpass(white(m, r), 200, 2000) * env(m, 0.05 * SR, 0.35) * 0.4
    place(buf, chute, int(7.2 * SR))
    return rms_norm(make_loop(reverb(buf, 0.9, 0.25), F), 0.11)


def furnace():
    r = rng(3)
    L, F = 14.0, 1.5
    n = int((L + F) * SR)
    t = np.arange(n) / SR
    roar = bandpass(pink(n, r), 90, 650) * smooth_curve(n, 8, r, 0.7, 1.0)
    breath = lowpass(white(n, r), 2500) * 0.15 * smooth_curve(n, 11, r, 0.3, 1.0)
    thrum = np.sin(2 * np.pi * 43 * t) * 0.25 * (0.8 + 0.2 * np.sin(2 * np.pi * t / L * 3))
    buf = roar + breath + thrum
    # crackle of fire and sparks
    for _ in range(int(L * 9)):
        m = int(0.02 * SR)
        c = highpass(white(m, r), 1800) * np.exp(-np.arange(m) / (0.003 * SR))
        place(buf, c, int(r.uniform(0, L + F) * SR), r.uniform(0.05, 0.25))
    # a tap of molten metal: a low rush every so often
    m = int(3.0 * SR)
    rush = bandpass(white(m, r), 60, 300) * np.hanning(m) * 0.9
    place(buf, rush, int(5.0 * SR))
    return rms_norm(make_loop(buf, F), 0.11)


def mill():
    r = rng(4)
    beat = 0.8
    L, F = beat * 16, beat * 2
    n = int((L + F) * SR)
    t = np.arange(n) / SR
    whir = bandpass(white(n, r), 400, 1200) * 0.12 + np.sin(2 * np.pi * 110 * t) * 0.05 + np.sin(2 * np.pi * 220.5 * t) * 0.03
    buf = whir
    k = 0
    tt = 0.0
    while tt < L + F - 0.4:
        # the main stroke, then a lighter answer half a beat later
        place(buf, mx(metal_hit(r, 310 * r.uniform(0.98, 1.02), 0.6, 0.09, 0.8), thud(r, 60, 0.4, 0.06) * 0.8), int(tt * SR), 0.5)
        place(buf, metal_hit(r, 620, 0.3, 0.05, 0.6), int((tt + beat / 2) * SR), 0.2)
        if k % 4 == 3:
            m = int(0.9 * SR)
            hiss = highpass(white(m, r), 2500) * env(m, 0.04 * SR, 0.25) * 0.5
            place(buf, hiss, int((tt + beat * 0.6) * SR))
        k += 1
        tt += beat
    return rms_norm(make_loop(lowpass(reverb(buf, 1.0, 0.3), 4500), F), 0.11)


def rail():
    r = rng(5)
    L, F = 20.0, 2.0
    n = int((L + F) * SR)
    buf = lowpass(brown(n, r), 90) * 0.4
    # a train passing in the distance: clickety-clack pairs, swelling and fading
    start, dur = 3.0, 13.0
    m = int(dur * SR)
    pas = np.zeros(m)
    tt = 0.0
    gap = 0.95
    while tt < dur - 0.3:
        for d in (0.0, 0.14):
            place(pas, mx(thud(r, 90, 0.2, 0.03), metal_hit(r, 700, 0.15, 0.02, 0.3) * 0.4), int((tt + d) * SR), 1.0)
        tt += gap
    chug = bandpass(white(m, r), 120, 500) * (0.5 + 0.5 * np.sin(2 * np.pi * np.arange(m) / SR * 2.1)) * 0.5
    swell = np.sin(np.linspace(0, np.pi, m)) ** 2
    pas = lowpass((pas + chug) * swell, 1600)
    place(buf, pas, int(start * SR))
    # a far whistle
    m = int(1.4 * SR)
    tw = np.arange(m) / SR
    whistle = (np.sin(2 * np.pi * 466 * tw) + 0.6 * np.sin(2 * np.pi * 587 * tw) + 0.3 * np.sin(2 * np.pi * 698 * tw)) * np.hanning(m) * 0.08
    place(buf, lowpass(whistle + bandpass(white(m, r), 400, 900) * 0.02 * np.hanning(m), 2000), int(4.0 * SR))
    return rms_norm(make_loop(reverb(buf, 1.5, 0.4), F), 0.09)


def drone():
    r = rng(6)
    L, F = 24.0, 3.0
    n = int((L + F) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f, a in [(55.0, 0.5), (55.4, 0.4), (82.2, 0.25), (110.7, 0.12), (77.8, 0.18)]:
        out += a * np.sin(2 * np.pi * f * t + r.uniform(0, 6.28))
    out *= smooth_curve(n, 6, r, 0.6, 1.0)
    air = bandpass(pink(n, r), 150, 500) * 0.25 * smooth_curve(n, 5, r, 0.2, 1.0)
    # a metallic groan, slowly bending
    m = int(5.0 * SR)
    tm = np.arange(m) / SR
    fr = 196 * (1 - 0.06 * tm / 5.0)
    groan = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.hanning(m) * 0.12
    groan = bandpass(groan + white(m, r) * 0.02 * np.hanning(m), 120, 900)
    out = out + air
    place(out, groan, int(11 * SR))
    return rms_norm(make_loop(reverb(out, 2.0, 0.35), F), 0.10)


def hum():
    r = rng(7)
    L, F = 6.0, 1.0
    n = int((L + F) * SR)
    t = np.arange(n) / SR
    out = sum(a * np.sin(2 * np.pi * f * t) for f, a in [(100, 0.5), (200, 0.3), (300, 0.18), (400, 0.08)])
    out *= 0.85 + 0.15 * np.sin(2 * np.pi * t * 0.5)
    buzz = highpass(white(n, r), 3000) * 0.03 * (0.5 + 0.5 * np.sin(2 * np.pi * 100 * t) ** 8)
    return rms_norm(make_loop(out + buzz, F), 0.08)


def creatures():
    r = rng(8)
    L, F = 18.0, 2.0
    n = int((L + F) * SR)
    buf = lowpass(brown(n, r), 200) * 0.2
    # chittering: fast bursts of clicks
    for start in r.uniform(0, L, 7):
        m = int(r.uniform(0.4, 0.9) * SR)
        burst = np.zeros(m)
        rate = r.uniform(18, 30)
        for k in range(int(m / SR * rate)):
            c = int(0.006 * SR)
            click = bandpass(white(c, r), 1500, 4000) * np.hanning(c)
            place(burst, click, int(k / rate * SR), r.uniform(0.4, 1.0))
        burst *= np.hanning(m)
        place(buf, burst, int(start * SR), 0.35)
    # low groaning calls, pitch bending down
    for start, f0 in [(2.0, 120), (9.5, 95), (14.0, 140)]:
        m = int(2.2 * SR)
        tm = np.arange(m) / SR
        fr = f0 * (1.2 - 0.35 * tm / 2.2) * (1 + 0.03 * np.sin(2 * np.pi * 7 * tm))
        ph = np.cumsum(fr) / SR * 2 * np.pi
        call = (np.sin(ph) + 0.5 * np.sin(2 * ph + np.sin(ph * 0.5) * 2)) * np.hanning(m)
        call = bandpass(call + white(m, r) * 0.15 * np.hanning(m), 70, 1200)
        place(buf, call, int(start * SR), 0.35)
    return rms_norm(make_loop(reverb(buf, 1.8, 0.45), F), 0.09)


# ---------- one-shots ----------

def mg_burst():
    r = rng(20)
    n = int(1.6 * SR)
    buf = np.zeros(n)
    shots = 7
    for k in range(shots):
        m = int(0.18 * SR)
        tm = np.arange(m) / SR
        crack = highpass(white(m, r), 900) * np.exp(-tm / 0.012)
        body = lowpass(white(m, r), 500) * np.exp(-tm / 0.03)
        place(buf, crack * 0.8 + body, int(k * 0.085 * SR), r.uniform(0.7, 1.0))
    buf = lowpass(buf, 3500)  # a little distance
    return fade_out(norm(reverb(buf, 1.2, 0.4), 0.7), 0.2)


def battery():
    r = rng(21)
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    boom = lowpass(white(n, r), 250) * np.exp(-t / 0.35) * 2
    sub = np.sin(2 * np.pi * 38 * t * (1 + 0.5 * np.exp(-t / 0.05))) * np.exp(-t / 0.4)
    crack = highpass(white(n, r), 600) * np.exp(-t / 0.02) * 0.5
    x = boom + sub + crack
    return fade_out(norm(reverb(x, 2.5, 0.5, damp=1200), 0.85), 0.5)


def crash():
    r = rng(22)
    n = int(2.5 * SR)
    t = np.arange(n) / SR
    x = lowpass(white(n, r), 1800) * np.exp(-t / 0.5) + thud(r, 50, 2.5, 0.3) * 0.8
    for _ in range(14):
        place(x, metal_hit(r, r.uniform(200, 700), 0.4, 0.06, 0.6), int(r.uniform(0.05, 1.4) * SR), r.uniform(0.1, 0.3))
        place(x, thud(r, r.uniform(80, 160), 0.2, 0.03), int(r.uniform(0.1, 1.8) * SR), r.uniform(0.2, 0.5))
    return fade_out(norm(reverb(x, 1.5, 0.35), 0.8), 0.4)


def screech():
    r = rng(23)
    n = int(1.8 * SR)
    t = np.arange(n) / SR
    fr = 520 * (1 + 0.6 * np.exp(-t / 0.3)) * (1 + 0.05 * np.sin(2 * np.pi * 23 * t))
    ph = np.cumsum(fr) / SR * 2 * np.pi
    x = (np.sin(ph) + 0.4 * np.sin(1.5 * ph) + 0.25 * np.sign(np.sin(ph)) * 0.3) * env(n, 0.05 * SR, 0.5)
    x = bandpass(x + white(n, r) * 0.2 * env(n, 0.05 * SR, 0.4), 250, 3000)
    return fade_out(norm(reverb(lowpass(x, 2500), 2.0, 0.55), 0.6), 0.3)


def build():
    r = rng(30)
    n = int(1.0 * SR)
    x = np.zeros(n)
    for k, f in enumerate([180, 200, 170]):
        place(x, mx(thud(r, f, 0.25, 0.04) * 0.8, lowpass(metal_hit(r, 1100, 0.2, 0.03, 0.5), 3000) * 0.3), int(k * 0.16 * SR))
    place(x, thud(r, 70, 0.5, 0.1), int(0.55 * SR), 0.9)
    return fade_out(norm(reverb(x, 0.4, 0.2), 0.6), 0.1)


def demolish():
    r = rng(31)
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    x = lowpass(white(n, r), 1200) * env(n, 0.01 * SR, 0.35) * 0.8 + thud(r, 60, 1.4, 0.2)
    for _ in range(10):
        place(x, thud(r, r.uniform(120, 300), 0.15, 0.02), int(r.uniform(0.05, 0.9) * SR), r.uniform(0.15, 0.4))
    return fade_out(norm(reverb(x, 0.6, 0.25), 0.6), 0.2)


def upgrade():
    r = rng(32)
    n = int(1.3 * SR)
    x = np.zeros(n)
    for k in range(5):  # a ratchet tightening
        place(x, lowpass(metal_hit(r, 1600, 0.08, 0.012, 0.8), 5000) * 0.5, int(k * 0.07 * SR))
    place(x, metal_hit(r, 880, 1.0, 0.35, 0.5), int(0.42 * SR), 0.5)  # a bell-like ring
    return fade_out(norm(reverb(x, 0.6, 0.25), 0.55), 0.2)


def coin():
    r = rng(33)
    n = int(0.9 * SR)
    x = np.zeros(n)
    place(x, lowpass(white(int(0.05 * SR), r), 2000) * np.hanning(int(0.05 * SR)) * 0.4, 0)  # the drawer
    place(x, metal_hit(r, 2093, 0.7, 0.18, 0.4), int(0.05 * SR), 0.4)
    place(x, metal_hit(r, 2637, 0.7, 0.18, 0.4), int(0.13 * SR), 0.35)
    return fade_out(norm(x, 0.45), 0.1)


def telegraph():
    r = rng(34)
    pattern = [0.06, 0.06, 0.18, 0.06, 0.18, 0.06, 0.06]  # down durations: dots and dashes
    n = int(1.6 * SR)
    x = np.zeros(n)
    tt = 0.02
    for d in pattern:
        down = mx(metal_hit(r, 1250, 0.12, 0.015, 0.9) * 0.6, thud(r, 220, 0.1, 0.01) * 0.4)
        up = metal_hit(r, 1500, 0.08, 0.01, 0.9) * 0.35
        place(x, down, int(tt * SR))
        place(x, up, int((tt + d) * SR))
        tt += d + 0.07
    return fade_out(norm(reverb(lowpass(x, 4500), 0.3, 0.15), 0.5), 0.1)


def error():
    r = rng(35)
    return fade_out(norm(thud(r, 95, 0.3, 0.05), 0.4), 0.05)


def click():
    r = rng(36)
    m = int(0.05 * SR)
    x = bandpass(white(m, r), 1500, 5000) * np.exp(-np.arange(m) / (0.004 * SR))
    return fade_out(norm(x, 0.3), 0.01)


LOOPS = {"wind": wind, "mines": mines, "furnace": furnace, "mill": mill, "rail": rail, "drone": drone, "hum": hum, "creatures": creatures}
SHOTS = {"mg_burst": mg_burst, "battery": battery, "crash": crash, "screech": screech, "build": build, "demolish": demolish,
         "upgrade": upgrade, "coin": coin, "telegraph": telegraph, "error": error, "click": click}


def main():
    only = set(sys.argv[1:])
    print("Making sounds into", os.path.normpath(OUT))
    for name, fn in list(LOOPS.items()) + list(SHOTS.items()):
        if only and name not in only:
            continue
        save(name, fn())


if __name__ == "__main__":
    main()
