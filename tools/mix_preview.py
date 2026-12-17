"""把 BGM + 21 个采样音效按游戏里的真实音量关系拼成一段"对局实况带"。

为什么要这个：单独听音效文件听不出"接进游戏以后是什么样"，
BGM 一垫上去音量平衡对不对才是玩家真正的听感。
用法: python tools/mix_preview.py --out tmp_sfx_mix.wav
"""
import argparse
import os

import numpy as np
import soundfile as sf

RATE = 44100
DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
BGM_DB = -21.0  # 和 soundfx.gd 里 _music.volume_db 一致


def load(name):
    x, sr = sf.read(os.path.join(DIR, name + ".wav"), dtype="float32")
    if x.ndim > 1:
        x = x.mean(axis=1)
    if sr != RATE:
        idx = np.linspace(0, len(x) - 1, int(len(x) * RATE / sr))
        x = np.interp(idx, np.arange(len(x)), x).astype(np.float32)
    return x


def db(g):
    return 10 ** (g / 20.0)


def place(buf, x, at, gain_db=0.0, pitch=1.0):
    """把一条音效贴到 buf 的 at 秒处。pitch 用简单重采样模拟（游戏里是 pitch_scale）。"""
    if abs(pitch - 1.0) > 0.01:
        n = max(1, int(len(x) / pitch))
        x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype(np.float32)
    s = int(at * RATE)
    e = min(len(buf), s + len(x))
    if e <= s:
        return
    buf[s:e] += x[: e - s] * db(gain_db)


def build(length=22.0):
    n = int(length * RATE)
    out = np.zeros(n, dtype=np.float32)
    # 1) BGM 铺满全段（无缝循环，尾巴接回开头）
    bgm = load("bgm_loop") * db(BGM_DB)
    reps = int(np.ceil(n / len(bgm)))
    out += np.tile(bgm, reps)[:n]
    # 2) 一条典型节奏：选卡下注 → 三下砸猪（不同材质）→ 破猪 → 进账 → 赌局翻币
    place(out, load("click"), 0.6, -26)
    place(out, load("bet_1"), 1.0, -12)
    place(out, load("card_1"), 1.5, -14)
    # 木猪
    place(out, load("miss"), 2.3, -20)
    place(out, load("break_wood_2"), 3.0, -4)
    place(out, load("cash"), 3.1, -18)
    # 瓷猪
    place(out, load("break_ceramic_1"), 4.2, -5)
    place(out, load("cash"), 4.3, -18)
    # 金猪（重）
    place(out, load("break_metal_1"), 5.4, -2)
    place(out, load("coin_land_1"), 5.5, -10)
    place(out, load("cash"), 5.6, -18)
    # 赌局：翻币 → 落桌 → 正面 / 反面
    place(out, load("flip" if os.path.exists(os.path.join(DIR, "flip.wav")) else "coin_roll"), 7.6, -12)
    place(out, load("coin_land_1"), 8.9, -9)
    place(out, load("coin_hit_1"), 8.95, -8)
    place(out, load("heads" if os.path.exists(os.path.join(DIR, "heads.wav")) else "cash"), 9.1, -16)
    # 第二局反面
    place(out, load("bet_2"), 11.2, -12)
    place(out, load("flip" if os.path.exists(os.path.join(DIR, "flip.wav")) else "coin_roll"), 11.8, -12)
    place(out, load("coin_land_2"), 13.0, -9)
    place(out, load("tails" if os.path.exists(os.path.join(DIR, "tails.wav")) else "lose"), 13.2, -14)
    # 连击 + 账单盖章
    place(out, load("crit" if os.path.exists(os.path.join(DIR, "crit.wav")) else "cash"), 15.0, -8)
    place(out, load("stamp" if os.path.exists(os.path.join(DIR, "stamp.wav")) else "card_2"), 16.2, -10)
    place(out, load("round_end" if os.path.exists(os.path.join(DIR, "round_end.wav")) else "card_3"), 18.0, -8)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--seconds", type=float, default=21.0)
    a = ap.parse_args()
    x = build(a.seconds)
    peak = float(np.max(np.abs(x))) or 1.0
    if peak > 0.94:
        x = x / peak * 0.94
    sf.write(a.out, x, RATE, subtype="PCM_16")
    print(f"mix {len(x) / RATE:.2f}s  {os.path.getsize(a.out) // 1024}KB  peak={float(np.max(np.abs(x))):.3f}")
