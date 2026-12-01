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


def grab() -> np.ndarray:
    """Agarrar el paquete: crujido de cartón + toque sordo."""
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    crinkle = highpass(rng.uniform(-1, 1, n), 1500) * (rng.uniform(0, 1, n) > 0.82)
    crinkle = lowpass(crinkle, 6000) * env(n, 0.005, 0.07)
    tap = np.sin(2 * np.pi * 140 * t) * env(n, 0.001, 0.025)
    return 0.8 * crinkle + 0.7 * tap


def throw() -> np.ndarray:
    """Lanzar suave: soplido que sube y baja."""
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    # barrido del filtro: el ruido "pasa" por delante
    out = np.zeros(n)
    block = 512
    for i in range(0, n, block):
        k = i / n
        cutoff = 600 + 2600 * np.sin(np.pi * k)
        out[i:i + block] = lowpass(noise[i:i + block], cutoff)
    out = highpass(out, 250) * np.sin(np.pi * t / t[-1]) ** 1.5
    return out


def package_hit(heavy: bool, variant: int) -> np.ndarray:
    """Golpe de caja de cartón: hueco, con resonancia media."""
    n = int((0.4 if heavy else 0.22) * SR)
    t = np.arange(n) / SR
    f0 = (70 if heavy else 105) + 9 * variant
    body = np.sin(2 * np.pi * f0 * t * (1 - 0.3 * t / t[-1])) * env(n, 0.001, 0.09 if heavy else 0.045)
    box = np.sin(2 * np.pi * (230 + 25 * variant) * t) * env(n, 0.001, 0.03)
    slap = lowpass(rng.uniform(-1, 1, n), 2200 if heavy else 3200) * env(n, 0.001, 0.025)
    return 1.0 * body + 0.45 * box + 0.6 * slap


def crunch() -> np.ndarray:
    """El paquete se daña: cartón aplastándose."""
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    gate = (rng.uniform(0, 1, n) > 0.7).astype(float)
    crackle = bandpass(rng.uniform(-1, 1, n) * gate, 900, 5000) * env(n, 0.002, 0.09)
    thud = np.sin(2 * np.pi * 90 * t) * env(n, 0.001, 0.05)
    return 0.9 * crackle + 0.8 * thud


def bandpass(x: np.ndarray, low: float, high: float) -> np.ndarray:
    return highpass(lowpass(x, high), low)


def explosion() -> np.ndarray:
    """Explosión cartoon: golpe grave + rugido de ruido + chisporroteo."""
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    freq = 30 + 110 * np.exp(-t * 7)
    boom = np.sin(2 * np.pi * np.cumsum(freq) / SR) * env(n, 0.002, 0.35)
    roar = lowpass(rng.uniform(-1, 1, n), 900) * env(n, 0.003, 0.5)
    crackle = highpass(rng.uniform(-1, 1, n) * (rng.uniform(0, 1, n) > 0.985), 2000) * env(n, 0.05, 0.4)
    out = 1.2 * boom + 1.0 * roar + 0.8 * crackle
    return np.tanh(out * 1.5)


def scream() -> np.ndarray:
    """"¡Aaaaah!" cayendo al vacío: diente de sierra con formantes de la A, bajando de tono."""
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    f0 = 420 * np.exp(-t * 0.45) * (1 + 0.02 * np.sin(2 * np.pi * 6 * t))
    phase = 2 * np.pi * np.cumsum(f0) / SR
    voice = np.zeros(n)
    for h in range(1, 18):
        fh = f0 * h
        # Formantes aproximados de la "a": ~800 Hz y ~1200 Hz.
        w = np.exp(-((fh - 800) / 260) ** 2) + 0.7 * np.exp(-((fh - 1200) / 300) ** 2) + 0.15 / h
        voice += w * np.sin(h * phase)
    fade = np.clip(1 - t / t[-1], 0, 1) ** 0.6
    return voice * env(n, 0.03, 10.0) * fade


def sad_trombone() -> np.ndarray:
    """Trombón triste para la pantalla de despido: wah-wah-wah-waaaah."""
    notes = [(233.1, 0.42), (220.0, 0.42), (207.7, 0.42), (196.0, 1.5)]
    out = []
    for i, (f, dur) in enumerate(notes):
        n = int(dur * SR)
        t = np.arange(n) / SR
        vib = np.ones(n)
        if i == 3:
            vib += 0.025 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t - 0.25, 0, None) * 2
        phase = 2 * np.pi * np.cumsum(f * vib) / SR
        saw = sum(np.sin(h * phase) / h for h in range(1, 14))
        # "Wah": el filtro se abre y se cierra en cada nota.
        wah = np.zeros(n)
        block = 256
        for k in range(0, n, block):
            pos = k / n
            cutoff = 400 + 1600 * np.sin(np.pi * min(pos * (1.6 if i < 3 else 0.6), 1.0))
            wah[k:k + block] = lowpass(saw[k:k + block], cutoff)
        a = env(n, 0.03, dur * (0.5 if i < 3 else 0.9))
        out.append(wah * a)
        out.append(np.zeros(int(0.04 * SR)))
    return np.concatenate(out)


