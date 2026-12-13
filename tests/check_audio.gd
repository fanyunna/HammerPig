## 音频自检：底噪是否成环、接缝有没有爆音、材质分音是否都建得出来
## 用法: godot --headless --path . --script res://tests/check_audio.gd
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var snd = root.get_node_or_null("Sound")
	if snd == null:
		print("FAIL: no Sound autoload")
		quit(1)
		return

	var names := ["break_ceramic", "break_wood", "break_dots", "break_metal", "coin_land", "coin_hit", "card", "bet"]
	for n in names:
		var ok := true
		var worst := 0.0
		for pick in snd.SAMPLES[n]:
			var path: String = snd.SAMPLE_DIR + String(pick) + ".wav"
			var st: AudioStream = load(path)
			if st == null:
				ok = false
				print("MISSING " + path)
			else:
				worst = st.get_length()
		print("%s ok=%s variants=%d last=%.2fs" % [n, ok, snd.SAMPLES[n].size(), worst])

	var amb: AudioStreamWAV = snd._make_ambience()
	print("amb loop_mode=%d begin=%d end=%d rate=%d len=%.2f" % [
		amb.loop_mode, amb.loop_begin, amb.loop_end, amb.mix_rate, amb.get_length()])
	var data := amb.data
	var n := data.size() / 2
	var peak := 0
	var sumsq := 0.0
	for i in range(n):
		var v := absi(data.decode_s16(i * 2))
		peak = maxi(peak, v)
		sumsq += float(v) * float(v)
	var rms := sqrt(sumsq / float(n)) / 32767.0
	print("amb peak=%.3f rms=%.3f" % [float(peak) / 32767.0, rms])
	# 接缝：末样本跳回首样本的落差，和整段平均逐样本落差相比，超过 6 倍就是"咔"
	var first := float(data.decode_s16(0))
	var last := float(data.decode_s16((n - 1) * 2))
	var seam := absf(first - last)
	var step := 0.0
	for i in range(1, n):
		step += absf(float(data.decode_s16(i * 2)) - float(data.decode_s16((i - 1) * 2)))
	step /= float(n - 1)
	print("amb seam=%.0f avg_step=%.0f ratio=%.1f" % [seam, step, seam / maxf(step, 1.0)])

	# 去重：同一帧连发两次，第二次应被丢掉
	snd._last_usec.clear()
	snd.play("cash")
	var first_us := int(snd._last_usec.get("cash", -1))
	snd.play("cash")
	var second_us := int(snd._last_usec.get("cash", -1))
	print("dedupe same-frame blocked=%s" % str(first_us == second_us))
	quit(0)
