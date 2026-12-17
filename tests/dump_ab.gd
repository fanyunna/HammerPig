## A/B 对比带：同一个动作，先旧合成音、再新采样音
## 用法: godot --headless --path . --script res://tests/dump_ab.gd
extends SceneTree

const RATE := 44100
const TOTAL := 12.2

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var snd = root.get_node("Sound")
	var buf := PackedFloat32Array()
	buf.resize(int(TOTAL * RATE))
	buf.fill(0.0)
	# 每个音一对：前一个走旧程序化配方，后一个走 assets/audio 的采样。对子间隔 1.5s。
	var names := ["break_ceramic", "break_wood", "break_metal", "card", "coin_land", "cash", "stamp", "click"]
	for i in range(names.size()):
		var name := String(names[i])
		var base := 0.2 + 1.5 * i
		_put(buf, _synth(snd, name), base, 0.9)
		_put(buf, _sample(snd, name), base + 0.7, 0.9)
	# 整条带子配平到 0.92 峰：不然"旧"那一半自己就顶到 1.0 削平了，对比不公平
	var peak := 0.0
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := 0.92 / (peak if peak > 0.0001 else 1.0)
	for i in range(buf.size()):
		buf[i] *= g
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in range(buf.size()):
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	out.save_to_wav("res://tmp_sfx_ab.wav")
	print("SAVED tmp_sfx_ab.wav")
	quit(0)

## 旧做法：现场跑 _build 的配方
func _synth(snd, name: String) -> PackedFloat32Array:
	var dur: float = float(snd.LIST[name])
	var b := PackedFloat32Array()
	b.resize(int(dur * RATE))
	b.fill(0.0)
	snd._build(name, b)
	return b

## 新做法：读离线混好的采样
func _sample(snd, name: String) -> PackedFloat32Array:
	var paths: Array = snd.SAMPLES[name]
	var st: AudioStreamWAV = load(snd.SAMPLE_DIR + String(paths[0]) + ".wav")
	var b := PackedFloat32Array()
	b.resize(st.data.size() / 2)
	for i in range(b.size()):
		b[i] = float(st.data.decode_s16(i * 2)) / 32768.0
	return b

func _put(buf: PackedFloat32Array, src: PackedFloat32Array, at: float, gain: float) -> void:
	var start := int(at * RATE)
	for i in range(src.size()):
		var j := start + i
		if j >= buf.size():
			break
		buf[j] += src[i] * gain
