"""Rebuild Lost Isle foot contacts from the documented HaelDB CC0 recordings.

Run with Python 3, numpy and soundfile. All processing is offline.
"""
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/audio/sources/footsteps"
OUT = ROOT / "godot/assets/audio"
RATE = 44100


def unit(samples):
    return samples / np.sqrt(np.mean(samples**2))


def filter_band(samples, low, high):
    # Pad the signal to keep the heel impact from wrapping onto the tail.
    spectrum = np.fft.rfft(np.pad(samples, RATE // 20))
    f = np.fft.rfftfreq(len(samples) + RATE // 10, 1 / RATE)
    response = (1 - np.exp(-(f / low)**4)) * np.exp(-(f / high)**4)
    return np.fft.irfft(spectrum * response, n=len(samples) + RATE // 10)[RATE // 20:][:len(samples)]


def shoe(name, t, speed):
    samples, rate = sf.read(SOURCE / f"step_{name}.ogg", always_2d=True)
    x = np.interp(t * rate * speed, np.arange(len(samples)), samples.mean(axis=1),
                  left=0, right=0)
    return unit(filter_band(x, 84, 10500) + 0.48 * filter_band(x, 950, 9000))


def grain_layer(rng, t, low, high, count, decay, spread):
    # Each impulse opens a tiny window of noise underfoot. Sparse and short
    # for shifting grit, longer and overlapping for brushing foliage.
    grains = np.zeros_like(t)
    starts = rng.exponential(spread, count) + 0.009
    for onset in starts:
        age = np.maximum(0, t - onset)
        attack = 1 - np.exp(-age / 0.0005)
        grains += rng.uniform(0.35, 1) * attack * np.exp(-age / rng.uniform(decay / 3, decay))
    x = filter_band(rng.normal(size=len(t)), low, high)
    return unit(x * grains * np.exp(-t / (2 * spread)))


def splash(rng, t):
    # Several short, rising air pockets close around the foot in shallow water.
    droplets = np.zeros_like(t)
    for start in rng.uniform(0.01, 0.18, 33):
        age = np.maximum(0, t - start)
        hz = rng.uniform(310, 2550)
        phase = 2 * np.pi * hz * age * (1 + age * rng.uniform(1, 9))
        droplets += np.sin(phase) * np.exp(-age * rng.uniform(100, 285))
    return (grain_layer(rng, t, 350, 9600, 42, 0.044, 0.072)
            + 0.55 * unit(droplets) + 0.62 * grain_layer(rng, t, 230, 1000, 24, 0.02, 0.04))


def contact(surface, take):
    t = np.arange(int(RATE * (0.27 if surface == "water" else 0.205))) / RATE
    rng = np.random.default_rng(193 + take)
    boot = shoe(("lth1", "lth2", "lth33")[take], t, (0.93, 1, 0.97)[take])
    toe = shoe(f"cloth{take+1}", t - (0.053, 0.066, 0.04)[take], 1.04)
    x = boot + 0.31 * toe
    if surface == "grass":
        x += 0.48 * grain_layer(rng, t, 950, 8100, 25, 0.022, 0.057)
        x += 0.25 * grain_layer(rng, t, 400, 2800, 12, 0.012, 0.049)
    elif surface == "water":
        x += 1.04 * splash(rng, t)
    else:
        x += 0.24 * grain_layer(rng, t, 820, 6700, 13, 0.008, 0.043)
    x *= np.minimum(1, t / 0.0015) * np.minimum(1, (t[-1] - t) / 0.039)
    x = np.tanh(unit(x) * 0.17)
    # Match energy per contact including the slightly longer water tail.
    gain = (0.086, 0.079, 0.083)[take] * np.sqrt(0.205 * RATE / len(x))
    return unit(x) * gain


if __name__ == "__main__":
    for surface in ["", "grass", "water"]:
        for take in range(3):
            name = "step" + ("_" + surface if surface else "") + (f"_{take+1}" if take else "")
            x = contact(surface, take)
            assert x[0] == x[-1] == 0 and np.max(abs(x)) < 0.8
            sf.write(OUT / (name + ".wav"), x, RATE, subtype="PCM_16")
            print(f"{name:16s} peak {np.max(abs(x)):.3f} RMS {np.sqrt(np.mean(x**2)):.3f}")
