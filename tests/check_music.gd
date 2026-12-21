## 诊断：BGM 到底有没有挂上、是不是 16 秒无缝循环
## 用法: godot --headless --path . --script res://tests/check_music.gd
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var snd = root.get_node("Sound")
	var m: AudioStreamPlayer = snd._music
	if m == null:
		print("MUSIC null  <-- 没起来")
		quit(1)
		return
	var st: AudioStreamWAV = m.stream
	print("path      = ", st.resource_path)
	print("length    = %.3f s" % st.get_length())
	print("loop_mode = ", st.loop_mode, " (1=forward)")
	print("loop_begin= ", st.loop_begin, " loop_end= ", st.loop_end)
	print("mix_rate  = ", st.mix_rate, " stereo= ", st.stereo)
	print("playing   = ", m.playing)
	print("volume_db = ", m.volume_db)
	print("music_on  = ", snd.music_on)
	# 接缝自检：末尾与开头差多少（归一化），听感上不该有"咔"
	var d: PackedByteArray = st.data
	var frames := d.size() / 2
	var head := d.decode_s16(0)
	var tail := d.decode_s16((frames - 1) * 2)
	print("seam jump = %d / 32767  (越小越平滑)" % absi(head - tail))
	snd.set_music(false)
	print("after off playing = ", m.playing)
	quit(0)
