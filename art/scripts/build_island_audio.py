"""Original island shoreline and camp foley. Run with NumPy, no runtime DSP."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "godot/assets/audio"
RATE = 32000


def rms(x):
    return np.sqrt(np.mean(x*x))


def write(name, x, level):
    x = x - np.mean(x, axis=0)
    x = .87 * np.tanh(x * level / (.87 * rms(x)))
    if x.ndim == 1:
        x *= np.minimum(1, np.arange(len(x)) / 48) * np.minimum(1, np.arange(len(x))[::-1] / 520)
    with wave.open(str(OUT / (name + ".wav")), "wb") as dst:
        dst.setparams((x.ndim, 2, RATE, 0, "NONE", "not compressed"))
        dst.writeframes(np.rint(x * 32767).astype("<i2").tobytes())


def grain(rng, count, lo, hi):
    freq = np.fft.rfftfreq(count, 1/RATE)
    spectrum = np.fft.rfft(rng.normal(size=count))
    spectrum *= (1 - np.exp(-(freq/lo)**4)) * np.exp(-(freq/hi)**4)
    x = np.fft.irfft(spectrum, n=count)
    return x / rms(x)


def shoreline(stream):
    """Wide rolling breakers at sea, a much smaller rippling current inland."""
    rng = np.random.default_rng(571 if stream else 706)
    count = (15 if stream else 21) * RATE
    t = np.arange(count) / RATE
    body = grain(rng, count, 185 if stream else 84, 820 if stream else 480)
    channels = []
    for side in (-1, 1):
        if stream:
            x = .33 * body + .60 * grain(rng, count, 470, 3450)
            x += .28 * grain(rng, count, 1670, 8950)
            x *= .71 + .16 * np.sin(t * 3.5 + side) + .08 * np.cos(t * .9)
            # Small overlapping bubbles, varied resonances and durations.
            u = np.arange(int(.062*RATE)) / RATE
            for start in rng.integers(0, count - len(u), size=1800):
                f = rng.uniform(380, 2750)
                wavelet = np.sin(2*np.pi*f*u*(1 + rng.uniform(.3, 4)*u))
                x[start:start+len(u)] += wavelet * rng.uniform(.25, 1.1) * np.exp(-u*rng.uniform(70, 230))
        else:
            surf = .61 * body + .74 * grain(rng, count, 135, 1200)
            edge = grain(rng, count, 640, 6600)
            x = surf * .13 + edge * .05
            for offset, strength, span in [(.35,.94,1.45), (5,.74,1.23), (8.6,1.15,1.65),
                                            (13.65,.72,1.4), (17.2,.97,1.54)]:
                arrival = (t - offset - side*.28) / span
                x += strength * (surf*np.exp(-.69*arrival**2) + .46*edge*np.exp(-1.48*(arrival-.48)**2))
        # Preserve the original tail-to-start sample spacing at the loop seam.
        fade = np.linspace(0, np.pi/2, RATE*2)
        x[:len(fade)] = x[-len(fade):]*np.cos(fade) + x[:len(fade)]*np.sin(fade)
        channels.append(x[:-len(fade)])
    write("brook" if stream else "surf", np.column_stack(channels), .046)


def transient(name, take, length, level):
    rng = np.random.default_rng(931 * sum(map(ord, name)) + take)
    x = np.zeros(int(RATE*length))

    def noise(delay, lo, hi, gain, decay, attack=.001):
        i = int(delay*RATE)
        n = min(len(x)-i, int(7*decay*RATE))
        t = np.arange(n)/RATE
        x[i:i+n] += gain * grain(rng, n, lo, hi) * (1 - np.exp(-t/attack)) * np.exp(-t/decay)

    def knock(delay, freq, amp, decay):
        # A short strike excites several inharmonic modes, with a much shorter top.
        t = np.arange(len(x))/RATE - delay
        t = t[t >= 0]
        hz = freq * rng.uniform(.93, 1.08)
        for ratio, weight in [(1,1), (1.61,.58), (2.71,.41), (4.23,.22)]:
            x[-len(t):] += amp*weight*np.sin(2*np.pi*hz*ratio*t)*np.exp(-t*np.sqrt(ratio)/decay)

    def scatter(delay, count, span, gain):
        for at in rng.uniform(delay, delay+span, count):
            noise(at, rng.uniform(500, 1800), rng.uniform(2900, 7900),
                  rng.uniform(.23, 1)*gain, rng.uniform(.002,.012), .0003)

    if name == "deposit":
        # Bundle lands, rolls and comes to rest.
        for i, at in enumerate([.001, .049, .111, .18]):
            a = 1 / (1 + i*.55)
            noise(at, 120, 1320, .90*a, .029)
            knock(at, 182+i*33, .87*a, .033)
        scatter(.013, 26, .20, .28)
        noise(.025, 600, 5400, .28, .097, .009)
    elif name in ("chop", "hammer", "mine"):
        wood = name == "chop"
        metal = name == "mine"
        noise(.001, 680, 7200, .93, .011)
        noise(.005, 110, 1120, 1.3, .043)
        knock(.004, 182 if wood else (410 if metal else 298), .89, .036)
        knock(.007, 545 if wood else (1740 if metal else 825), .43, .058 if metal else .023)
        scatter(.012, 12 if wood else 6, .115, .54)
        noise(.04, 920, 5600, .19 if wood else .1, .07, .012)
    elif name in ("hit", "shot"):
        shot = name == "shot"
        noise(.001, 370, 8800 if shot else 3900, 1.0, .016)
        noise(.003, 115, 1570 if shot else 850, 1.3, .036)
        noise(.008, 67, 245, 1.07, .062)
        noise(.025, 400, 5400, .41, .064)
        if shot:
            for at, gain in [(.062,.32), (.106,.19), (.164,.12)]:
                noise(at, 240, 2560, gain, .072)
            scatter(.145, 5, .06, .21)
    elif name in ("click", "click_soft", "click_confirm", "complete"):
        confirm = name in ("complete", "click_confirm")
        noise(.001, 310, 3200, 1, .011)
        knock(.001, 560 if confirm else 399, .78, .016)
        noise(.013, 1140, 5900, .35, .021)
        if confirm:
            delay = .094 if name == "complete" else .038
            noise(delay, 470, 2650, .61, .019)
            knock(delay, 790, .52, .029)
    else:
        # Handheld radio squelch and a brief filtered signal for alerts.
        noise(.002, 760, 3600, .51, .021)
        noise(.017, 510, 2850, .16, .134, .008)
        warning = name == "warning"
        for at in ([.028,.181] if warning else [.023]):
            t = np.arange(len(x))/RATE - at
            t = t[t >= 0]
            env = np.minimum(1, t/.01)*np.exp(-(t/.056)**2)
            hz = 654 if warning else 825
            x[-len(t):] += .62 * env * np.sin(2*np.pi*hz*t*(1 - .84*t))
        noise(.293 if warning else .136, 430, 3560, .4, .014)

    write(name + ("_2" if take else ""), x, level)


if __name__ == "__main__":
    for kind in (True, False):
        shoreline(kind)
    for name, length, level in [("chop",.33,.12), ("hammer",.29,.12), ("mine",.36,.116),
                                ("deposit",.36,.112), ("hit",.36,.125), ("shot",.52,.142),
                                ("warning",.42,.106), ("ready",.25,.092), ("complete",.24,.086)]:
        for take in range(2):
            transient(name, take, length, level)
    for key in ("click", "click_soft", "click_confirm"):
        transient(key, 0, .133, .073 if key == "click_soft" else .092)
