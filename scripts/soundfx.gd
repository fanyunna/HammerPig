extends Node

## 程序化音效：项目里只有 assets/hit.wav 一个素材，其余声音全部在这里现合成 buffer（AudioStreamWav）。
## 为什么这么做：这个项目的风格就是"能用代码生成的就别放素材"（看 desk3d.gd 的绒面贴图），
## 音效同理 —— 不用去找音频资源，改参数就能调手感。

## 两个合成原语：
##   tone  —— 扫频振荡器（正弦/三角/方波）+ 指数衰减包络：彭、叮、金属脆响、下行失败音
##   noise —— 白噪声过一阶低通 + 指数衰减：风、碎裂、纸张、摩擦
## 用法：Sound.play("pop")；单个音想变调就 Sound.play("cash", 1.2)。

const RATE := 44100
## 采样音（Kenney CC0，tools/blend_audio.py 离线叠好低频/余振）。
## 一个名字给多个变体：每次随机取一条，比单纯调音高更不容易听出"同一段录音"。
const SAMPLES := {
    "break_ceramic": ["break_ceramic_1", "break_ceramic_2", "break_ceramic_3", "break_ceramic_4"],
    "break_wood": ["break_wood_1", "break_wood_2", "break_wood_3", "break_wood_4"],
    "break_dots": ["break_dots_1", "break_dots_2", "break_dots_3", "break_dots_4"],
    "break_metal": ["break_metal_1", "break_metal_2", "break_metal_3", "break_metal_4"],
    "coin_land": ["coin_land_1", "coin_land_2"],
    "coin_hit": ["coin_hit_1", "coin_hit_2", "coin_hit_3"],
    "card": ["card_1", "card_2", "card_3", "card_4", "card_5"],
    "bet": ["bet_1", "bet_2"],
    "cash": ["cash_1", "cash_2"],
    "stamp": ["stamp_1", "stamp_2"],
    "click": ["click_1", "click_2"],
    "coin_roll": ["coin_roll_1", "coin_roll_2", "coin_roll_3"],
    # 敲击声（crack）：用户提供的三段敲击采样（敲击音效 6/7/8），随机变体
    "crack": ["hit_1", "hit_2", "hit_3"],
    # Mixkit 成品音效（tools/blend_mixkit.py 剪接配平）
    "miss": ["miss_1"],       # 挥空：真风声替代合成噪声
    "flip": ["flip_1"],       # 抛币翻转：空气 + 金属轻响
    "heads": ["heads_1"],     # 正面：金币中奖
    "win": ["win_1", "win_2"],
    "page": ["page_1", "page_2"], # 翻页 / 面板开合
}
const SAMPLE_DIR := "res://assets/audio/"
const LIST := {
    "card_select": 0.32,
    "swing": 0.22,
    "ceramic": 0.28,
    "deny": 0.22,
    "deposit": 0.42,
    "miss": 0.16,       # 挥空：一道风
    "pop": 0.34,        # 猪碎：闷响 + 碎裂
    "cash": 0.16,       # 进账：一声清脆的"叮"
    "coin_roll": 0.42,  # 硬币滚过桌面：持续的摩擦声
    "coin_land": 0.30,  # 停稳：金属余韵
    "flip": 0.34,       # 抛起来：呼的一声上行
    "heads": 0.55,      # 正面：上扬
    "tails": 0.70,      # 反面：下坠
    "stamp": 0.24,      # 盖章 / 账单砸下来
    "fail": 0.60,       # 考核失败：下行 + 噪声
    "lose": 1.10,       # 破产：长下坠
    "win": 0.90,        # 摆脱破产：三音上行
    "crit": 0.50,       # 狂热连击：更尖更亮的上行琶音
    "card": 0.26,       # 翻牌：纸张
    "click": 0.06,      # UI 点击：极轻的一声
    "sub": 0.55,        # 低频冲击：破猪砸出的咚，让画面跟着震
    "round_end": 0.80,  # 一轮结束：下行收尾
    "break_ceramic": 0.34, # 粉猪：陶片炸开（原 pop）
    "break_wood": 0.30,    # 木纹猪：闷、没有金属尾巴
    "break_dots": 0.36,    # 波点瓷：更薄更尖，瓷片飞出去的声音
    "break_metal": 0.44,   # 金猪：金属余振，一听就是大钱
}

