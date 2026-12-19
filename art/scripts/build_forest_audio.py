"""Build the two island ambience loops from the CC0 field excerpts in art/audio/forest.

Run with Python, numpy and soundfile. The game loads the rendered PCM directly.
"""
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/audio/forest"
OUTPUT = ROOT / "godot/assets/audio"
RATE = 24000


def read(name):
    signal, rate = sf.read(SOURCE / f"{name}.flac", always_2d=True)
    assert rate == RATE
    return signal


def equalize(signal, curve):
    """Interpolate a gain curve in dB. Both channels retain their spatial phase."""
    freq = np.fft.rfftfreq(len(signal), 1 / RATE)
    db = np.interp(freq, *zip(*curve))
    spectrum = np.fft.rfft(signal, axis=0)
    return np.fft.irfft(spectrum * (10 ** (db / 20))[:, None], n=len(signal), axis=0)


def loop(signal, overlap):
    n = int(overlap * RATE)
    angle = np.arange(n)[:, None] * (np.pi / 2 / n)
    # The first output frame follows the last one in the same recording.
    join = signal[-n:] * np.cos(angle) + signal[:n] * np.sin(angle)
    return np.concatenate((join, signal[n:-n]))


def level(signal, rms):
    return signal * rms / np.sqrt(np.mean(signal ** 2, axis=0))


def accent(bed, clip, at, speed, pan, peak, fade):
    """Set a distant call slightly off axis, with soft edges and a bounded peak."""
    mono = clip.mean(axis=1)
    frames = np.arange(len(mono))
    call = np.interp(np.arange(0, len(mono) - 1, speed), frames, mono)
    n = int(fade * RATE)
    ramp = np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    call[:n] *= ramp
    call[-n:] *= ramp[::-1]
    call *= peak / np.max(np.abs(call))
    start = round(at * RATE)
    gains = np.sqrt([1 - pan, 1 + pan])
    bed[start:start + len(call)] += call[:, None] * gains


def day():
    # Reduce the sustained 6 kHz cicada band without losing the softer leaf
    # transients above it. Leave space at the bottom for footsteps and impacts.
    bed = equalize(loop(read("canopy"), 4), [
        (0, -80), (65, -40), (110, -10), (185, -3), (430, 0), (1020, 2),
        (1650, 1), (2400, -4), (3700, -5), (4850, -14), (5400, -13),
        (5800, -23), (6400, -25), (6920, -16), (7550, -4), (10500, -6), (12000, -55)
    ])
    bed = level(bed, 0.039)
    # These three different phrases are excerpted in order in birds.flac.
    birds = read("birds")
    for a, b, at, speed, pan, peak in [
        (0, 3, 1.8, 0.74, -0.52, 0.089),
        (3, 5, 10.2, 0.86, 0.41, 0.109),
        (5, 7, 23.6, 0.81, 0.29, 0.090),
    ]:
        call = equalize(birds[a*RATE:b*RATE], [
            (0, -90), (800, -70), (1600, -2), (3100, 0), (4550, -6), (6750, -55)
        ])
        accent(bed, call, at, speed, pan, peak, 0.29)
    return bed


def night():
    # Treat the valley recording as a central mic and a quieter lateral mic.
    # Bass rumble in the centre and the sustained insect bands need separate cuts.
    pair = loop(read("valley"), 3)
    mid, side = pair.T
    stereo = np.column_stack((mid + 0.8 * side, mid - 0.8 * side))
    bed = equalize(stereo, [
        (0, -90), (40, -45), (90, -10), (185, 0), (750, 1), (1510, -1),
        (2400, -6), (4200, -4), (5450, -11), (6350, -7), (7500, -13),
        (8150, -16), (9000, -6), (10700, -5), (12000, -55)
    ])
    bed = level(bed, 0.037)
    # Two patches of frogs emerge and recede with a quiet gap before the
    # valley's own bird calls. Keep this texture behind the nearby animals.
    frogs = equalize(read("frogs"), [
        (0, -75), (275, -7), (800, 1), (1800, 0), (2800, -5), (6200, -10), (10000, -45)
    ])
    accent(bed, frogs[:9*RATE], 3.1, 0.71, -0.28, 0.053, 2.6)
    accent(bed, frogs[9*RATE:], 29.1, 0.77, 0.35, 0.039, 1.8)
    return bed


def render(name, mix, rms):
    final = level(0.36 * np.tanh(mix / 0.36), rms)
    assert np.isfinite(final).all() and np.max(np.abs(final)) < 0.75
    path = OUTPUT / f"jungle_{name}.wav"
    sf.write(path, np.rint(final * 32767).astype("<i2"), RATE, subtype="PCM_16")
    print(f"{path.name} {len(final) / RATE:.1f} s, RMS {rms}, peak {abs(final).max():.3f}")


if __name__ == "__main__":
    render("day", day(), 0.040)
    render("night", night(), 0.037)
