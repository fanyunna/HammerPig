## 诊断：运行时到底播的是采样 wav 还是程序化合成
## 用法: godot --headless --path . --script res://tests/check_who.gd
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var snd = root.get_node("Sound")
	for n in ["break_wood", "break_metal", "card", "bet", "coin_land", "coin_hit"]:
		var st: AudioStream = snd._make(n)
		var path := ""
		var length := -1.0
		if st != null:
			path = st.resource_path
			length = st.get_length()
		print("%-14s path=%-42s len=%.2f" % [n, path if path != "" else "<合成>", length])
	# 直接播一次，看播放器上挂的是什么
	snd.play("break_metal")
	for p in snd._players:
		if p.playing:
			print("playing: ", p.stream.resource_path, " pitch=", p.pitch_scale)
			break
	quit(0)
