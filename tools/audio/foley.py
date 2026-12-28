"""Short original interface and field cues, rendered as mono 16-bit PCM."""
import numpy as np

import synthesis as s

TAU = s.TAU


def track(length):
    return np.zeros(round(length * s.RATE), dtype="f")


def resonator(buf, at, f, level, decay, modes, attack=0.001):
    t = s.time_axis(min(len(buf) / s.RATE - at, 6 * decay))
    out = np.zeros_like(t)
    for number, (ratio, gain) in enumerate(modes):
        if f * ratio > 11000:
            continue
        partial = np.sin(TAU * f * ratio * t + s.uniform(-0.4, 0.4))
        out += gain * partial * s.tail(t, decay / (1 + 0.24 * number), attack)
    s.add(buf, out, at, level)


def tap(buf, at, f, gain=1, decay=0.019):
    resonator(buf, at, f, gain, decay, [(1, 1), (1.56, 0.55), (2.8, 0.36), (4.5, 0.17)])
    rough(buf, at, gain * 0.67, 0.005, 490, 6300)


def ring(buf, at, f, gain=1, decay=0.18, attack=0.0015):
    modes = [(1, 1), (1.004, 0.39), (1.58, 0.53), (2.37, 0.33), (3.74, 0.23), (5.1, 0.14)]
    resonator(buf, at, f, gain, decay, modes, attack)


def rough(buf, at, gain, decay, bass, treble, attack=0.001):
    t = s.time_axis(min(len(buf) / s.RATE - at, 6 * decay))
    s.add(buf, s.noise(t, bass, treble) * s.tail(t, decay, attack), at, gain)


def swish(buf, at, length, gain, low, high, curve=0.65):
    t = s.time_axis(length)
    fraction = t / length
    body = np.exp(-((fraction - curve) / 0.28)**2)
    shade = s.noise(t, low, high) * body * (0.82 + 0.09 * s.flutter(t, 32))
    light = np.exp(-((fraction - curve + 0.07) / 0.15)**2)
    shade += 0.41 * s.noise(t, low * 2.3, high * 1.95) * light
    s.add(buf, shade * s.edges(t, 0.012, 0.026), at, gain)


def save(name, y, level):
    y -= np.mean(y)
    dry = y.copy()
    for delay, gain in [(0.0064, 0.09), (0.0167, -0.063), (0.028, 0.052), (0.044, 0.033)]:
        s.add(y, dry, delay, gain)
    y *= s.edges(s.time_axis(len(y) / s.RATE), 0.0014, 0.024)
    y = np.tanh(1.15 * y / np.max(np.abs(y))) * (level / np.tanh(1.15))
    s.write_wav(name, y)


def equipment():
    y = track(0.32)
    swish(y, 0, 0.144, 0.15, 230, 1190)
    tap(y, 0.036, 244, 0.57)
    ring(y, 0.06, 1427, 0.22, 0.06)
    tap(y, 0.101, 403, 0.85)
    ring(y, 0.102, 1064, 0.25, 0.069)
    save("equip", y, 0.43)

    y = track(0.27)
    tap(y, 0.001, 550, 0.74, 0.013)
    ring(y, 0.008, 1192, 0.18, 0.044)
    swish(y, 0.023, 0.195, 0.28, 230, 1710, 0.4)
    tap(y, 0.128, 277, 0.61)
    save("unequip", y, 0.37)


def interface():
    y = track(0.069)
    tap(y, 0.002, 823, 0.64, 0.008)
    rough(y, 0.001, 0.26, 0.012, 450, 1550)
    save("hover", y, 0.11)

    y = track(0.127)
    tap(y, 0.002, 445, 0.62, 0.009)
    tap(y, 0.024, 272, 1, 0.021)
    ring(y, 0.025, 1270, 0.08, 0.025)
    save("click", y, 0.34)

    y = track(0.19)
    swish(y, 0.0, 0.146, 0.24, 220, 980, 0.42)
    tap(y, 0.071, 237, 0.89, 0.023)
    save("close", y, 0.29)

    y = track(0.138)
    swish(y, 0.0, 0.099, 0.47, 460, 2600, 0.36)
    for _ in range(6):
        tap(y, s.uniform(0.005, 0.051), s.uniform(330, 790), 0.14, 0.008)
    save("paint", y, 0.17)

    y = track(0.425)
    swish(y, 0, 0.116, 0.16, 320, 2250, 0.4)
    tap(y, 0.072, 209, 1.12, 0.028)
    rough(y, 0.071, 0.56, 0.037, 110, 1010)
    ring(y, 0.091, 881, 0.17, 0.097)
    ring(y, 0.126, 1320, 0.085, 0.075)
    save("save", y, 0.39)

    y = track(0.28)
    swish(y, 0, 0.13, 0.18, 260, 1850)
    tap(y, 0.027, 367, 0.72, 0.028)
    ring(y, 0.041, 553, 0.23, 0.069)
    save("turn", y, 0.20)
    equipment()


