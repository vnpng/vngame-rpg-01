#!/usr/bin/env python3
"""Synthesize original ambient music loops and clean signal sound effects (no external samples)."""
from __future__ import annotations

import math
import subprocess
import wave
from pathlib import Path

try:
    import numpy as np
except ImportError:
    np = None

OUT = Path(__file__).resolve().parents[1] / "assets/audio"
TMP = Path("/tmp/rpgdev/audio_synth")
SR = 44100


def write_wav(name: str, data) -> Path:
    TMP.mkdir(parents=True, exist_ok=True)
    p = TMP / f"{name}.wav"
    if np is not None:
        arr = np.asarray(data, dtype=np.float64)
        arr = np.clip(arr, -0.95, 0.95)
        pcm = (arr * 32767).astype(np.int16)
        raw = pcm.tobytes()
    else:
        raw = b"".join(int(max(-0.95, min(0.95, float(x))) * 32767).to_bytes(2, "little", signed=True) for x in data)
    with wave.open(str(p), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(raw)
    return p


def to_ogg(wav_path: Path, ogg_name: str) -> None:
    dst = OUT / ogg_name
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(wav_path), "-c:a", "libvorbis", "-q:a", "4", str(dst)], check=True)


def synth_loop(name: str, ogg_name: str, mode: str, seconds: int = 20) -> None:
    n = SR * seconds
    t = np.arange(n) / SR if np is not None else [i / SR for i in range(n)]
    rng = np.random.default_rng(202701 if mode == "title" else 202702)
    if np is not None:
        white = rng.normal(0, 1, n)
        # Cheap 1-pole lowpass wind noise with crossfade loop seam.
        wind = np.zeros(n)
        acc = 0.0
        for i in range(n):
            acc += 0.015 * (white[i] - acc)
            wind[i] = acc * 3.2
        lfo = 0.5 + 0.5 * np.sin(2 * np.pi * t / seconds * 3)
        wind *= (0.22 + 0.25 * lfo)
        if mode == "title":
            freqs = [73.416, 110.0, 146.832, 220.0, 293.665]
            sig = np.zeros(n)
            for j, f in enumerate(freqs):
                sig += (0.09 / (1 + j * 0.25)) * np.sin(2 * np.pi * f * t + 0.35 * np.sin(2 * np.pi * t / seconds * (j + 1)))
                sig += 0.025 * np.sin(2 * np.pi * f * 2.003 * t)
            # Slow breathing chord envelope.
            env = 0.72 + 0.22 * np.sin(2 * np.pi * t / seconds * 2)
            mono = sig * env + wind * 0.45
        else:
            freqs = [55.0, 73.416, 82.407, 110.0]
            sig = np.zeros(n)
            for j, f in enumerate(freqs):
                sig += (0.10 / (1 + j * 0.2)) * np.sin(2 * np.pi * f * t + 0.5 * np.sin(2 * np.pi * t / seconds * 2))
            # Distant metallic pings with inharmonic partials.
            ping_times = [1.5, 5.8, 9.2, 14.0, 17.4, 21.0]
            for idx, pt in enumerate(ping_times):
                mask = t >= pt
                tt = np.where(mask, t - pt, 0.0)
                base = 420.0 + idx * 53.0
                p = (np.sin(2 * np.pi * base * tt) + 0.6 * np.sin(2 * np.pi * base * 2.71 * tt) + 0.35 * np.sin(2 * np.pi * base * 4.13 * tt)) * np.exp(-tt * 4.5) * mask * 0.055
                sig += p
            pulse = 0.04 * (0.5 + 0.5 * np.sin(2 * np.pi * 2.0 * t)) * np.sin(2 * np.pi * 55.0 * t)
            mono = sig + pulse + wind * 0.8

        # Seamless loop crossfade of last 2 seconds with head.
        fade_n = SR * 2
        mono[:fade_n] = mono[:fade_n] * np.linspace(0, 1, fade_n) + mono[-fade_n:] * np.linspace(1, 0, fade_n)
        mono = mono[:-fade_n]
        # Slight stereo width via delayed copy.
        delay = int(SR * 0.017)
        right = np.roll(mono, delay)
        stereo = np.stack([mono * 0.85, right * 0.85], axis=1)
        write_wav(name, stereo)
    to_ogg(TMP / f"{name}.wav", ogg_name)


def synth_chime(name: str, ogg_name: str, kind: str) -> None:
    dur = {"heal": 0.75, "level_up": 1.15, "alarm": 1.0, "pulse": 0.85}[kind]
    n = int(SR * dur)
    t = np.arange(n) / SR
    if kind == "heal":
        sig = sum(0.16 * np.sin(2 * np.pi * f * t) for f in [523.25, 659.25, 783.99]) * np.exp(-t * 2.8)
        sig += 0.12 * np.sin(2 * np.pi * 1046.5 * t) * np.maximum(0, 1 - np.maximum(0, t - 0.18) * 3) * np.exp(-t * 2)
    elif kind == "level_up":
        freqs = [392.0, 493.88, 587.33, 783.99]
        sig = np.zeros(n)
        for i, f in enumerate(freqs):
            st = i * 0.16
            tt = np.maximum(0, t - st)
            sig += 0.18 * np.sin(2 * np.pi * f * tt) * np.exp(-tt * 4.0) * (t >= st)
    elif kind == "alarm":
        f = 620 + 210 * np.sin(2 * np.pi * 3.5 * t)
        phase = 2 * np.pi * np.cumsum(f) / SR
        sig = 0.22 * np.sin(phase) * (0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 5 * t)))
    else:  # pulse
        f = np.linspace(900, 95, n)
        phase = 2 * np.pi * np.cumsum(f) / SR
        sig = (0.30 * np.sin(phase) + 0.12 * np.sin(2 * phase)) * np.exp(-t * 3.2)
    env = np.minimum(1.0, t * 80) * np.minimum(1.0, (dur - t) * 20)
    mono = sig * env
    stereo = np.stack([mono, np.roll(mono, int(SR * 0.006))], axis=1)
    write_wav(name, stereo)
    to_ogg(TMP / f"{name}.wav", ogg_name)


def main() -> None:
    if np is None:
        raise RuntimeError("numpy required in build environment for synthesis")
    OUT.mkdir(parents=True, exist_ok=True)
    synth_loop("title_loop", "music_title.ogg", "title", 20)
    synth_loop("wastes_loop", "music_wastes.ogg", "wastes", 24)
    synth_chime("sfx_heal", "heal.ogg", "heal")
    synth_chime("sfx_level_up", "level_up.ogg", "level_up")
    synth_chime("sfx_alarm", "alarm.ogg", "alarm")
    synth_chime("sfx_pulse", "pulse.ogg", "pulse")
    print("Synthesized 6 original audio tracks")


if __name__ == "__main__":
    main()
