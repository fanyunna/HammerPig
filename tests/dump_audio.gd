## 把新做的音效拼成一条试听带：底噪打底，再依次过一遍破猪四种材质 + 钱/赌局音
## 用法: godot --headless --path . --script res://tests/dump_audio.gd
extends SceneTree

const RATE := 44100
const TOTAL := 11.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var snd = root.get_node("Sound")
	var buf := PackedFloat32Array()
	buf.resize(int(TOTAL * RATE))
	buf.fill(0.0)
	# 底噪（6 秒循环，铺满整段，压到 -17dB 的同一水平）
	var amb: AudioStreamWAV = snd._make_ambience()
	_mix(buf, amb.data, 0.0, db_to_linear(-17.0), 0.0, TOTAL)
	# 破猪四种材质，各隔 0.9 秒；同一段里听材质差别
	var beats := [
		["break_ceramic", 1.0], ["break_wood", 1.9], ["break_dots", 2.8], ["break_metal", 3.7],
		["coin_hit", 4.6], ["coin_land", 5.1], ["card", 5.6], ["bet", 6.1],
		["cash", 6.6], ["flip", 7.2], ["heads", 7.8], ["tails", 8.6], ["stamp", 9.4],
	]
	for b in beats:
		var st: AudioStreamWAV = snd._make(String(b[0]))
		_mix(buf, st.data, float(b[1]), 0.9, 0.0, TOTAL)
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in range(buf.size()):
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	out.save_to_wav("res://tmp_sfx_preview.wav")
	print("SAVED tmp_sfx_preview.wav")
	quit(0)

## 把 src 的 int16 数据按 gain 叠进 buf 的 at 秒处
func _mix(buf: PackedFloat32Array, src: PackedByteArray, at: float, gain: float, _a: float, _b: float) -> void:
	var start := int(at * RATE)
	var n := src.size() / 2
	for i in range(n):
		var j := start + i
		if j >= buf.size():
			break
		buf[j] += float(src.decode_s16(i * 2)) / 32768.0 * gain