def shout() -> np.ndarray:
    """Grito corto "¡eh!": diente de sierra con formantes de la E, el tono sube."""
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f0 = 230 + 120 * np.clip(t / 0.12, 0, 1) - 40 * np.clip((t - 0.15) / 0.17, 0, 1)
    phase = 2 * np.pi * np.cumsum(f0) / SR
    voice = np.zeros(n)
    for h in range(1, 20):
        fh = f0 * h
        w = np.exp(-((fh - 520) / 180) ** 2) + 0.8 * np.exp(-((fh - 1850) / 320) ** 2) + 0.1 / h
        voice += w * np.sin(h * phase)
    return voice * env(n, 0.015, 0.16)


def rumble(seconds: float = 3.0) -> np.ndarray:
    """Temblor de tierra: ruido muy grave que sube y baja."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    deep = lowpass(lowpass(rng.uniform(-1, 1, n), 120), 90)
    swell = np.sin(np.pi * t / t[-1]) ** 0.8 * (1 + 0.3 * np.sin(2 * np.pi * 3 * t))
    grit = lowpass(rng.uniform(-1, 1, n) * (rng.uniform(0, 1, n) > 0.97), 1200) * 0.3
    return (deep * 3.0 + grit) * swell


def stone_crack() -> np.ndarray:
    """Crujido de piedra/hormigón que se agrieta."""
    n = int(0.45 * SR)
    pops = (rng.uniform(0, 1, n) > 0.985).astype(float) * rng.uniform(-1, 1, n)
    out = bandpass(pops, 300, 4000) * env(n, 0.002, 0.18)
    t = np.arange(n) / SR
    return out * 3 + np.sin(2 * np.pi * 70 * t) * env(n, 0.001, 0.05) * 0.5


def crumble(seconds: float = 1.2, low: float = 1500) -> np.ndarray:
    """Algo que se desmorona: ruido grave + chasquidos que se apagan."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    body = lowpass(rng.uniform(-1, 1, n), low) * env(n, 0.01, seconds * 0.35)
    bits = highpass(rng.uniform(-1, 1, n) * (rng.uniform(0, 1, n) > 0.97), 1500) * env(n, 0.05, seconds * 0.4)
    thump = np.sin(2 * np.pi * 55 * t * (1 - 0.3 * t / t[-1])) * env(n, 0.002, 0.15)
    return body + 0.6 * bits + thump


def whistle() -> np.ndarray:
    """Silbido de algo que cae (tono que baja)."""
    n = int(1.3 * SR)
    t = np.arange(n) / SR
    f = 1500 * np.exp(-t * 0.9) + 300
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR)
    air = bandpass(rng.uniform(-1, 1, n), 800, 3000) * 0.3
    return (tone * 0.5 + air) * np.clip(t / 0.3, 0, 1) * np.clip((t[-1] - t) / 0.05, 0, 1)


def horn() -> np.ndarray:
    """Claxon de coche: dos notas a la vez, cuadradas y filtradas."""
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    wave = np.sign(np.sin(2 * np.pi * 400 * t)) + np.sign(np.sin(2 * np.pi * 500 * t))
    return lowpass(wave, 2500) * env(n, 0.01, 2.0) * np.clip((t[-1] - t) / 0.04, 0, 1)


def engine() -> np.ndarray:
    """Motor revolucionado (el coche desbocado)."""
    n = int(5.0 * SR)
    t = np.arange(n) / SR
    f = 55 + 25 * t / t[-1]
    phase = 2 * np.pi * np.cumsum(f) / SR
    saw = sum(np.sin(h * phase) / h for h in range(1, 10))
    rough = lowpass(rng.uniform(-1, 1, n), 600) * 0.4
    return lowpass(saw + rough, 1200) * np.clip(t / 0.2, 0, 1)


