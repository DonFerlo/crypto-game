#!/usr/bin/env python3
"""Generate placeholder weapon/UI sounds as 22kHz mono WAVs (stdlib only)."""
import math
import random
import struct
import wave
from pathlib import Path

SR = 22050
OUT = Path(__file__).resolve().parent.parent / "audio"
OUT.mkdir(exist_ok=True)
random.seed(7)


def write_wav(name, samples):
    samples = [max(-1.0, min(1.0, s)) for s in samples]
    with wave.open(str(OUT / name), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(s * 32000)) for s in samples))
    print("wrote", name)


def lowpass(samples, alpha):
    out, prev = [], 0.0
    for s in samples:
        prev = prev + alpha * (s - prev)
        out.append(prev)
    return out


def gunshot(length, body_freq, decay, crack=0.6, lp=0.5):
    n = int(SR * length)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * decay)
        noise = (random.random() * 2 - 1) * env
        body = math.sin(2 * math.pi * body_freq * t * (1 - t * 2)) * env
        out.append(noise * crack + body * (1 - crack))
    return lowpass(out, lp)


def tone(length, freq, decay=8.0, kind="sine"):
    n = int(SR * length)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * decay)
        v = math.sin(2 * math.pi * freq * t)
        if kind == "square":
            v = 1.0 if v > 0 else -1.0
        out.append(v * env * 0.6)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] if i < len(t) else 0.0 for t in tracks) for i in range(n)]


def delayed(samples, seconds):
    return [0.0] * int(SR * seconds) + list(samples)


def footstep(length, thud_freq, lp, scuff=0.4):
    """Soft body-weight step: low thud + brief scuff transient."""
    n = int(SR * length)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 26)
        thud = math.sin(2 * math.pi * thud_freq * t * (1 - t)) * env
        noise = (random.random() * 2 - 1) * math.exp(-t * 70) * scuff
        out.append(thud * 0.7 + noise)
    return lowpass(out, lp)


def ambient(length, base_freq, noise_amt, lp, hum2=0.0):
    """Seamless-ish looping bed: low hum (+ optional 2nd partial) under
    band-limited noise, crossfade-wrapped so the loop point doesn't click."""
    n = int(SR * length)
    out = []
    for i in range(n):
        t = i / SR
        v = math.sin(2 * math.pi * base_freq * t) * 0.5
        if hum2:
            v += math.sin(2 * math.pi * hum2 * t) * 0.25
        v += (random.random() * 2 - 1) * noise_amt
        out.append(v)
    out = lowpass(out, lp)
    # Crossfade the last `xf` samples with the first `xf` so it tiles cleanly
    xf = int(SR * 0.25)
    for i in range(xf):
        a = i / xf
        out[n - xf + i] = out[n - xf + i] * (1 - a) + out[i] * a
    return [s * 0.5 for s in out]


write_wav("shot_ar.wav", gunshot(0.16, 160, 38, crack=0.65, lp=0.45))
write_wav("shot_smg.wav", gunshot(0.10, 220, 55, crack=0.7, lp=0.55))
write_wav("shot_shotgun.wav", gunshot(0.35, 90, 16, crack=0.55, lp=0.3))
write_wav("shot_sniper.wav", gunshot(0.5, 70, 10, crack=0.5, lp=0.25))
write_wav("hit.wav", tone(0.07, 1200, 40))
write_wav("kill.wav", mix(tone(0.12, 880, 18), delayed(tone(0.2, 1320, 14), 0.08)))
write_wav("reload.wav", mix(tone(0.05, 500, 50, "square"),
                            delayed(tone(0.05, 700, 50, "square"), 0.35),
                            delayed(tone(0.06, 420, 45, "square"), 0.8)))