var muted := false

## 同一帧里连着触发同一个音（一次爆 5 枚币都想"叮"）会叠成爆音：
## 8ms 内同名音只放第一声，后面的丢掉 —— 一帧 16.7ms，等于"同帧去重"。
const DEDUPE_USEC := 8000
## 破猪按材质分音：粉猪陶、木纹猪木、波点瓷、金猪金属
const BREAK_FOR := {
    "wood": "break_wood",
    "dots": "break_dots",
    "gold": "break_metal",
    "mini": "break_ceramic",
}

var ambience_on := false
var music_on := true
var _amb: AudioStreamPlayer
var _music: AudioStreamPlayer
var _last_usec := {}

var _players: Array = []
var _next := 0
var _cache := {}


func _ready() -> void:
    for i in range(16): # 轮转使用：连打时前一个音不会被后一个掐断（16 个够连击 + 底噪叠加）
        var p := AudioStreamPlayer.new()
        p.volume_db = 0.0
        add_child(p)
        _players.append(p)
    # 预热：把全部音效 buffer 先合成进 _cache，消除第一次敲击时现场合成的卡顿。
    # 不预热的话，玩家第一次打到某只猪、第一次弹卡时都会因为现场合成卡一下，显得"木讷"。
    for name in LIST:
        _make(name)
    for variant in SAMPLES: # 采样变体全部读盘一次，第一次爆币不会卡
        for pick in SAMPLES[variant]:
            var file := SAMPLE_DIR + String(pick) + ".wav"
            _cache[file] = load(file)
    _make("crack") # 素材音效也提前 load，别等第一次敲击再读盘
    _make_ambience() # 6 秒底噪要算 28 万个采样，留到第一帧现场算会卡一下
    _install_limiter() # 连击 + BGM + 底噪叠起来会顶穿 0dB，压一道天花板
    start_music() # BGM 直接循环起来：整局最明显的"屋子有声音"就是它


## Master 总线挂硬限幅：没有它，一次爆 5 枚币（cash×5 + 碎裂 + BGM）会削平波峰，
## 听起来是"滋啦"的破音，而不是更响。天花板留 -1dB，峰值交给它兜住。
func _install_limiter() -> void:
    var bus := AudioServer.get_bus_index("Master")
    for i in range(AudioServer.get_bus_effect_count(bus)):
        if AudioServer.get_bus_effect(bus, i) is AudioEffectHardLimiter:
            return
    var lim := AudioEffectHardLimiter.new()
    lim.ceiling_db = -1.0
    lim.pre_gain_db = 0.0
    lim.release = 0.12
    AudioServer.add_bus_effect(bus, lim)


func play(name: String, pitch := 1.0, gain := 1.0, dedupe := true) -> void:
    if muted or _players.is_empty() or gain <= 0.0:
        return
    var now := Time.get_ticks_usec()
    if dedupe and now - int(_last_usec.get(name, -100000)) < DEDUPE_USEC:
        return
    _last_usec[name] = now
    var stream: AudioStream = _make(name)
    if stream == null:
        return
    var p: AudioStreamPlayer = _players[_next]
    _next = (_next + 1) % _players.size()
    p.stream = stream
    # ±4% 音高抖动：连击时同一声音块反复触发，不抖会听成机关枪
    p.pitch_scale = pitch * randf_range(0.96, 1.04)
    p.volume_db = linear_to_db(gain)
    p.play()


## 破猪按材质选音：粉猪陶片、木纹猪木屑、波点瓷片、金猪金属余振
## 碎裂声不走去重：连锁爆破一帧碎 3 只同材质猪时，每只都要响（音高抖动区分），不能被 8ms 去重吞掉
func play_break(kind: String, pitch := 1.0, gain := 1.0) -> void:
    play(String(BREAK_FOR.get(kind, "break_ceramic")), pitch, gain, false)


