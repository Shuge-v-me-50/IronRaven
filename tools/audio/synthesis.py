"""Original acoustic models for Iron Raven. All waveforms are generated in memory."""
from __future__ import annotations

import ctypes as c
from ctypes.util import find_library
from math import pi
import os
from pathlib import Path
import wave

import numpy as np

RATE = 32000
TAU = 2.0 * pi
ROOT = Path(__file__).resolve().parents[2] / "asset" / "iron" / "audio"
rng = np.random.default_rng(1702)


def seed(value):
    global rng
    rng = np.random.default_rng(value)


def uniform(a, b):
    return rng.uniform(a, b)


def time_axis(length):
    return np.arange(round(length * RATE), dtype="f") / RATE


def hz(key):
    return 440.0 * 2 ** ((key - 69) / 12)


def rms(values):
    return float(np.sqrt(np.mean(values**2, dtype="d")))


def normalize(values, amplitude=1):
    return values * (amplitude / max(1e-9, rms(values)))


def noise(t, lo, hi):
    """Band-limited noise. DFT filtering means a wind bed wraps exactly at the edges."""
    n = len(t)
    f = np.fft.rfftfreq(n, 1 / RATE).astype("f")
    spectrum = np.fft.rfft(rng.standard_normal(n, dtype="f"))
    spectrum /= np.sqrt(1 + (f / hi) ** 6)
    spectrum *= f**2 / (f**2 + lo**2)
    return normalize(np.fft.irfft(spectrum, n=n).astype("f"))


def flutter(t, speed):
    marks = np.arange(int(t[-1] * speed) + 2)
    return np.interp(t * speed, marks, rng.normal(size=len(marks))).astype("f")


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def edges(t, attack, release):
    return smooth(t / attack) * smooth((t[-1] - t) / release)


def tail(t, decay, attack=0.001):
    return (1 - np.exp(-t / attack)) * np.exp(-t / decay) * smooth((t[-1] - t) / 0.018)


def add(buf, clip, start=0, gain=1, pan=0, loop=False):
    """Place mono clips on a mono/stereo timeline, optionally wrapping release tails."""
    i = round(start * RATE)
    if loop:
        i %= len(buf)
    if buf.ndim == 2:
        clip = clip[:, None] * np.sqrt(np.array([(1 - pan) / 2, (1 + pan) / 2], dtype="f"))
    end = min(i + len(clip), len(buf))
    if end > i:
        buf[i:end] += clip[:end - i] * gain
    if loop and end < i + len(clip):
        buf[:i + len(clip) - end] += clip[end - i:] * gain


def pluck(key, length=3.5, touch=0.7):
    """Gut course with two slightly detuned strings, pluck position and body modes."""
    t = time_axis(length)
    base = hz(key) * uniform(0.9994, 1.0006)
    point = uniform(0.17, 0.28)
    loss = min(1.30, 0.94 * (175 / base) ** 0.34)
    phase = (TAU * base) * (t + 0.000089 * (1 - np.exp(-42 * t)))
    y = np.zeros_like(t)
    for i in range(1, min(18, int(9300 / base))):
        partial = i * (1 + 0.000025 * i * i)
        x = phase * partial
        body = 1 + 0.21 * np.exp(-((base * i - 300) / 160) ** 2)
        tone = np.sin(x)
        if i <= 6:
            tone += 0.47 * np.sin(x * 1.0018 + 0.45)
        amp = body * np.sin(i * pi * point) / (i ** (1.78 - 0.58 * touch))
        y += tone * amp * np.exp(-t * (1 + 0.24 * (i - 1) + 0.018 * i * i) / loss)
    burst = t[:round(0.085 * RATE)]
    y[:len(burst)] += noise(burst, 520, 3400) * tail(burst, 0.011) * 0.095 * touch
    y[:len(burst)] += 0.10 * np.sin(TAU * 216 * burst) * tail(burst, 0.026)
    return y * edges(t, 0.0028, min(length * 0.35, 0.36))


def bow(key, length, softness=0.6):
    """Single bowed note with a moving bow, unequal partials and delayed fingertip vibrato."""
    t = time_axis(length)
    base = hz(key) * uniform(0.998, 1.002)
    settle = min(0.49, 0.18 * length)
    envelope = edges(t, settle, min(0.87, length * 0.36))
    pressure = (0.93 + 0.085 * flutter(t, 2.3) + 0.018 * flutter(t, 24))
    vib = np.sin(TAU * uniform(4.3, 5.2) * t + uniform(0, TAU))
    cents = 1.9 * flutter(t, 3.8) + vib * uniform(3.1, 8.1) * smooth((t - 0.28) / 0.44)
    pitch = base * (1 + 0.000578 * cents - 0.004 * np.exp(-15 * t))
    phase = np.cumsum(pitch * (TAU / RATE), dtype="d").astype("f")
    y = np.zeros_like(t)
    for i in range(1, 13):
        f = base * i
        body = 0.68 + 0.58 * np.exp(-((f - 290) / 190) ** 2)
        body += 0.16 * np.exp(-((f - 890) / 270) ** 2)
        gain = body * uniform(0.80, 1.18) * i ** (-0.91 - 0.44 * softness)
        y += np.sin(i * phase + uniform(0, TAU)) * gain * pressure ** min(i, 3)
    hair = 0.036 * noise(t, 580, 3800) + 0.025 * noise(t, 100, 420)
    return (y + hair * pressure) * envelope


