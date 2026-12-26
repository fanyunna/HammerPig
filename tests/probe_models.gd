extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func print_aabb(name: String, node: Node3D) -> void:
	var box := AABB()
	var first := true
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		var inst := vi as VisualInstance3D
		if inst == null:
			continue
		var b: AABB = inst.global_transform * inst.get_aabb()
		box = b if first else box.merge(b)
		first = false
	print(name, " size=", box.size, " pos=", box.position, " center=", box.get_center())

func run() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	root.add_child(vp)
	await process_frame
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	for t in cfg.get("pig_types", []):
		var pig: Node3D = Pig3D.make_display_model(t)
		vp.add_child(pig)
		await process_frame
		print_aabb("pig_" + String(t.get("id")), pig)
		pig.free()
	var hammer: Node3D = (load("res://assets/models/hammer_grip.glb") as PackedScene).instantiate()
	vp.add_child(hammer)
	await process_frame
	print_aabb("hammer_grip", hammer)
	for mi in hammer.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		print("  hammer mesh ", inst.name, " aabb=", inst.get_aabb(), " global=", inst.global_transform)
	hammer.free()
	var coin: Node3D = (load("res://assets/models/coin_gold_hi.glb") as PackedScene).instantiate()
	vp.add_child(coin)
	await process_frame
	print_aabb("coin_gold_hi", coin)
	var coin2: Node3D = (load("res://assets/models/coin_gold.glb") as PackedScene).instantiate()
	vp.add_child(coin2)
	await process_frame
	print_aabb("coin_gold", coin2)
	quit(0)