## 房间底噪：电流嗡声 + 低频空气声，停电时掐掉（由 main 按 blackout_fade 调）
func set_ambience(on: bool) -> void:
    if on == ambience_on:
        return
    ambience_on = on
    if muted:
        return
    if _amb == null:
        _amb = AudioStreamPlayer.new()
        _amb.stream = _make_ambience()
        _amb.volume_db = -22.0
        add_child(_amb)
    if on:
        _amb.play()
    else:
        _amb.stop()


## 房间 BGM：16 秒循环（Am–F–C–G，60 BPM，tools/make_bgm.py 生成）。
## 音量压得很低，只当"这屋子还没安静下来"的底，不抢敲猪的音效。
func start_music() -> void:
    if _music != null:
        return
    var stream: AudioStreamWAV = load("res://assets/audio/bgm_loop.wav")
    if stream == null:
        return
    stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    stream.loop_begin = 0
    stream.loop_end = int(stream.get_length() * stream.mix_rate)
    _music = AudioStreamPlayer.new()
    _music.stream = stream
    _music.volume_db = -18.0
    add_child(_music)
    if music_on and not muted:
        _music.play()


func set_music(on: bool) -> bool:
    music_on = on
    if _music != null:
        if on and not muted:
            _music.play()
        else:
            _music.stop()
    return music_on


func toggle() -> bool:
    muted = not muted
    if muted:
        for p in _players: # 静音要立刻生效，正在响的音也停掉
            (p as AudioStreamPlayer).stop()
        if _amb != null:
            _amb.stop()
        if _music != null:
            _music.stop()
    else:
        if ambience_on and _amb != null:
            _amb.play() # 恢复时底噪跟着回来，不然静音一次整局就静了
        if music_on and _music != null:
            _music.play()
    return muted


func _make(name: String) -> AudioStream:
    if SAMPLES.has(name):
        var paths: Array = SAMPLES[name]
        var pick: String = String(paths[randi() % paths.size()])
        var file := SAMPLE_DIR + pick + ".wav"
        if not _cache.has(file):
            _cache[file] = load(file)
        if _cache[file] != null:
            return _cache[file]
        # 采样没导入成功就退回程序化配方，别变成静音
    if _cache.has(name):
        return _cache[name]
    if not LIST.has(name):
        push_warning("Sound: 没有这个音效 " + name)
        return null
    var buf := PackedFloat32Array()
    buf.resize(int(float(LIST[name]) * RATE))
    buf.fill(0.0)
    _build(name, buf)
    var stream := _wav(buf)
    _cache[name] = stream
    return stream


## —— 合成原语 ——

func _tone(buf: PackedFloat32Array, f0: float, f1: float, dur: float, wave: int, amp: float, decay: float, delay := 0.0) -> void:
    var n := int(dur * RATE)
    var start := int(delay * RATE)
    var ph := 0.0 # 累加相位才是真正的扫频：用 t*f 会在变频时产生相位跳变
    for i in range(n):
        if start + i >= buf.size():
            break
        var p := float(i) / float(n)
        ph += lerpf(f0, f1, p) / RATE
        var v: float
        match wave:
            0: v = sin(ph * TAU)
            1: v = 4.0 * absf(ph - floorf(ph + 0.5)) - 1.0 # 三角
            _: v = 1.0 if (ph - floorf(ph)) < 0.5 else -1.0 # 方波
        buf[start + i] += v * amp * exp(-decay * p)


## cutoff 越小越闷（可听 nyquist）：0.5 是沙沙的风声，0.05 是低沉的轰
func _noise(buf: PackedFloat32Array, dur: float, cutoff: float, amp: float, decay: float, delay := 0.0) -> void:
    var n := int(dur * RATE)
    var start := int(delay * RATE)
    var lp := 0.0
    for i in range(n):
        if start + i >= buf.size():
            break
        lp += ((randf() * 2.0 - 1.0) - lp) * cutoff
        buf[start + i] += lp * amp * exp(-decay * float(i) / float(n))