def foot(name, pitch):
    y = track(0.252)
    swish(y, 0, 0.179, 0.17, 580, 2700, 0.52)
    rough(y, 0.013, 1.0, 0.049, 78, 320, 0.0035)
    rough(y, 0.014, 0.36, 0.040, 270, 1870)
    rough(y, 0.089, 0.48, 0.035, 95, 560, 0.005)
    tap(y, 0.018, pitch, 0.40, 0.041)
    for _ in range(14):
        tap(y, s.uniform(0.018, 0.156), s.uniform(350, 950), s.uniform(0.04, 0.13), 0.009)
    save(name, y, 0.285)


def blade(name, pitch, duration):
    y = track(0.52)
    swish(y, 0, duration, 0.72, 135, 810, 0.52)
    swish(y, 0.022, duration * 0.8, 0.33, 760, 3600, 0.48)
    at = duration * 0.54
    ring(y, at, pitch, 0.28, 0.13, 0.003)
    ring(y, at + 0.01, pitch * 1.414, 0.10, 0.073)
    tap(y, at, 253, 0.46, 0.036)
    rough(y, at, 0.55, 0.046, 180, 900)
    save(name, y, 0.56)


def impact(name, key):
    y = track(0.304)
    tap(y, 0.002, 240, 0.69, 0.019)
    rough(y, 0.002, 0.98, 0.046, 130, 980)
    rough(y, 0.003, 0.43, 0.016, 1260, 4600)
    s.add(y, s.drum(key, 0.295, 0.76), 0.002, 0.92)
    save(name, y, 0.55)


def combat():
    foot("step", 131)
    foot("step_alt", 161)
    blade("sword", 950, 0.24)
    blade("sword_alt", 1105, 0.202)
    impact("hit", 39)
    impact("hit_alt", 43)

    y = track(0.42)
    tap(y, 0.005, 390, 0.61, 0.015)
    t = s.time_axis(0.27)
    bend = t + 0.005 * (1 - np.exp(-54 * t))
    for i, amp in enumerate((0.52, 0.38, 0.34, 0.1), 1):
        y[:len(t)] += np.sin(TAU * 196 * i * bend) * s.tail(t, 0.061 / i**0.35) * amp
    swish(y, 0.022, 0.24, 0.24, 640, 4900, 0.46)
    swish(y, 0.052, 0.29, 0.28, 190, 1650, 0.41)
    save("arrow", y, 0.47)

    y = track(0.61)
    s.add(y, s.drum(40, 0.5), 0.001, 0.84)
    ring(y, 0.006, 417, 0.70, 0.15)
    ring(y, 0.008, 657, 0.41, 0.12)
    rough(y, 0.003, 0.72, 0.056, 240, 2690)
    ring(y, 0.082, 1284, 0.16, 0.084)
    save("shield", y, 0.535)

    y = track(0.85)
    swish(y, 0, 0.45, 0.22, 95, 890)
    s.add(y, s.drum(32, 0.62), 0.159, 0.92)
    rough(y, 0.17, 0.72, 0.102, 80, 570)
    for at, f, gain in [(0.08, 428, 0.2), (0.19, 571, 0.32), (0.28, 326, 0.24), (0.32, 861, 0.1)]:
        ring(y, at, f, gain, 0.097)
    save("death", y, 0.49)


def spell(name, tones, soft):
    y = track(1.07 if soft else 0.91)
    swish(y, 0, 0.62, 0.14 if soft else 0.33, 130, 1140, 0.5)
    swish(y, 0.05, 0.60, 0.067 if soft else 0.15, 860, 4100, 0.52)
    for j, key in enumerate(tones):
        at = 0.025 + j * (0.094 if soft else 0.058)
        f = s.hz(key)
        resonator(y, at, f, 0.4, 0.225, [(1, 1), (2.003, 0.32), (3.01, 0.09)], 0.021)
        ring(y, at + 0.02, f * 2, 0.07, 0.135, 0.012)
    if not soft:
        s.add(y, s.drum(35, 0.55, 0.12), 0.246, 0.42)
    save(name, y, 0.35 if soft else 0.47)


def flourishes():
    spell("magic", [57, 64, 69], False)
    spell("heal", [62, 69, 76], True)
    y = track(0.68)
    swish(y, 0, 0.30, 0.47, 250, 2200, 0.36)
    ring(y, 0.014, 552, 0.64, 0.091)
    ring(y, 0.089, 824, 0.78, 0.131)
    s.add(y, s.drum(38, 0.54), 0.083, 0.81)
    save("combo", y, 0.54)
    for name, low, keys in [("win", 38, [50, 57, 64, 69, 66]), ("lose", 33, [57, 53, 50, 45])]:
        y = track(2.24)
        s.add(y, s.bow(low, 2.16), 0, 0.47)
        s.add(y, s.drum(low - 2, 1.05, 0.4), 0, 0.58)
        for j, key in enumerate(keys):
            at = [0.02, 0.13, 0.28, 0.46, 0.56][j] if name == "win" else 0.22 * j
            s.add(y, s.pluck(key, 2.23 - at, 0.64), at, 0.64)
        save(name, y, 0.45)


if __name__ == "__main__":
    s.seed(7321)
    s.ROOT.mkdir(parents=True, exist_ok=True)
    interface()
    combat()
    flourishes()
    print("Generated", len(list(s.ROOT.glob('*.wav'))), "short cues")
