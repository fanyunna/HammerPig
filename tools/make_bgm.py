"""生成一段可无缝循环的房间 BGM（16 秒，60 BPM，Am–F–C–G）。

为什么离线生成：Godot 里现算 70 万个采样会卡住首帧，numpy 一遍几十毫秒。
风格刻意做得"闷、慢、稀疏"——这是个欠债还钱的房间，不要旋律感，只要不安的底。
用法: python tools/make_bgm.py --out assets/audio/bgm_loop.wav
"""
import argparse
import numpy as np
import soundfile as sf

RATE = 44100
BPM = 60.0
BEAT = 60.0 / BPM          # 1 秒一拍
BARS = 4
BAR = BEAT * 4
LOOP = BAR * BARS          # 16 秒
TAIL = 3.0                 # 尾巴卷回开头，循环才没有断口

# 每小节一个和弦：Am - F - C - G（A 小调 i-VI-III-VII，最不容易出错的进行）
CHORDS = [
    [110.00, 164.81, 220.00, 261.63],  # A2 E3 A3 C4
    [87.31, 130.81, 174.61, 220.00],   # F2 C3 F3 A3
    [130.81, 196.00, 261.63, 329.63],  # C3 G3 C4 E4
    [98.00, 146.83, 196.00, 246.94],   # G2 D3 G3 B3
]


def voice(freq: float, dur: float, amp: float, attack: float, release: float, harmonics=4) -> np.ndarray:
    """一个柔和的 pad 声部：几个谐波叠加 + 慢起慢落，避免任何"电子味"的瞬态。"""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n, dtype=np.float32)
    for h in range(1, harmonics + 1):
        # 谐波越高越弱，且略微失谐，听起来像两把乐器而不是一个正弦
        x += (np.sin(2 * np.pi * freq * h * t) * (1.0 / (h * h))).astype(np.float32)
        x += (np.sin(2 * np.pi * freq * h * 1.002 * t) * (0.5 / (h * h))).astype(np.float32)
    env = np.ones(n, dtype=np.float32)
    a = min(int(attack * RATE), n // 2)
    r = min(int(release * RATE), n // 2)
    if a > 0:
        env[:a] = np.linspace(0, 1, a) ** 1.5
    if r > 0:
        env[-r:] = np.linspace(1, 0, r) ** 1.2
    return x * env * amp


def pluck(freq: float, dur: float, amp: float) -> np.ndarray:
    """短促的拨弦：衰减很快，只用来点出节拍，不构成旋律。"""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n, dtype=np.float32)
    for h in range(1, 6):
        x += (np.sin(2 * np.pi * freq * h * t) * (1.0 / h)).astype(np.float32)
    return x * np.exp(-6.0 * t / dur) * amp


def tick(amp: float) -> np.ndarray:
    """木质的"嗒"：极短噪声 + 1.2kHz 衰减，音量小到只在安静时隐约听见。"""
    n = int(0.045 * RATE)
    rng = np.random.default_rng(7)
    x = rng.uniform(-1, 1, n).astype(np.float32) * np.exp(-np.linspace(0, 9, n))
    t = np.arange(n) / RATE
    x += (np.sin(2 * np.pi * 1200 * t) * np.exp(-np.linspace(0, 12, n))).astype(np.float32) * 0.6
    return x * amp


def reverb(x: np.ndarray, wet: float = 0.16) -> np.ndarray:
    n = len(x)
    dry = x.copy()
    wetbuf = np.zeros(n, dtype=np.float32)
    for d_ms, fb in [(31.0, 0.42), (43.0, 0.36), (57.0, 0.30)]:
        d = int(RATE * d_ms / 1000)
        y = np.zeros(n, dtype=np.float32)
        y[:n] = x
        for i in range(d, n):
            y[i] += y[i - d] * fb
        wetbuf += y
    return dry * (1.0 - wet) + (wetbuf / 3.0) * (wet * 2.0)


def build() -> np.ndarray:
    total = int((LOOP + TAIL) * RATE)
    buf = np.zeros(total, dtype=np.float32)

    def put(x: np.ndarray, at: float, gain: float = 1.0):
        s = int(at * RATE)
        e = min(total, s + len(x))
        buf[s:e] += x[: e - s] * gain

    for bar in range(BARS):
        chord = CHORDS[bar % len(CHORDS)]
        base = bar * BAR
        # pad：每个和弦音一条，长度盖过小节一点点，让和声交叉淡入
        for i, f in enumerate(chord):
            put(voice(f, BAR * 1.25, 0.16 if i else 0.20, 1.0, 1.6), base)
        # 低音：只在小节第一拍，很轻
        put(voice(chord[0] / 2.0, BAR * 0.9, 0.22, 0.05, 0.6, harmonics=2), base)
        # 拨弦：第 1、2.5、3.5 拍各一下，音符从和弦里取
        for k, pos in enumerate([0.0, 1.5, 2.5]):
            put(pluck(chord[(k + 1) % len(chord)] * 2.0, 0.9, 0.09), base + pos * BEAT)
        # 节拍器：每拍一下，第四拍略轻
        for b in range(4):
            put(tick(0.05 if b else 0.07), base + b * BEAT)

    out = reverb(buf, 0.16)
    # 尾巴卷回开头：把 LOOP 之后的部分叠到前 TAIL 秒，循环点就无缝
    tail = len(out) - int(LOOP * RATE)
    out[:tail] += out[-tail:]
    out = out[: int(LOOP * RATE)]
    # 归一化到峰值 0.62，给游戏音效留出空间
    out = out / (np.max(np.abs(out)) or 1.0) * 0.62
    n = int(0.01 * RATE)
    out[:n] *= np.linspace(0, 1, n)
    out[-n:] *= np.linspace(1, 0, n)
    return out.astype(np.float32)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    x = build()
    sf.write(a.out, x, RATE, subtype="PCM_16")
    import os
    print(f"bgm {len(x) / RATE:.2f}s  {os.path.getsize(a.out) // 1024}KB  rms={float(np.sqrt(np.mean(x ** 2))):.3f}")
