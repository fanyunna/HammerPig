"""把 Mixkit 下载的 wav（44.1k 立体声）剪成游戏可用的单声道音效。

与 blend_audio.py 的分工：Kenney 包是"打底素材"要叠低频/余振；
Mixkit 这些是成品音效，只需要单声道化、剪长度、剪静音、按 RMS 配平。

用法:
  python tools/blend_mixkit.py --src <mixkit wav 目录> --out assets/audio
"""
import argparse
import os

import numpy as np
import soundfile as sf

RATE = 44100


def load(path: str) -> np.ndarray:
    data, sr = sf.read(path, always_2d=True, dtype="float32")
    mono = data.mean(axis=1)
    if sr != RATE:
        n = int(round(len(mono) * RATE / sr))
        mono = np.interp(np.linspace(0, len(mono) - 1, n), np.arange(len(mono)), mono).astype(np.float32)
    return mono


def trim(x: np.ndarray, thr: float = 0.02, pad: float = 0.004) -> np.ndarray:
    peak = float(np.max(np.abs(x))) or 1.0
    idx = np.where(np.abs(x) > thr * peak)[0]
    if len(idx) == 0:
        return x
    a = max(0, idx[0] - int(pad * RATE))
    b = min(len(x), idx[-1] + int(pad * RATE))
    return x[a:b]


def cut(x: np.ndarray, ms: float, fade_ms: float = 60.0) -> np.ndarray:
    """超长音砍短 + 尾出，避免硬截"咔"声。"""
    n = int(ms / 1000.0 * RATE)
    if len(x) <= n:
        return x
    x = x[:n].copy()
    f = int(fade_ms / 1000.0 * RATE)
    x[-f:] *= np.linspace(1.0, 0.0, f)
    return x


def match_rms(x: np.ndarray, target: float, ceiling: float = 0.92) -> np.ndarray:
    r = float(np.sqrt(np.mean(x ** 2))) or 1e-9
    g = target / r
    top = float(np.max(np.abs(x))) * g
    if top <= ceiling:
        return (x * g).astype(np.float32)
    # 峰值先贴天花板；若 rms 还没到目标（洗牌这种又薄又尖的采样），用 tanh 软限幅提密度
    # （冲击类声音软削一点听不出来，总比把整声压到只有目标一半响度强）
    y = x * (ceiling / float(np.max(np.abs(x))))
    for _ in range(30):
        if float(np.sqrt(np.mean(y ** 2))) >= target * 0.98:
            break
        y = ceiling * np.tanh(y / ceiling * 1.3)
    return y.astype(np.float32)


def save(out: str, name: str, x: np.ndarray, rms: float) -> None:
    os.makedirs(out, exist_ok=True)
    y = match_rms(x, rms)
    path = os.path.join(out, name + ".wav")
    sf.write(path, y, RATE, subtype="PCM_16")
    print(f"{name:22s} {len(y) / RATE:5.2f}s  rms={float(np.sqrt(np.mean(y ** 2))):.3f} peak={float(np.max(np.abs(y))):.2f}")


## (文件名, 源id, 剪到 ms, 目标 rms[, 起点 ms])
RECIPES = [
    # —— 砸猪：存钱罐（陶瓷猪）碎裂全部用 759 锤击玻璃（用户指定）——
    ("break_ceramic_1", 759, 420, 0.130, 0),   # 短促一击
    ("break_ceramic_2", 759, 560, 0.130, 0),
    ("break_ceramic_3", 759, 900, 0.130, 0),   # 带完整碎渣余韵
    ("break_ceramic_4", 759, 620, 0.130, 0),   # 标准长度
    # —— 解锁猪种：木纹猪碎成木板（3141 木板散落 + 2182 重击木头）——
    ("break_wood_1", 3141, 460, 0.150, 20),
    ("break_wood_2", 3141, 600, 0.150, 20),
    ("break_wood_3", 3141, 740, 0.150, 20),
    ("break_wood_4", 2182, 420, 0.150),     # 重击木头
    # —— 解锁猪种：波点猪瓷片炸开（3208 Breaking apart）——
    ("break_dots_1", 3208, 420, 0.120, 90),
    ("break_dots_2", 3208, 560, 0.120, 90),
    ("break_dots_3", 3208, 700, 0.120, 90),
    ("break_dots_4", 3208, 640, 0.120, 250),  # 碎渣后半段：更碎的细响，区分第 4 变体
    # 2945 折木枝太"尖"（峰值到头 rms 只有 0.05），配平后还是比同伴轻一半，弃用
    ("break_metal_4", 833, 500, 0.170),     # 金属锤击（原采样很轻，配平拉起来）
    # —— 敲击声（猪没碎只掉血时的那一声 crack）：用户指定的两条 ——
    ("hit_1", 2333, 400, 0.095),            # 2333 Western guitar drum single 西部木鼓单敲
    ("hit_2", 2761, 320, 0.095),            # 2761 Sword pierces armor 利刃穿甲
    # —— 挥空：用户指定的 2792 极速剑风（约 80ms 一声短促破空）——
    ("miss_1", 2792, 200, 0.100),
    # —— 金币 ——
    ("coin_hit_3", 1993, 520, 0.085),       # 硬币叮当
    ("coin_roll_3", 1939, 1000, 0.050),     # 满把硬币摩挲
    ("flip_1", 3183, 950, 0.090),           # 抛币翻转：空气 + 金属轻响
    ("heads_1", 1992, 1200, 0.110),         # 正面：用户指定的 1992 金币中奖提示
    # —— 输赢 ——
    ("win_1", 2039, 1600, 0.120),           # 摆脱破产：成功提示
    ("win_2", 1999, 1800, 0.120),           # 获胜提示（原正面音，挪过来避免和 heads 撞音）
    # —— 卡片弹出：用户指定的 3175 薄金属牌堆洗牌，剪 5 段变体 ——
    ("card_1", 3175, 420, 0.075, 320),      # 整段洗牌
    ("card_2", 3175, 360, 0.075, 360),      # 去掉第一下轻响
    ("card_3", 3175, 300, 0.075, 420),      # 后半段渐密
    ("card_4", 3175, 200, 0.075, 520),      # 密集连响
    ("card_5", 3175, 130, 0.075, 600),      # 最后一声清脆落牌
    # —— 翻页 / 面板开合 ——
    ("page_1", 166, 700, 0.090),            # 快速小扫
    ("page_2", 175, 550, 0.090),            # 短扫
]


def build(src: str, out: str) -> None:
    for r in RECIPES:
        name, sid, ms, rms = r[:4]
        start = r[4] if len(r) > 4 else 0
        x = load(os.path.join(src, f"{sid}.wav"))
        x = x[int(start / 1000.0 * RATE):]
        save(out, name, cut(trim(x), ms), rms)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    build(a.src, a.out)