func _wav(buf: PackedFloat32Array, target := 0.95) -> AudioStreamWAV: # 注意类名是全大写 WAV（Godot 4 的老写法 AudioStreamSample 已废弃）
    var peak := 0.0
    for v in buf:
        peak = maxf(peak, absf(v))
    var g: float = target / peak if peak > 0.001 else 1.0 # 归一化，多个音叠加时不会爆
    var bytes := PackedByteArray()
    bytes.resize(buf.size() * 2)
    for i in range(buf.size()):
        bytes.encode_s16(i * 2, int(clampf(buf[i] * g, -1.0, 1.0) * 32767.0))
    var s := AudioStreamWAV.new()
    s.format = AudioStreamWAV.FORMAT_16_BITS
    s.mix_rate = RATE
    s.data = bytes
    return s


## 房间底噪：50Hz 电流声 + 100Hz 一点谐波 + 压得很低的空气噪声，6 秒无缝循环。
## 这一段在游戏里是"房间还通着电"的证明：停电时 main 会调 set_ambience(false) 把它掐掉。
func _make_ambience() -> AudioStream:
    if _cache.has("__amb"):
        return _cache["__amb"]
    var loop_dur := 6.0
    var fade := 0.4
    var total := int((loop_dur + fade) * RATE)
    var buf := PackedFloat32Array()
    buf.resize(total)
    buf.fill(0.0)
    var n_loop := int(loop_dur * RATE)
    # 交流电嗡声：50Hz 为主 + 100/150Hz 弱谐波，0.7Hz 的缓慢起伏（像老房子电压不稳）
    for i in range(total):
        var t := float(i) / float(RATE)
        var am := 1.0 - 0.18 * (0.5 + 0.5 * sin(t * TAU * 0.7))
        buf[i] += sin(t * TAU * 50.0) * 0.16 * am
        buf[i] += sin(t * TAU * 100.0) * 0.05 * am
        buf[i] += sin(t * TAU * 150.0) * 0.02 * am
    # 空气声：两级低通压出"闷"的房间底，不能有高频嘶声
    var lp1 := 0.0
    var lp2 := 0.0
    for i in range(total):
        var x := randf() * 2.0 - 1.0
        lp1 += (x - lp1) * 0.02
        lp2 += (lp1 - lp2) * 0.02
        buf[i] += lp2 * 2.4
    # 接缝：把尾巴 0.4 秒等功率叠回开头，循环回跳时不会"咔"一下
    var n_fade := int(fade * RATE)
    for i in range(n_fade):
        var k := float(i) / float(n_fade)
        buf[i] = buf[i] * k + buf[n_loop + i] * (1.0 - k)
    var cut := PackedFloat32Array()
    cut.resize(n_loop)
    for i in range(n_loop):
        cut[i] = buf[i]
    var s := _wav(cut, 0.55)
    s.loop_mode = AudioStreamWAV.LOOP_FORWARD
    s.loop_begin = 0
    s.loop_end = n_loop
    _cache["__amb"] = s
    return s


## —— 每个音效的配方 ——
## 手感规律：撞击类用"低频 tone 下行 + 短 noise"（低频给体积感，噪声给"接触"的毛边）；
## 钱/金属类用"高频三角波 + 大 decay"（没有谐波，听感才干净）。

