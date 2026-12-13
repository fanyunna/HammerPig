"""把 Kenney 的采样（CC0）和程序化的低频/余振叠成游戏用的单声道 wav。

为什么不在游戏里叠：运行时只能同时播两条流，既占播放器又难对齐相位；
离线混好一个文件，运行时就是一次 play()，包体也更小（16-bit 单声道 44.1k）。

用法:
  python tools/blend_audio.py --impact <impact-sounds>/Audio --casino <casino-audio>/Audio --out assets/audio
"""
import argparse
import os
import numpy as np
import soundfile as sf

RATE = 44100


def load(path: str) -> np.ndarray:
    """读任意采样率/声道的 ogg，统一成 44.1k 单声道 float32。"""
    data, sr = sf.read(path, always_2d=True, dtype="float32")
    mono = data.mean(axis=1)
    if sr != RATE:
        n = int(round(len(mono) * RATE / sr))
        mono = np.interp(np.linspace(0, len(mono) - 1, n), np.arange(len(mono)), mono).astype(np.float32)
    return mono


def trim(x: np.ndarray, thr: float = 0.02, pad: float = 0.004) -> np.ndarray:
    """切掉首尾静音：采样自带几十毫秒空白，不剪会让打击感变钝。"""
    peak = float(np.max(np.abs(x))) or 1.0
    idx = np.where(np.abs(x) > thr * peak)[0]
    if len(idx) == 0:
        return x
    a = max(0, idx[0] - int(pad * RATE))
    b = min(len(x), idx[-1] + int(pad * RATE))
    return x[a:b]


def sub(dur: float, f0: float, f1: float, amp: float, decay: float = 5.0) -> np.ndarray:
    """低频下潜：给撞击"体积感"，只用正弦，别加噪声（会糊）。"""
    n = int(dur * RATE)
    t = np.linspace(0.0, 1.0, n, dtype=np.float32)
    f = f0 + (f1 - f0) * t
    phase = np.cumsum(2.0 * np.pi * f / RATE)
    return (np.sin(phase) * amp * np.exp(-decay * t)).astype(np.float32)


def ring(dur: float, f0: float, f1: float, amp: float, decay: float = 9.0) -> np.ndarray:
    """金属余振：高频正弦缓慢下滑，衰减比 sub 慢才"叮"得住。"""
    n = int(dur * RATE)
    t = np.linspace(0.0, 1.0, n, dtype=np.float32)
    f = f0 + (f1 - f0) * t
    phase = np.cumsum(2.0 * np.pi * f / RATE)
    return (np.sin(phase) * amp * np.exp(-decay * t)).astype(np.float32)


def noise(dur: float, amp: float, decay: float = 10.0, lp: float = 0.3, seed: int = 0) -> np.ndarray:
    """一阶低通噪声：碎片、纸、摩擦。lp 越小越闷。"""
    rng = np.random.default_rng(seed)
    n = int(dur * RATE)
    x = rng.uniform(-1.0, 1.0, n).astype(np.float32)
    y = np.empty(n, dtype=np.float32)
    acc = 0.0
    for i in range(n):
        acc += (x[i] - acc) * lp
        y[i] = acc
    t = np.linspace(0.0, 1.0, n, dtype=np.float32)
    return y * amp * np.exp(-decay * t)


def mix_at(base: np.ndarray, layer: np.ndarray, at: float = 0.0) -> np.ndarray:
    start = int(at * RATE)
    need = start + len(layer)
    if need > len(base):
        base = np.pad(base, (0, need - len(base)))
    base[start:need] += layer
    return base


def lowpass(x: np.ndarray, fc: float) -> np.ndarray:
    """一阶低通：盖章/纸张这类"闷"的音，切掉高频就不刺耳。"""
    a = float(np.exp(-2.0 * np.pi * fc / RATE))
    y = np.empty(len(x), dtype=np.float32)
    acc = 0.0
    for i in range(len(x)):
        acc = a * acc + (1.0 - a) * x[i]
        y[i] = acc
    return y


def highpass(x: np.ndarray, fc: float) -> np.ndarray:
    """一阶高通：铃和金属采样低频很厚，不切会和"破猪"的 sub 撞在一起糊成一片。"""
    a = float(np.exp(-2.0 * np.pi * fc / RATE))
    y = np.empty(len(x), dtype=np.float32)
    px = 0.0
    py = 0.0
    for i in range(len(x)):
        y[i] = a * (py + x[i] - px)
        px = x[i]
        py = y[i]
    return y