def drum(key, length=1.1, hard=0.65):
    """Damped, inharmonic frame-drum modes plus skin and beater noise."""
    t = time_axis(length)
    base = hz(key) * uniform(0.975, 1.025)
    phase = (TAU * base) * (t + 0.012 * (1 - np.exp(-51 * t)))
    y = np.zeros_like(t)
    for ratio, level, ring in [(1, 1, 0.185), (1.57, 0.53, 0.14), (2.14, 0.30, 0.103),
                                (2.71, 0.19, 0.077), (3.86, 0.16, 0.079), (4.9, 0.07, 0.047)]:
        y += level * np.sin(phase * ratio) * tail(t, ring * uniform(0.91, 1.13), 0.003)
    y += noise(t, 95, 520) * tail(t, 0.10, 0.002) * 0.29
    y += noise(t, 620, 3900) * tail(t, 0.020) * (hard * 0.26)
    return y


def ambience(buf, amount, hearth):
    """Two wind layers, ground rustle and small transient details, without recorded samples."""
    duration = len(buf) / RATE
    t = time_axis(duration)
    for channel in range(2):
        gust = np.ones_like(t)
        for cycles, strength in [(3, 0.26), (9, 0.14), (18, 0.085), (37, 0.052), (53, 0.038)]:
            gust += strength * np.sin(TAU * cycles / duration * t + uniform(0, TAU))
        wind = 0.72 * noise(t, 70, 220) + 0.41 * noise(t, 220, 650)
        wind += 0.105 * gust * noise(t, 960, 4500)
        buf[:, channel] += wind * gust * amount
    for _ in range(int(duration * (2.15 if hearth else 0.35))):
        pulse = time_axis(uniform(0.04, 0.15))
        grain = noise(pulse, 330, uniform(850, 4400)) * tail(pulse, uniform(0.002, 0.023))
        add(buf, grain, uniform(0, duration), uniform(0.4, 2.7) * amount, uniform(-0.7, 0.7), True)


def space(buf, spread, wet):
    """Short early reflections plus decorrelated, dark stereo tails. Convolution is cyclic."""
    t = time_axis(spread)
    source = np.fft.rfft(np.mean(buf, axis=1))
    for channel in range(2):
        kernel = (noise(t, 150, 2750) * np.exp(-6.6 * t / spread) * smooth((t - 0.025) / 0.06))
        kernel /= np.sqrt(np.sum(kernel**2))
        for offset, gain in [(0.032, 0.45), (0.058, -0.34), (0.083, 0.27), (0.116, 0.20), (0.157, -0.12)]:
            kernel[round(RATE * (offset + uniform(-0.005, 0.005)))] += gain
        reverb = np.fft.irfft(source * np.fft.rfft(kernel, n=len(buf)), n=len(buf))
        buf[:, channel] += reverb * wet


def master_music(buf):
    f = np.fft.rfftfreq(len(buf), 1 / RATE)
    eq = f**2 / (f**2 + 46**2) / np.sqrt(1 + (f / 8500)**4)
    for channel in range(2):
        buf[:, channel] = np.fft.irfft(np.fft.rfft(buf[:, channel]) * eq, n=len(buf))
    # A slow, linked level rider leaves individual attacks intact.
    windows = np.mean(buf.reshape(-1, RATE // 10, 2) ** 2, axis=(1, 2))
    windows = sum(np.roll(windows, d) for d in range(-15, 16)) / 31
    gain = np.clip((np.mean(windows) / np.maximum(windows, 1e-7)) ** 0.21, 0.72, 1.4)
    interp = np.interp(np.arange(len(buf)) / (RATE // 10), np.arange(len(gain)) + 0.5,
                       gain, period=len(gain)).astype("f")
    buf *= interp[:, None]
    return 0.68 * np.tanh(normalize(buf, 0.071) / 0.68)


def write_wav(name, y):
    path = ROOT / (name + ".wav")
    with wave.open(str(path), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", "uncompressed"))
        f.writeframes(np.rint(np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())


class Info(c.Structure):
    _fields_ = [("frames", c.c_int64), ("rate", c.c_int), ("channels", c.c_int),
                ("format", c.c_int), ("sections", c.c_int), ("seekable", c.c_int)]


def sndfile():
    """Optional libsndfile encoder. SNDFILE_LIB can point to a local build."""
    path = os.getenv("SNDFILE_LIB") or find_library("sndfile")
    if not path and os.name == "nt":
        path = r"D:\steam\steamapps\common\Blender\blender.shared\sndfile.dll"
    if not path:
        raise RuntimeError("Music rendering needs a local libsndfile with Vorbis support.")
    lib = c.CDLL(path)
    lib.sf_open.argtypes = [c.c_char_p, c.c_int, c.POINTER(Info)]
    lib.sf_open.restype = c.c_void_p
    for fn in (lib.sf_writef_float, lib.sf_readf_float):
        fn.argtypes = [c.c_void_p, c.c_void_p, c.c_int64]
        fn.restype = c.c_int64
    lib.sf_command.argtypes = [c.c_void_p, c.c_int, c.c_void_p, c.c_int]
    lib.sf_close.argtypes = [c.c_void_p]
    return lib


def write_ogg(name, buf):
    lib = sndfile()
    path = ROOT / (name + ".ogg")
    info = Info(0, RATE, 2, 0x200060, 0, 0)
    stream = lib.sf_open(os.fsencode(path), 0x20, c.byref(info))
    if not stream:
        raise OSError(path)
    try:
        quality = c.c_double(0.55)
        lib.sf_command(stream, 0x1300, c.byref(quality), c.sizeof(quality))
        data = np.ascontiguousarray(buf, dtype="f")
        for first in range(0, len(data), 4096):
            chunk = data[first:first + 4096]
            if lib.sf_writef_float(stream, chunk.ctypes.data, len(chunk)) != len(chunk):
                raise OSError("Incomplete Vorbis stream")
    finally:
        lib.sf_close(stream)
    print(f"{name} {len(buf) / RATE:.2f}s, {path.stat().st_size // 1024} KiB", flush=True)