write_wav("ui_click.wav", tone(0.05, 950, 60))
write_wav("ui_hover.wav", [s * 0.4 for s in tone(0.03, 1500, 90)])  # soft tick
write_wav("ui_equip.wav", mix(tone(0.08, 660, 20), delayed(tone(0.10, 880, 16), 0.06),
                              delayed(tone(0.16, 1320, 12), 0.12)))  # confirm chord
write_wav("round_start.wav", mix(tone(0.15, 660, 12), delayed(tone(0.3, 990, 9), 0.15)))
write_wav("victory.wav", mix(tone(0.25, 523, 7), delayed(tone(0.25, 659, 7), 0.18),
                             delayed(tone(0.45, 784, 5), 0.36)))
write_wav("defeat.wav", mix(tone(0.3, 392, 6), delayed(tone(0.5, 262, 4), 0.25)))
# Movement: two footstep variants (alternated per stride), jump grunt, landing
write_wav("step_a.wav", footstep(0.12, 130, 0.4, scuff=0.45))
write_wav("step_b.wav", footstep(0.12, 110, 0.35, scuff=0.55))
# Surface variants (player picks by arena.footstep_surface; falls back to step_*)
# Metal: brighter, ringing — less lowpass + a faint high tone
write_wav("step_metal_a.wav", mix(footstep(0.12, 160, 0.7, scuff=0.3),
                                  [s * 0.25 for s in tone(0.08, 2400, 30)]))
write_wav("step_metal_b.wav", mix(footstep(0.12, 150, 0.65, scuff=0.35),
                                  [s * 0.2 for s in tone(0.07, 2000, 32)]))
# Snow: muffled, soft — heavy lowpass, more scuff, lower body
write_wav("step_snow_a.wav", [s * 0.8 for s in footstep(0.14, 90, 0.22, scuff=0.7)])
write_wav("step_snow_b.wav", [s * 0.8 for s in footstep(0.14, 80, 0.2, scuff=0.8)])
write_wav("jump.wav", mix(tone(0.10, 320, 26), footstep(0.08, 150, 0.5, scuff=0.3)))
write_wav("land.wav", footstep(0.20, 80, 0.3, scuff=0.7))
# Pickups: rising two-note chime; overdrive gets a bigger triad
def glassbreak(length):
    """Bright shatter: high noise crackle under a fast downward chirp."""
    n = int(SR * length)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 18)
        chirp = math.sin(2 * math.pi * (1400 - 900 * t / length) * t) * env * 0.5
        crackle = (random.random() * 2 - 1) * math.exp(-t * 30) * 0.6
        out.append(chirp + crackle)
    return out


def heartbeat(length):
    """Low lub-dub then silence to the loop point. length = full loop period."""
    n = int(SR * length)
    out = [0.0] * n

    def thump(start, dur, freq, amp):
        s0 = int(SR * start)
        for i in range(int(SR * dur)):
            t = i / SR
            env = math.exp(-t * 22)
            if s0 + i < n:
                out[s0 + i] += math.sin(2 * math.pi * freq * t * (1 - t)) * env * amp
    thump(0.0, 0.18, 90, 0.9)    # lub
    thump(0.22, 0.16, 72, 0.6)   # dub
    return lowpass(out, 0.5)


write_wav("heartbeat.wav", heartbeat(1.0))
write_wav("shield_break.wav", glassbreak(0.35))
write_wav("pickup.wav", mix(tone(0.10, 784, 22), delayed(tone(0.14, 1175, 16), 0.07)))
write_wav("powerup.wav", mix(tone(0.12, 523, 14), delayed(tone(0.12, 784, 13), 0.08),
                             delayed(tone(0.22, 1047, 10), 0.16)))
# Ambient loop beds (played low under each map; loop_mode set at runtime)
write_wav("amb_wind.wav", ambient(2.5, 70, 0.5, 0.06))
write_wav("amb_hum.wav", ambient(2.5, 60, 0.12, 0.04, hum2=90))
write_wav("amb_rumble.wav", ambient(2.5, 38, 0.3, 0.02))