def fade(x: np.ndarray, ms: float = 40.0) -> np.ndarray:
    """尾部渐出：切短以后硬截会"咔"，尤其铃类。"""
    n = min(int(ms / 1000.0 * RATE), len(x))
    if n > 0:
        x = x.copy()
        x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def reverb(x: np.ndarray, wet: float = 0.09, tail: float = 0.10) -> np.ndarray:
    """极简梳状混响：三个延迟反馈并联，只加一点点湿声。

    房间只有几米，混响时间要短；不加会把干采样听成"贴在屏幕上"，
    加太多又会糊掉敲击的瞬态，所以湿声固定在 9%。
    """
    n = len(x) + int(tail * RATE)
    dry = np.pad(x, (0, n - len(x)))
    wetbuf = np.zeros(n, dtype=np.float32)
    for d_ms, fb in [(29.7, 0.34), (37.1, 0.28), (41.1, 0.24)]:
        d = int(RATE * d_ms / 1000.0)
        y = np.zeros(n, dtype=np.float32)
        y[: len(x)] = x
        for i in range(d, n):
            y[i] += y[i - d] * fb
        wetbuf += y
    wetbuf /= 3.0
    return dry * (1.0 - wet) + wetbuf * (wet * 2.0)


def finish(x: np.ndarray, peak: float = 0.9) -> np.ndarray:
    """归一化 + 5ms 淡入淡出：不留爆点，也不让尾部突然截断。"""
    top = float(np.max(np.abs(x))) or 1.0
    x = x / top * peak
    n = min(int(0.005 * RATE), len(x) // 4)
    if n > 0:
        x[:n] *= np.linspace(0.0, 1.0, n)
        x[-n:] *= np.linspace(1.0, 0.0, n)
    return x.astype(np.float32)


def match_rms(x: np.ndarray, target: float, ceiling: float = 0.92) -> np.ndarray:
    """按 RMS 配平，而不是按峰值。

    只按峰值归一化会出现"每声都顶到 0.9、听起来却大小不一"：
    木裂是低频、能量厚（rms 0.106），金属裂是短促高频（rms 0.054），
    峰值一样但后者听起来小一半 —— 金猪反而是最轻的一声，钱就没有分量了。
    """
    r = float(np.sqrt(np.mean(x ** 2))) or 1e-9
    g = target / r
    top = float(np.max(np.abs(x))) * g
    if top > ceiling:
        g *= ceiling / top
    return (x * g).astype(np.float32)


def save(path: str, x: np.ndarray, rms: float | None = None) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    y = finish(reverb(x))
    if rms is not None:
        y = match_rms(y, rms)
    sf.write(path, y, RATE, subtype="PCM_16")
    r = float(np.sqrt(np.mean(y ** 2)))
    print(f"{os.path.basename(path):26s} {len(x) / RATE:5.2f}s  rms={r:.3f} peak={float(np.max(np.abs(y))):.2f}  {os.path.getsize(path) // 1024:4d}KB")


def build(impact: str, casino: str, out: str) -> None:
    def I(name): return trim(load(os.path.join(impact, name)))
    def C(name): return trim(load(os.path.join(casino, name)))

    # —— 破猪：采样打底 + 程序化低频/余振 ——
    for i, src in enumerate(["impactPlate_heavy_000.ogg", "impactPlate_heavy_001.ogg", "impactPlate_heavy_003.ogg"]):
        x = I(src).copy()
        x = mix_at(x, sub(0.20, 95.0, 42.0, 0.55, 5.0))
        x = mix_at(x, noise(0.13, 0.10, 9.0, 0.35, seed=i), 0.02)
        save(os.path.join(out, f"break_ceramic_{i + 1}.wav"), x, rms=0.130)

    for i, src in enumerate(["impactWood_heavy_000.ogg", "impactWood_heavy_002.ogg", "impactWood_heavy_004.ogg"]):
        x = I(src).copy()
        x = mix_at(x, sub(0.18, 70.0, 38.0, 0.45, 6.0))
        save(os.path.join(out, f"break_wood_{i + 1}.wav"), x, rms=0.150)

    for i, src in enumerate(["impactPlate_light_001.ogg", "impactPlate_light_003.ogg", "impactPlate_light_000.ogg"]):
        x = I(src).copy()
        x = mix_at(x, sub(0.16, 80.0, 45.0, 0.35, 6.0))
        x = mix_at(x, noise(0.09, 0.14, 14.0, 0.75, seed=10 + i), 0.005)
        save(os.path.join(out, f"break_dots_{i + 1}.wav"), x, rms=0.120)

    for i, src in enumerate(["impactMetal_heavy_001.ogg", "impactMetal_heavy_003.ogg", "impactMetal_medium_002.ogg"]):
        x = I(src).copy()
        x = mix_at(x, sub(0.22, 100.0, 48.0, 0.40, 5.0))
        x = mix_at(x, ring(0.30, 1850.0, 1500.0, 0.16, 10.0), 0.008)
        save(os.path.join(out, f"break_metal_{i + 1}.wav"), x, rms=0.170)

    # —— 钱：筹码落在绒布上，再补一层金币的金属余韵 ——
    for i, src in enumerate(["chip-lay-1.ogg", "chip-lay-3.ogg"]):
        x = C(src).copy()
        x = mix_at(x, ring(0.26, 2600.0, 1500.0, 0.30, 11.0))
        x = mix_at(x, sub(0.12, 110.0, 60.0, 0.25, 7.0))
        save(os.path.join(out, f"coin_land_{i + 1}.wav"), x, rms=0.100)

    for i, src in enumerate(["chips-collide-1.ogg", "chips-collide-3.ogg"]):
        x = C(src).copy()
        x = mix_at(x, ring(0.16, 3000.0, 2100.0, 0.16, 14.0), 0.004)
        save(os.path.join(out, f"coin_hit_{i + 1}.wav"), x, rms=0.085)

    # —— 牌：翻牌、发牌 ——
    for i, src in enumerate(["card-slide-2.ogg", "card-slide-5.ogg", "card-place-2.ogg"]):
        x = C(src).copy()
        x = mix_at(x, noise(0.08, 0.05, 12.0, 0.5, seed=20 + i), 0.01)
        save(os.path.join(out, f"card_{i + 1}.wav"), x, rms=0.075)

    # —— 下注：筹码叠上桌 ——
    for i, src in enumerate(["chips-stack-2.ogg", "chips-stack-5.ogg"]):
        x = C(src).copy()
        x = mix_at(x, ring(0.12, 2200.0, 1800.0, 0.12, 16.0), 0.004)
        save(os.path.join(out, f"bet_{i + 1}.wav"), x, rms=0.085)

    # —— 进账"叮"：真铃铛，不是正弦。钱的声音必须亮、必须短，不然会盖住下一锤 ——
    for i, src in enumerate(["impactBell_heavy_000.ogg", "impactBell_heavy_002.ogg"]):
        x = trim(highpass(trim(I(src)), 420.0))
        x = fade(x[: int(0.60 * RATE)], 70.0)
        save(os.path.join(out, f"cash_{i + 1}.wav"), x, rms=0.085)

    # —— 盖章 / 账单砸下来：木板拍在桌上，低通掉高频，闷而不刺 ——
    for i, src in enumerate(["impactPlank_medium_001.ogg", "impactSoft_heavy_001.ogg"]):
        x = trim(lowpass(trim(I(src)), 2600.0))
        x = fade(x[: int(0.24 * RATE)], 50.0)
        save(os.path.join(out, f"stamp_{i + 1}.wav"), x, rms=0.110)

    # —— UI 点击：锡罐一碰，6 厘米的"嗒" ——
    for i, src in enumerate(["impactTin_medium_003.ogg", "impactTin_medium_001.ogg"]):
        x = trim(highpass(trim(I(src)), 700.0))
        x = fade(x[: int(0.07 * RATE)], 20.0)
        save(os.path.join(out, f"click_{i + 1}.wav"), x, rms=0.032)

    # —— 硬币滚过桌面：单条筹码摩挲只有 0.17s，接三拍并逐拍变慢变轻，才有"滚过去"的意思 ——
    for i, src in enumerate(["chips-handle-1.ogg", "chips-handle-3.ogg"]):
        s = trim(highpass(trim(C(src)), 550.0), thr=0.01)
        out_roll = s.copy()
        for k in range(1, 3):
            n = int(len(s) * (1.0 + 0.14 * k))
            st = np.interp(np.linspace(0, len(s) - 1, n), np.arange(len(s)), s).astype(np.float32)
            out_roll = np.concatenate([out_roll, (st * (0.82 ** k)).astype(np.float32)])
        save(os.path.join(out, f"coin_roll_{i + 1}.wav"), out_roll, rms=0.050)

    # —— 牌：翻牌、发牌（赌桌是 21 点，牌声比骰子用得多） ——


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--impact", required=True)
    ap.add_argument("--casino", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    build(a.impact, a.casino, a.out)
