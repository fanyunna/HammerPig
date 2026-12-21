extends SceneTree
const Tree = preload("res://scripts/skill_tree_v2.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _initialize() -> void:
	check(Tree.LEGACY_ITEMS.size() == 16, "16 nodes")
	var levels := {}
	check(Tree.next_cost(levels, "heavy") == -1, "locked")
	check(Tree.next_cost(levels, "watch") == 4, "old cost")
	levels = {"grip": 1, "wrist": 1, "force": 2}
	check(Tree.next_cost(levels, "heavy") == 12, "unlock")
	levels["heavy"] = 2
	check(Tree.next_cost(levels, "heavy") == -1, "max level")
	check(Tree.rebate(100, 2) == 6, "rebate")
	check(Tree.rebate(-100, 2) == 0, "negative rebate")
	check(is_equal_approx(Tree.decay_multiplier(0.3, 2), 0.8), "low stamina")
	check(is_equal_approx(Tree.decay_multiplier(0.31, 2), 1.0), "normal stamina")
	var ids := {}
	for item in Tree.LEGACY_ITEMS:
		check(not ids.has(item.id), "unique id")
		ids[item.id] = true
		check(item.costs.size() == item.max, "cost count")
		check(Tree.SKILL_NODE_POS.has(item.id), "node position")
	for id in Tree.SKILL_PREREQUISITES:
		for req in Tree.SKILL_PREREQUISITES[id]:
			check(ids.has(req.id), "valid prerequisite")
	print("Skill tree checks: ", failures, " failures")
	quit(1 if failures else 0)
