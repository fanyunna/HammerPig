extends SceneTree

## 复现"敲金币敲不动"：把赌局推进到 ready，再模拟玩家在金币不同位置松锤
## （strike_release 收到的 point = 光标 + AIM_OFFSET，这里按同一约定构造），
## 看 gamble_state 是否进入 "strike"。
## 关键：用例之间故意不清理 cooldown —— 赌局 ready 期间冷却被冻结，
## 修复前第二锤起会被 pending_strike 永远挂起（本测试就是按这个场景设计的）。
## 用法: godot --headless --path . --script res://tests/check_gamble_hit.gd

var game
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func release_at(cursor: Vector2, label: String, expect_strike: bool) -> void:
	if game.gamble_state != "ready": # 上一次命中会把状态推走，拉回来接着测
		game.gamble_state = "ready"
		game.gamble_t = 1.0
	game.stamina = 100.0
	game.strike_release(cursor + game.AIM_OFFSET, 1.0)
	var struck: bool = game.gamble_state == "strike"
	var ok: bool = struck == expect_strike
	print("%-30s -> %-7s 期望%-7s %s" % [label, game.gamble_state,
		"strike" if expect_strike else "ready", "OK" if ok else "FAIL"])
	if not ok:
		failures += 1


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.intro_open = false
	game.story_page = 99
	game.story_t = 999.0
	game.phase = "playing"
	game.score = 200 # 超过 gamble_threshold，下一帧 update_gamble 会开 bet
	await process_frame
	game._confirm_gamble_bet()
	for i in range(80):
		game.update_gamble(0.016)
	print("ready, gamble_t=%.2f  COIN_SLOT center=%s  AIM_OFFSET=%s" % [
		game.gamble_t, game.COIN_SLOT.get_center(), game.AIM_OFFSET])

	var center: Vector2 = game.COIN_SLOT.get_center()
	release_at(center, "锤头压币心 (640,430)", true)
	release_at(center + Vector2(-25, 25), "币面左下 (615,455)", true)
	release_at(center + Vector2(-45, 0), "币面左缘 (595,430)", true)
	release_at(center + Vector2(0, 45), "币面下缘 (640,475)", true)
	release_at(center + Vector2(45, 0), "币面右缘 (685,430)", true)
	release_at(center + Vector2(0, -45), "币面上缘 (640,385)", true)
	release_at(center + Vector2(120, 120), "币外远处 (760,550) 应落空", false)
	print("---")
	if failures == 0:
		print("PASS: 7/7 符合预期（含冷却冻结下的连续砸币）")
	else:
		print("FAIL: %d 处不符合预期" % failures)
	quit(1 if failures > 0 else 0)
