extends Node

## 挂在场景里抓 Master 总线的实际输出，按时间轴点播游戏自己的音效，
## 录成 wav —— 听到的就是玩家在游戏里听到的（含 BGM、底噪、总线混音）。

var cap: AudioEffectCapture
var chunks: Array = []
var t := 0.0
var dur := 20.0
var done := false
var idx := 0
var timeline: Array = []


func _ready() -> void:
	var bus := AudioServer.get_bus_index("Master")
	cap = AudioEffectCapture.new()
	cap.buffer_length = 3.0
	AudioServer.add_bus_effect(bus, cap)
	# 与真实对局一致的节奏
	timeline = [
		[0.5, "page", 1.0, 1.0],      # 摊开账本（新：翻页）
		[1.1, "click", 1.0, 1.0],
		[1.6, "bet", 1.0, 1.0],
		[2.1, "card", 1.0, 1.0],
		[2.8, "miss", 1.0, 1.0],      # 挥空（新：真风声）
		[3.6, "break:wood", 1.0, 1.0],
		[3.7, "cash", 1.0, 1.0],
		[4.8, "break:dots", 1.0, 1.0],
		[4.9, "cash", 1.0, 1.0],
		[6.0, "break:gold", 1.0, 1.0],
		[6.05, "coin_land", 1.35, 0.9],
		[6.1, "coin_hit", 1.25, 0.7], # 砸币（新变体：硬币叮当）
		[6.2, "cash", 1.0, 1.0],
		[8.0, "bet", 1.0, 1.0],
		[8.4, "coin_roll", 1.0, 1.0],
		[8.9, "flip", 1.0, 1.0],      # 抛币（新：空气+金属轻响）
		[9.7, "coin_land", 1.35, 0.9],
		[9.75, "coin_hit", 1.25, 0.7],
		[9.9, "heads", 1.0, 1.0],     # 正面（新：金币中奖）
		[12.0, "bet", 1.0, 1.0],
		[12.4, "flip", 1.0, 1.0],
		[13.2, "coin_land", 1.2, 0.9],
		[13.4, "tails", 1.0, 1.0],
		[15.2, "crit", 1.0, 1.0],
		[16.4, "stamp", 1.0, 1.0],
		[17.6, "page", 1.25, 0.7],    # 收起账本
		[18.2, "win", 1.0, 1.0],      # 摆脱破产（新：成功提示）
	]
	var snd = get_tree().root.get_node("Sound")
	snd.set_music(true)
	snd.set_ambience(true)


func _process(delta: float) -> void:
	if done:
		return
	t += delta
	var n := cap.get_frames_available()
	if n > 0:
		chunks.append(cap.get_buffer(n))
	var snd = get_tree().root.get_node("Sound")
	while idx < timeline.size() and t >= float(timeline[idx][0]):
		var e = timeline[idx]
		var nm: String = e[1]
		if nm.begins_with("break:"):
			snd.play_break(nm.substr(6), e[2], e[3])
		else:
			snd.play(nm, e[2], e[3])
		idx += 1
	if t >= dur:
		done = true
		_save()


func _save() -> void:
	AudioServer.remove_bus_effect(AudioServer.get_bus_index("Master"), 0)
	var pcm := PackedByteArray()
	# 抓取是从半路接进来的，第一个采样可能贴着波形中间 —— 头尾各 20ms 淡掉，别让文件自己"啪"一声
	var total := 0
	for c in chunks:
		total += (c as PackedVector2Array).size()
	var fade := int(0.02 * 44100)
	var idx := 0
	for c in chunks:
		var arr: PackedVector2Array = c
		for f in arr:
			var v := float(f.x)
			if idx < fade:
				v *= float(idx) / float(fade)
			if total - idx < fade:
				v *= float(total - idx) / float(fade)
			var s := int(clampf(v, -1.0, 1.0) * 32767.0)
			pcm.append(s & 0xFF)
			pcm.append((s >> 8) & 0xFF)
			idx += 1
	# 上面写的是单声道（取左声道），够试听
	var hdr := PackedByteArray()
	hdr.resize(44)
	hdr.encode_u32(0, 0x46464952)          # "RIFF"
	hdr.encode_u32(4, 36 + pcm.size())
	hdr.encode_u32(8, 0x45564157)          # "WAVE"
	hdr.encode_u32(12, 0x20746d66)         # "fmt "
	hdr.encode_u32(16, 16)
	hdr.encode_u16(20, 1)
	hdr.encode_u16(22, 1)
	hdr.encode_u32(24, 44100)
	hdr.encode_u32(28, 44100 * 2)
	hdr.encode_u16(32, 2)
	hdr.encode_u16(34, 16)
	hdr.encode_u32(36, 0x61746164)         # "data"
	hdr.encode_u32(40, pcm.size())
	var f := FileAccess.open("res://tmp_sfx_live.wav", FileAccess.WRITE)
	f.store_buffer(hdr)
	f.store_buffer(pcm)
	f.close()
	print("SAVED tmp_sfx_live.wav  %.2fs" % (pcm.size() / 2.0 / 44100.0))
	get_tree().quit(0)