func _build(name: String, buf: PackedFloat32Array) -> void:
    match name:
        "card_select":
            _noise(buf, 0.08, 0.48, 0.22, 9.0)
            _tone(buf, 660.0, 660.0, 0.14, 1, 0.32, 5.0, 0.02)
            _tone(buf, 990.0, 990.0, 0.18, 0, 0.28, 5.0, 0.12)
        "swing": # 锤子划过空气，先轻后重
            _noise(buf, 0.19, 0.48, 0.5, 2.0)
            _tone(buf, 420.0, 130.0, 0.17, 0, 0.12, 3.0)
        "ceramic": # 陶罐裂片的短促脆响
            _noise(buf, 0.12, 0.65, 0.4, 10.0)
            for i in range(4):
                _tone(buf, 1800.0 + i * 420.0, 950.0 + i * 250.0, 0.055, 0, 0.15, 9.0, float(i) * 0.022)
        "deny": # 无法支付或操作时的低音提示
            _tone(buf, 330.0, 245.0, 0.18, 1, 0.4, 5.0)
        "deposit": # 金币依次入库
            for i in range(4):
                _tone(buf, 1150.0 + i * 160.0, 850.0 + i * 160.0, 0.13, 0, 0.32, 7.0, float(i) * 0.07)
        "miss": # 挥空：什么都没打到的风声，要比命中轻得多
            _noise(buf, 0.14, 0.42, 0.5, 9.0)
            _tone(buf, 300.0, 120.0, 0.10, 1, 0.12, 7.0)
        "pop": # 猪碎：低频更厚、下行更狠的闷响 + 两层碎裂脆响
            _tone(buf, 210.0, 40.0, 0.28, 1, 0.9, 4.5) # 闷响下行一路拉到底
            _tone(buf, 95.0, 32.0, 0.26, 0, 0.32, 4.0) # 垫一层 sub：低频更厚
            _noise(buf, 0.22, 0.14, 0.55, 7.0) # 碎裂噪声 decay 放慢，碎得更久
            _tone(buf, 900.0, 420.0, 0.09, 0, 0.25, 12.0, 0.02) # 碎裂的那一点脆
            _tone(buf, 2600.0, 1500.0, 0.06, 0, 0.16, 15.0, 0.015) # 更高频的瓷片脆响
        "break_ceramic": # 粉猪：陶片炸开，就是原来 pop 的手感
            _tone(buf, 210.0, 40.0, 0.28, 1, 0.9, 4.5)
            _tone(buf, 95.0, 32.0, 0.26, 0, 0.32, 4.0)
            _noise(buf, 0.22, 0.14, 0.55, 7.0)
            _tone(buf, 900.0, 420.0, 0.09, 0, 0.25, 12.0, 0.02)
            _tone(buf, 2600.0, 1500.0, 0.06, 0, 0.16, 15.0, 0.015)
        "break_wood": # 木纹猪：闷，只有短促的木质"喀"，不给金属尾巴
            _tone(buf, 150.0, 46.0, 0.24, 1, 0.85, 6.0)
            _tone(buf, 300.0, 120.0, 0.07, 1, 0.3, 16.0, 0.005)
            _noise(buf, 0.18, 0.09, 0.5, 8.0)
        "break_dots": # 波点瓷：更薄，碎片的脆响比粉猪更高一档
            _tone(buf, 240.0, 60.0, 0.24, 1, 0.6, 5.5)
            _noise(buf, 0.20, 0.16, 0.5, 8.0)
            _tone(buf, 1500.0, 800.0, 0.06, 0, 0.28, 18.0, 0.01)
            _tone(buf, 3200.0, 2100.0, 0.05, 0, 0.12, 20.0, 0.02)
        "break_metal": # 金猪：闷响之后必须留金属余振，一听就知道是大钱
            _tone(buf, 300.0, 80.0, 0.26, 1, 0.8, 5.0)
            _noise(buf, 0.18, 0.12, 0.4, 8.0)
            _tone(buf, 1850.0, 1500.0, 0.30, 0, 0.35, 10.0, 0.01)
            _tone(buf, 2760.0, 2300.0, 0.22, 0, 0.16, 13.0, 0.02)
        "cash": # 进账：三角波的高音"叮"，干净才像钱
            _tone(buf, 940.0, 1450.0, 0.13, 1, 0.5, 6.0)
            _tone(buf, 1880.0, 2900.0, 0.10, 0, 0.14, 9.0)
            _tone(buf, 3760.0, 5600.0, 0.08, 0, 0.07, 10.0, 0.01) # 八度泛音："叮"更亮
        "coin_roll": # 滚：持续摩擦 + 一点点金属颤动
            _noise(buf, 0.40, 0.30, 0.34, 2.6)
            for i in range(7):
                _tone(buf, 1500.0 + randf() * 900.0, 900.0, 0.06, 0, 0.1, 14.0, 0.03 + float(i) * 0.055)
        "coin_land": # 停稳：金属余韵长，所以 decay 给小值
            _tone(buf, 2600.0, 1500.0, 0.26, 0, 0.42, 13.0)
            _tone(buf, 1200.0, 900.0, 0.20, 1, 0.2, 16.0, 0.01)
            _noise(buf, 0.05, 0.5, 0.2, 25.0)
        "flip": # 抛起来：呼的一声上行
            _tone(buf, 520.0, 1900.0, 0.30, 1, 0.42, 5.0)
            _noise(buf, 0.16, 0.35, 0.22, 8.0)
        "heads": # 正面：上扬，多一层高八度才显得"赚了"
            _tone(buf, 784.0, 1046.0, 0.30, 1, 0.45, 3.0)
            _tone(buf, 1568.0, 2093.0, 0.26, 0, 0.16, 4.0, 0.02)
            _tone(buf, 523.0, 784.0, 0.34, 1, 0.3, 2.6, 0.14)
        "tails": # 反面：下坠到底，最后加一层低沉的轰（钱没了）
            _tone(buf, 320.0, 88.0, 0.62, 1, 0.5, 2.4)
            _noise(buf, 0.30, 0.06, 0.4, 3.0, 0.10)
        "stamp": # 盖章：一记实心闷击
            _tone(buf, 150.0, 52.0, 0.20, 2, 0.8, 8.0)
            _noise(buf, 0.11, 0.09, 0.5, 11.0)
        "fail": # 考核失败：下行 + 一口气叹出去的噪声
            _tone(buf, 260.0, 90.0, 0.46, 1, 0.5, 3.0)
            _noise(buf, 0.30, 0.12, 0.28, 4.0, 0.06)
        "lose": # 破产：最长的下坠，最后落在噪声里
            _tone(buf, 180.0, 38.0, 1.00, 1, 0.55, 1.8)
            _tone(buf, 90.0, 30.0, 0.90, 2, 0.22, 2.2, 0.06)
            _noise(buf, 0.55, 0.05, 0.3, 2.4, 0.14)
        "win": # 摆脱破产：三音上行
            _tone(buf, 523.0, 523.0, 0.20, 1, 0.4, 4.0, 0.00)
            _tone(buf, 659.0, 659.0, 0.20, 1, 0.4, 4.0, 0.16)
            _tone(buf, 784.0, 784.0, 0.34, 1, 0.45, 3.0, 0.32)
            _tone(buf, 1568.0, 1568.0, 0.30, 0, 0.12, 4.0, 0.32)
        "crit": # 狂热连击：上行三音琶音（G6/C7/E7）+ 高频 sparkle
            _tone(buf, 1568.0, 1568.0, 0.14, 1, 0.4, 4.0, 0.00)
            _tone(buf, 2093.0, 2093.0, 0.14, 1, 0.4, 4.0, 0.11)
            _tone(buf, 2637.0, 2637.0, 0.22, 1, 0.45, 3.2, 0.22)
            _tone(buf, 5274.0, 5274.0, 0.18, 0, 0.1, 5.0, 0.22) # sparkle：再高一个八度的泛音
            _noise(buf, 0.10, 0.6, 0.1, 10.0, 0.24) # 一点高频嘶声当火花
        "card": # 翻牌：纸张摩擦，两下
            _noise(buf, 0.13, 0.55, 0.5, 9.0, 0.00)
            _noise(buf, 0.10, 0.45, 0.36, 11.0, 0.11)
        "click": # UI：短到几乎只是一个"搭"
            _tone(buf, 1500.0, 1150.0, 0.05, 1, 0.28, 20.0)
        "sub": # 低频冲击：52Hz 坠到 28Hz 的咚，配合破猪画面震动
            _tone(buf, 52.0, 28.0, 0.50, 0, 0.9, 3.5)
            _tone(buf, 104.0, 56.0, 0.30, 1, 0.35, 4.5)
            _noise(buf, 0.18, 0.05, 0.4, 5.0, 0.0)
        "round_end": # 一轮结束：下行收尾，给这局一个落点
            _tone(buf, 392.0, 196.0, 0.6, 1, 0.4, 2.5)
            _tone(buf, 196.0, 98.0, 0.5, 1, 0.3, 2.0, 0.3)
