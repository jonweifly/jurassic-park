"""Build close predator cues using NumPy and the CC0 recordings listed in art/audio/CREDITS.md.

Play these mono one-shots through Godot's positional bus. The pursuit mix can keep
moving underneath the existing long encounter calls without restarting them.
"""
from pathlib import Path
import wave

import numpy as np


ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "art/audio/sources"
OUT = ROOT / "godot/assets/audio"
RATE = 44100


def recording(name):
    with wave.open(str(SOURCES / (name + ".wav")), "rb") as src:
        assert src.getframerate() == RATE and src.getsampwidth() == 2
        frames = np.frombuffer(src.readframes(src.getnframes()), dtype="<i2")
        return frames.reshape(-1, src.getnchannels()).mean(1) / 32768


def rms(x):
    return np.sqrt(np.mean(x * x))


def band(x, lo, hi):
    """Rounded passband, with an RMS reference for combining different layers."""
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    shape = (1 - np.exp(-(hz / lo) ** 4)) * np.exp(-(hz / hi) ** 4)
    out = np.fft.irfft(np.fft.rfft(x) * shape, n=len(x))
    return out / max(rms(out), 1e-8)


def burst(rng, mix, delay, attack, decay, lo, hi, gain):
    first = int(delay * RATE)
    count = min(len(mix) - first, int((attack + decay * 6) * RATE))
    t = np.arange(count) / RATE
    env = (1 - np.exp(-t / attack)) * np.exp(-t / decay)
    mix[first:first + count] += gain * band(rng.normal(size=count), lo, hi) * env


def footprint(rng, heavy):
    # Energy arrives in stages. Claws break the surface, pads load it, then
    # soil settles around the toes. Avoid sustained pitched resonances.
    mix = np.zeros(int(RATE * (.66 if heavy else .29)))
    if heavy:
        burst(rng, mix, .002, .002, .028, 320, 1850, .76)
        burst(rng, mix, .009, .004, .065, 116, 380, 1.1)
        burst(rng, mix, .019, .011, .125, 49, 114, 1.7)
        burst(rng, mix, .067, .030, .132, 75, 410, .38)
        burst(rng, mix, .036, .016, .062, 650, 5300, .20)
    else:
        burst(rng, mix, .001, .001, .021, 1000, 3200, .57)
        burst(rng, mix, .009, .003, .034, 265, 1100, .91)
        burst(rng, mix, .019, .005, .042, 125, 280, 1.24)
        burst(rng, mix, .035, .014, .038, 1450, 6800, .23)
    span = .33 if heavy else .18
    for _ in range(32 if heavy else 17):
        at = rng.uniform(.002, span)
        hz = rng.uniform(760, 3100)
        gain = rng.uniform(.17, .72) * np.exp(-at * 3 / span)
        burst(rng, mix, at, .0003, rng.uniform(.002, .009), hz, hz * 2.6, gain)
    return mix


def vocal(rng, body, breath, heavy, alternate):
    # Choose one throat gesture and one nasal exhalation. Let the recording's
    # own pressure changes drive the fine turbulent air noise at the muzzle.
    if heavy:
        start, end, speed = (15.68, 16.97, .88) if alternate else (2.29, 3.44, .81)
    else:
        start, end, speed = (19.52, 20.27, 1.23) if alternate else (23.03, 23.84, 1.19)
    t = np.arange(int(RATE * (end - start) / speed)) / RATE
    throat = np.interp((start + t * speed) * RATE, np.arange(len(body)), body)
    mix = band(throat, 85 if heavy else 265, 2400) * (1.0 if heavy else .51)
    offset = 1.06 if alternate else .03
    length = .64 if alternate else .59
    speed = (.49 if heavy else .96) * (1.05 if alternate else 1)
    snort = np.interp((offset + t * speed) * RATE, np.arange(len(breath)), breath)
    snort *= np.clip((length - t * speed) / .1, 0, 1)
    rasp = band(snort, 360 if heavy else 750, 5200 if heavy else 8200)
    mix += rasp * (.46 if heavy else .86)
    envelope = np.convolve(np.abs(mix), np.ones(480) / 480, "same")
    mix += .24 * envelope * band(rng.normal(size=len(t)), 1750, 7900)
    return mix


def write_cue(name, x, target, attack):
    # A few damped early reflections provide depth without a long reverb wash.
    mix = x.copy()
    for ms, gain in [(29, .105), (67, .076), (123, .039)]:
        samples = int(RATE * ms / 1000)
        mix[samples:] += x[:-samples] * gain
    t = np.arange(len(x)) / RATE
    mix *= np.clip(t / attack, 0, 1) * np.clip(t[::-1] / min(.11, t[-1] * .21), 0, 1)
    mix = np.tanh(mix / rms(mix) * target / .84) * .84
    assert np.isfinite(mix).all() and .06 < rms(mix) < .21
    with wave.open(str(OUT / (name + ".wav")), "wb") as dst:
        dst.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        dst.writeframes(np.rint(mix * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(mix)/RATE:.2f}s, RMS {20*np.log10(rms(mix)):.1f} dBFS")


def main():
    body = recording("t-rex_calls")
    breath = recording("small_dino_raspy_calls")
    rng = np.random.default_rng(20932)
    for suffix in ["", "_2"]:
        write_cue("rex_stomp" + suffix, footprint(rng, True), .152, .003)
        write_cue("raptor_step" + suffix, footprint(rng, False), .115, .002)
        write_cue("rex_breath" + suffix, vocal(rng, body, breath, True, bool(suffix)), .165, .024)
        write_cue("raptor_hiss" + suffix, vocal(rng, body, breath, False, bool(suffix)), .126, .012)


if __name__ == "__main__":
    main()