def metal_crash() -> np.ndarray:
    """Choque de coche: golpe metálico con resonancias."""
    n = int(1.5 * SR)
    t = np.arange(n) / SR
    hit = lowpass(rng.uniform(-1, 1, n), 4000) * env(n, 0.001, 0.12)
    rings = sum(np.sin(2 * np.pi * f * t) * env(n, 0.001, d) for f, d in [(320, 0.5), (470, 0.4), (910, 0.25), (1340, 0.2)])
    glass = highpass(rng.uniform(-1, 1, n) * (rng.uniform(0, 1, n) > 0.9), 3000) * env(n, 0.05, 0.3)
    return hit * 1.5 + rings * 0.35 + glass * 0.6


def creak(seconds: float = 2.5, base: float = 90) -> np.ndarray:
    """Crujido largo de estructura (edificio, cadenas)."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    f = base * (1 + 0.25 * np.sin(2 * np.pi * 0.7 * t) + 0.1 * rng.uniform(-1, 1, n).cumsum() / np.sqrt(n))
    phase = 2 * np.pi * np.cumsum(f) / SR
    grain = (np.sin(phase) > 0.6).astype(float) * 2 - 1
    out = bandpass(grain, base * 0.8, base * 20) * np.sin(np.pi * t / t[-1])
    return out


def fanfare() -> np.ndarray:
    """Fanfarria de "¡tramo completado!": arpegio de metales hacia arriba."""
    notes = [(392.0, 0.16), (523.3, 0.16), (659.3, 0.16), (784.0, 0.5), (659.3, 0.14), (784.0, 0.9)]
    out = []
    for f, dur in notes:
        n = int(dur * SR)
        t = np.arange(n) / SR
        vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * (t > 0.2)
        phase = 2 * np.pi * np.cumsum(f * vib) / SR
        brass = sum(np.sin(h * phase) / (h ** 0.9) for h in range(1, 12))
        brass = lowpass(brass, 2600) * env(n, 0.02, dur * 1.2)
        out.append(brass)
    return np.concatenate(out)


def ambience(seconds: float = 24.0) -> np.ndarray:
    """Ambiente de ciudad en ruinas: viento, rumor lejano y sirenas a lo lejos."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    wind = bandpass(rng.uniform(-1, 1, n), 120, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * t / 7.0) ** 2)
    far = lowpass(rng.uniform(-1, 1, n), 80) * 2.0
    siren_f = 650 + 220 * np.sin(2 * np.pi * t / 3.2)
    siren = np.sin(2 * np.pi * np.cumsum(siren_f) / SR) * 0.08
    siren *= np.clip(np.sin(np.pi * (t - 6) / 10), 0, 1)
    out = wind + far + siren
    fade = int(0.5 * SR)  # bucle sin chasquido
    out[:fade] *= np.linspace(0, 1, fade)
    out[-fade:] *= np.linspace(1, 0, fade)
    return out


if __name__ == "__main__":
    for k in range(4):
        save(f"footstep_{k + 1:02d}.wav", footstep(k), 0.7)
    save("jump.wav", jump(), 0.6)
    save("land.wav", land(False), 0.8)
    save("land_heavy.wav", land(True), 0.9)
    save("grab.wav", grab(), 0.7)
    save("throw.wav", throw(), 0.6)
    for k in range(3):
        save(f"package_hit_{k + 1:02d}.wav", package_hit(False, k), 0.8)
    save("package_hit_heavy.wav", package_hit(True, 0), 0.95)
    save("package_crunch.wav", crunch(), 0.85)
    save("explosion.wav", explosion(), 0.95)
    save("fall_scream.wav", scream(), 0.7)
    save("sad_trombone.wav", sad_trombone(), 0.75)
    save("shout.wav", shout(), 0.7)
    save("rumble.wav", rumble(), 0.8)
    save("tile_crack.wav", stone_crack(), 0.7)
    save("tile_fall.wav", crumble(1.0, 1800), 0.8)
    save("debris_whistle.wav", whistle(), 0.35)
    save("debris_impact.wav", crumble(1.2, 1200), 0.95)
    save("crack_warn.wav", np.concatenate([stone_crack(), stone_crack(), rumble(1.0) * 0.5]), 0.75)
    save("crack_open.wav", crumble(1.6, 900), 0.95)
    save("chain_creak.wav", creak(0.8, 180), 0.5)
    save("car_horn.wav", horn(), 0.6)
    save("car_engine.wav", engine(), 0.55)
    save("car_crash.wav", metal_crash(), 0.9)
    save("building_creak.wav", creak(3.2, 60), 0.85)
    save("building_crash.wav", crumble(3.5, 700), 1.0)
    save("fanfare.wav", fanfare(), 0.75)
    save("ambience_city.wav", ambience(), 0.5)
