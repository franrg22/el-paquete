"""Genera los efectos de sonido placeholder de la v1 (pasos, salto, aterrizaje).

Uso:  python3 tools/generate_audio.py
Todo es síntesis procedural (ruido filtrado + osciladores), sin samples externos.
"""
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
rng = np.random.default_rng(1993)


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    a = np.exp(-2.0 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    return x - lowpass(x, cutoff)


def env(n: int, attack: float, decay: float) -> np.ndarray:
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay)


def save(name: str, x: np.ndarray, peak: float = 0.85) -> None:
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    # fundido final de 5 ms para que no haga clic
    fade = min(len(x), int(0.005 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (x * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("ok", name)


def footstep(i: int) -> np.ndarray:
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    # crujido de suela: ruido filtrado en banda
    crunch = highpass(lowpass(rng.uniform(-1, 1, n), 2600 + 500 * i), 300)
    crunch *= env(n, 0.002, 0.035 + 0.006 * i)
    # golpe sordo del talón
    f0 = 85 + 12 * i
    thump = np.sin(2 * np.pi * f0 * t * (1 - 0.4 * t / t[-1])) * env(n, 0.001, 0.03)
    return 0.7 * crunch + 0.9 * thump


def jump() -> np.ndarray:
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    # "¡hup!" cartoon: barrido ascendente + soplido
    freq = 180 + 520 * (t / t[-1]) ** 0.7
    phase = 2 * np.pi * np.cumsum(freq) / SR
    tone = (np.sin(phase) + 0.3 * np.sin(2 * phase)) * env(n, 0.004, 0.07)
    whoosh = highpass(lowpass(rng.uniform(-1, 1, n), 4000), 800) * env(n, 0.02, 0.06)
    return 0.6 * tone + 0.35 * whoosh


def land(heavy: bool) -> np.ndarray:
    n = int((0.35 if heavy else 0.22) * SR)
    t = np.arange(n) / SR
    f0 = 55 if heavy else 75
    boom = np.sin(2 * np.pi * f0 * t * (1 - 0.5 * t / t[-1])) * env(n, 0.001, 0.08 if heavy else 0.05)
    dust = lowpass(rng.uniform(-1, 1, n), 1800 if heavy else 2400) * env(n, 0.002, 0.07 if heavy else 0.04)
    return 1.0 * boom + 0.6 * dust


if __name__ == "__main__":
    for k in range(4):
        save(f"footstep_{k + 1:02d}.wav", footstep(k), 0.7)
    save("jump.wav", jump(), 0.6)
    save("land.wav", land(False), 0.8)
    save("land_heavy.wav", land(True), 0.9)
