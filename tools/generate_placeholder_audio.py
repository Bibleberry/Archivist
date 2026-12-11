#!/usr/bin/env python3
"""Generate original, neutral placeholder WAV fixtures for Archivist Build 021.

Uses Python standard library only. Deterministic seeds ensure bit-identical
reproduction. These files are engineering test fixtures, not creative proposals
for the game's soundtrack. Replace them freely by overwriting the WAV/OGG files
or updating content/audio/audio_manifest.json.
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave
from pathlib import Path

MIX_RATE = 22050
TWO_PI = 2.0 * math.pi


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = bytearray(len(samples) * 2)
    for i, s in enumerate(samples):
        clamped = max(-1.0, min(1.0, s))
        struct.pack_into("<h", pcm, i * 2, int(round(clamped * 32767.0)))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(MIX_RATE)
        wf.writeframes(pcm)


def lowpass(samples: list[float], alpha: float) -> list[float]:
    out = [0.0] * len(samples)
    prev = 0.0
    for i, s in enumerate(samples):
        prev = prev + alpha * (s - prev)
        out[i] = prev
    return out


def highpass(samples: list[float], alpha: float) -> list[float]:
    out = [0.0] * len(samples)
    prev_in = 0.0
    prev_out = 0.0
    for i, s in enumerate(samples):
        val = alpha * (prev_out + s - prev_in)
        out[i] = val
        prev_in = s
        prev_out = val
    return out


def make_seamless_noise_loop(
    duration: float, seed: int, lp_alpha: float, hp_alpha: float, gain: float
) -> list[float]:
    """Generate a seamless looping filtered-noise bed via equal-power overlap."""
    n = int(round(duration * MIX_RATE))
    xfade = int(round(0.4 * MIX_RATE))
    rng = random.Random(seed)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n + xfade)]
    filtered = highpass(lowpass(raw, lp_alpha), hp_alpha)
    out = [0.0] * n
    for i in range(n):
        if i < xfade:
            w = i / float(xfade)
            a = math.sin(w * math.pi * 0.5)
            b = math.cos(w * math.pi * 0.5)
            out[i] = (filtered[i] * a + filtered[n + i] * b) * gain
        else:
            out[i] = filtered[i] * gain
    return out


def make_neutral_harmonic_loop(
    duration: float, freqs_and_gains: list[tuple[float, float]], mod_cycles: int = 1
) -> list[float]:
    """Generate a phase-locked seamless neutral test signal (no melody or genre)."""
    n = int(round(duration * MIX_RATE))
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        # Gentle slow amplitude breath locked to integer cycles over duration.
        breath = 0.88 + 0.12 * math.sin(TWO_PI * mod_cycles * i / float(n))
        val = 0.0
        for freq, amp in freqs_and_gains:
            # Snap frequency to an exact integer number of cycles over duration for click-free loop.
            cycles = max(1, int(round(freq * duration)))
            val += amp * math.sin(TWO_PI * cycles * i / float(n))
        out[i] = val * breath
    return out


# --- SFX generators -----------------------------------------------------------


def gen_visitor_knock() -> list[float]:
    duration = 0.65
    n = int(round(duration * MIX_RATE))
    rng = random.Random(1927)
    knocks = (0.0, 0.2, 0.4)
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        val = 0.0
        for start in knocks:
            dt = t - start
            if 0.0 <= dt < 0.14:
                thump = math.exp(-dt * 40.0) * (
                    0.7 * math.sin(TWO_PI * 105.0 * dt)
                    + 0.3 * math.sin(TWO_PI * 240.0 * dt)
                )
                transient = math.exp(-dt * 140.0) * 0.3 * rng.uniform(-1.0, 1.0)
                val += thump + transient
        out[i] = val * 0.55
    return out


def gen_book_page_turn() -> list[float]:
    duration = 0.34
    n = int(round(duration * MIX_RATE))
    rng = random.Random(2101)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    shaped = highpass(lowpass(raw, 0.38), 0.72)
    out = [0.0] * n
    for i in range(n):
        u = i / float(n - 1)
        env = math.sin(math.pi * u) ** 1.6 * (0.65 + 0.35 * math.sin(math.pi * 3.0 * u))
        out[i] = shaped[i] * env * 0.65
    return out


def gen_paper_handle() -> list[float]:
    duration = 0.24
    n = int(round(duration * MIX_RATE))
    rng = random.Random(2102)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    shaped = highpass(lowpass(raw, 0.48), 0.65)
    out = [0.0] * n
    for i in range(n):
        u = i / float(n - 1)
        env = (math.sin(math.pi * u) ** 1.2) * (0.55 + 0.45 * abs(math.sin(TWO_PI * 2.5 * u)))
        out[i] = shaped[i] * env * 0.58
    return out


def gen_door_latch() -> list[float]:
    duration = 0.42
    n = int(round(duration * MIX_RATE))
    rng = random.Random(2103)
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        val = 0.0
        # Metallic latch click at t=0.02
        if 0.02 <= t < 0.08:
            dt = t - 0.02
            val += math.exp(-dt * 95.0) * (
                0.45 * math.sin(TWO_PI * 820.0 * dt)
                + 0.35 * math.sin(TWO_PI * 1420.0 * dt)
                + 0.25 * rng.uniform(-1.0, 1.0)
            )
        # Soft wooden body thud at t=0.14
        if 0.14 <= t < 0.38:
            dt = t - 0.14
            val += math.exp(-dt * 24.0) * (
                0.65 * math.sin(TWO_PI * 88.0 * dt)
                + 0.25 * math.sin(TWO_PI * 170.0 * dt)
                + 0.18 * math.exp(-dt * 70.0) * rng.uniform(-1.0, 1.0)
            )
        out[i] = val * 0.60
    return out


def gen_drawer_slide() -> list[float]:
    duration = 0.52
    n = int(round(duration * MIX_RATE))
    rng = random.Random(2104)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    wood_scrape = highpass(lowpass(raw, 0.12), 0.90)
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        u = i / float(n - 1)
        slide_env = math.sin(math.pi * min(1.0, u / 0.85)) ** 1.1 if u < 0.85 else 0.0
        val = wood_scrape[i] * slide_env * 1.4
        # Soft wood stop bump near end
        if 0.38 <= t < 0.50:
            dt = t - 0.38
            val += math.exp(-dt * 35.0) * 0.45 * math.sin(TWO_PI * 115.0 * dt)
        out[i] = val * 0.55
    return out


def gen_telephone_ring() -> list[float]:
    duration = 1.10
    n = int(round(duration * MIX_RATE))
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        # Classic twin-bell cadence: two short bursts (0.00-0.36, 0.48-0.88)
        in_burst = (0.0 <= t < 0.36) or (0.48 <= t < 0.88)
        if in_burst:
            bt = t if t < 0.4 else (t - 0.48)
            blen = 0.36 if t < 0.4 else 0.40
            edge = min(1.0, bt / 0.015) * min(1.0, (blen - bt) / 0.03)
            # Mechanical clapper modulation at 18 Hz
            clapper = 0.55 + 0.45 * abs(math.sin(math.pi * 18.0 * bt))
            bell = (
                0.50 * math.sin(TWO_PI * 1180.0 * t)
                + 0.32 * math.sin(TWO_PI * 1540.0 * t)
                + 0.18 * math.sin(TWO_PI * 2410.0 * t)
            )
            out[i] = bell * clapper * edge * 0.38
    return out


def gen_event_chime() -> list[float]:
    duration = 1.25
    n = int(round(duration * MIX_RATE))
    out = [0.0] * n
    for i in range(n):
        t = i / float(MIX_RATE)
        attack = min(1.0, t / 0.012)
        decay = math.exp(-t * 3.2)
        val = (
            0.65 * math.sin(TWO_PI * 392.0 * t)
            + 0.25 * math.sin(TWO_PI * 587.33 * t)
            + 0.10 * math.sin(TWO_PI * 784.0 * t)
        )
        out[i] = val * attack * decay * 0.38
    return out


# --- Ambience loop generators (4.0s seamless) ---------------------------------


def gen_amb_office_day() -> list[float]:
    # Gentle neutral room air (warm low-mid filtered noise)
    return make_seamless_noise_loop(4.0, 3101, lp_alpha=0.07, hp_alpha=0.96, gain=0.22)


def gen_amb_office_afternoon() -> list[float]:
    # Slightly darker, calmer afternoon room air
    return make_seamless_noise_loop(4.0, 3102, lp_alpha=0.05, hp_alpha=0.97, gain=0.18)


def gen_amb_office_night() -> list[float]:
    # Very quiet night room air + faint steady 1 Hz soft clock-like tick
    bed = make_seamless_noise_loop(4.0, 3103, lp_alpha=0.04, hp_alpha=0.97, gain=0.14)
    n = len(bed)
    for sec in range(4):
        start_idx = sec * MIX_RATE
        for j in range(int(0.03 * MIX_RATE)):
            idx = (start_idx + j) % n
            dt = j / float(MIX_RATE)
            tick = math.exp(-dt * 180.0) * math.sin(TWO_PI * 620.0 * dt) * 0.09
            bed[idx] += tick
    return bed


def gen_amb_alternate_place() -> list[float]:
    # Distinct breezy open-air test bed (higher bandwidth + slow swell)
    bed = make_seamless_noise_loop(4.0, 3104, lp_alpha=0.18, hp_alpha=0.92, gain=0.24)
    n = len(bed)
    for i in range(n):
        swell = 0.72 + 0.28 * math.sin(TWO_PI * i / float(n))
        bed[i] *= swell
    return bed


# --- Music neutral test-signal loops (4.0s seamless) --------------------------


def gen_mus_test_title() -> list[float]:
    # Neutral open fifth test signal centered at A3 (220 Hz)
    return make_neutral_harmonic_loop(
        4.0, [(220.0, 0.14), (330.0, 0.09), (440.0, 0.04)], mod_cycles=1
    )


def gen_mus_test_day() -> list[float]:
    # Neutral open fifth test signal centered at C4 (261.6 Hz)
    return make_neutral_harmonic_loop(
        4.0, [(261.63, 0.13), (392.0, 0.08), (523.25, 0.03)], mod_cycles=1
    )


def gen_mus_test_afternoon() -> list[float]:
    # Softer, lower neutral test signal centered at G3 (196 Hz)
    return make_neutral_harmonic_loop(
        4.0, [(196.0, 0.12), (293.66, 0.07)], mod_cycles=1
    )


def gen_mus_test_special_event() -> list[float]:
    # Distinct suspended neutral test signal centered at D4 (293.66 Hz)
    return make_neutral_harmonic_loop(
        4.0, [(293.66, 0.13), (392.0, 0.08), (587.33, 0.04)], mod_cycles=2
    )


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    base = repo_root / "assets" / "audio"

    files = {
        base / "sfx" / "sfx_visitor_knock.wav": gen_visitor_knock(),
        base / "sfx" / "sfx_book_page_turn.wav": gen_book_page_turn(),
        base / "sfx" / "sfx_paper_handle.wav": gen_paper_handle(),
        base / "sfx" / "sfx_door_latch.wav": gen_door_latch(),
        base / "sfx" / "sfx_drawer_slide.wav": gen_drawer_slide(),
        base / "sfx" / "sfx_telephone_ring.wav": gen_telephone_ring(),
        base / "sfx" / "sfx_event_chime.wav": gen_event_chime(),
        base / "ambience" / "amb_office_day.wav": gen_amb_office_day(),
        base / "ambience" / "amb_office_afternoon.wav": gen_amb_office_afternoon(),
        base / "ambience" / "amb_office_night.wav": gen_amb_office_night(),
        base / "ambience" / "amb_alternate_place.wav": gen_amb_alternate_place(),
        base / "music" / "mus_test_title.wav": gen_mus_test_title(),
        base / "music" / "mus_test_day.wav": gen_mus_test_day(),
        base / "music" / "mus_test_afternoon.wav": gen_mus_test_afternoon(),
        base / "music" / "mus_test_special_event.wav": gen_mus_test_special_event(),
    }

    total_bytes = 0
    for path, samples in files.items():
        write_wav(path, samples)
        size = os.path.getsize(path)
        total_bytes += size
        print(f"Wrote {path.relative_to(repo_root)} ({len(samples)} samples, {size} bytes)")
    print(f"Total: {len(files)} files, {total_bytes} bytes")


if __name__ == "__main__":
    main()
