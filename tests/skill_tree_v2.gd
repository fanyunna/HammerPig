extends SceneTree
const SkillTree = preload("res://scripts/skill_tree_v2.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _initialize() -> void:
	check(SkillTree.LEGACY_ITEMS.size() == 23, "23 nodes")
	var levels := {}
	check(SkillTree.next_cost(levels, "heavy") == -1, "locked")
	check(SkillTree.next_cost(levels, "watch") == 20, "old cost")
	levels = {"grip": 1, "wrist": 1, "force": 2}
	check(SkillTree.next_cost(levels, "heavy") == 360, "unlock")
	levels["heavy"] = 2
	check(SkillTree.next_cost(levels, "heavy") == -1, "max level")
	check(SkillTree.rebate(100, 2) == 6, "rebate")
	check(SkillTree.rebate(-100, 2) == 0, "negative rebate")
	check(is_equal_approx(SkillTree.decay_multiplier(0.3, 2), 0.8), "low stamina")
	check(is_equal_approx(SkillTree.decay_multiplier(0.31, 2), 1.0), "normal stamina")
	var ids := {}
	for item in SkillTree.LEGACY_ITEMS:
		check(not ids.has(item.id), "unique id")
		ids[item.id] = true
		check(item.costs.size() == item.max, "cost count")
		check(SkillTree.SKILL_NODE_POS.has(item.id), "node position")
	for id in SkillTree.SKILL_PREREQUISITES:
		for req in SkillTree.SKILL_PREREQUISITES[id]:
			check(ids.has(req.id), "valid prerequisite")
	print("Skill tree checks: ", failures, " failures")
	quit(1 if failures else 0)
