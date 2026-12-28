"""Offline integrity checks against decoded files, independent of the Godot mixer."""
import ctypes as c
import os
from pathlib import Path
import sys
import wave

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools" / "audio"))
import synthesis as synth


def decode(path):
    lib = synth.sndfile()
    info = synth.Info()
    stream = lib.sf_open(os.fsencode(path), 0x10, c.byref(info))
    assert stream, path
    try:
        assert info.channels == 2 and info.rate == synth.RATE
        samples = np.empty((info.frames, info.channels), dtype="f")
        for first in range(0, info.frames, 4096):
            chunk = samples[first:first + 4096]
            count = lib.sf_readf_float(stream, chunk.ctypes.data, len(chunk))
            assert count == len(chunk), f"{path} truncated at {first}"
    finally:
        lib.sf_close(stream)
    return samples


def check_music(name, length):
    clip = decode(synth.ROOT / (name + ".ogg"))
    assert len(clip) == round(length * synth.RATE)
    assert np.isfinite(clip).all()
    average = 20 * np.log10(synth.rms(clip))
    peak = 20 * np.log10(np.max(np.abs(clip)))
    assert -26 < average < -20 and peak < -3, name
    # The edge step must fit within ordinary inter-sample variation on both channels.
    n = synth.RATE // 10
    steps = np.vstack((np.diff(clip[:n], axis=0), np.diff(clip[-n:], axis=0)))
    typical_max = np.percentile(np.abs(steps), 99.9, axis=0)
    seam = np.abs(clip[0] - clip[-1])
    assert np.all(seam <= typical_max), f"{name} loop discontinuity"
    print(f"{name} {length:.1f}s, RMS {average:.2f} dBFS, peak {peak:.2f} dBFS, seam {seam}")
    return average


def check_foley():
    files = sorted(synth.ROOT.glob("*.wav"))
    assert len(files) == 22
    for path in files:
        with wave.open(str(path), "rb") as stream:
            assert stream.getsampwidth() == 2 and stream.getnchannels() == 1
            assert stream.getframerate() == synth.RATE
            y = np.frombuffer(stream.readframes(stream.getnframes()), dtype="<i2").astype("f") / 32768
            assert len(y) == stream.getnframes()
        assert y[0] == 0 and y[-1] == 0, f"{path} abrupt edge"
        assert 0.07 < np.max(np.abs(y)) < 0.70, f"{path} unexpected peak"
        assert abs(np.mean(y)) < 0.005, f"{path} DC offset"
    print(f"PCM mono files={len(files)}")


if __name__ == "__main__":
    camp = check_music("camp", 86.4)
    battle = check_music("battle", 100.8)
    assert abs(camp - battle) < 1
    check_foley()
