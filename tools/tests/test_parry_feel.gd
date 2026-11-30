extends SceneTree
## Cảm giác parry (nhánh feature/parry-feel): cửa sổ người chơi nới, bot giữ số cũ, bấm sớm xếp hàng, phạt hụt nhẹ hơn,
## và bảng "phản xạ người có kịp không" theo windup từng loại bot.
##   timeout 120 godot --headless --path . -s tools/tests/test_parry_feel.gd

const ParryScript = preload("res://scripts/components/parry_component.gd")
var failures: int = 0
var started: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		printerr("  FAIL  ", msg)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run()


func _mk(player: bool) -> Node:
	var p: Node = ParryScript.new()
	root.add_child(p)
	var body := Node3D.new()
	root.add_child(body)
	p.setup(body)
	if player:
		var C: Dictionary = Global.COMBAT
		p.configure(float(C["parry_window"]), float(C["parry_miss_cooldown"]), float(C["parry_buffer"]))
	p.parry_started.connect(func(): started += 1)
	return p


func _run() -> void:
	await process_frame
	var C: Dictionary = Global.COMBAT
	print("[số liệu]")
	_check(is_equal_approx(float(C["parry_window"]), 0.28) and is_equal_approx(float(C["bot_parry_window"]), 0.18), "người chơi 0.28 s, bot 0.18 s")
	_check(float(C["parry_miss_cooldown"]) < float(C["bot_parry_miss_cooldown"]), "phạt hụt người chơi nhẹ hơn bot (%.1f < %.1f)" % [float(C["parry_miss_cooldown"]), float(C["bot_parry_miss_cooldown"])])
	_check(float(Global.INSTABILITY["parry_miss_loss_player"]) < float(Global.INSTABILITY["parry_miss_loss"]), "mất thế khi hụt: người chơi nhẹ hơn bot")

	print("[cửa sổ]")
	var pl: Node = _mk(true)
	var bt: Node = _mk(false)
	pl.press()
	bt.press()
	_check(is_equal_approx(pl.active_t, 0.28) and is_equal_approx(bt.active_t, 0.18), "cửa sổ mở: người chơi %.2f, bot %.2f" % [pl.active_t, bt.active_t])
	await _frames(12)   # 0.2 s: bot hết, người chơi còn
	_check(not bt.is_active() and pl.is_active(), "sau 0.2 s bot đã hết cửa sổ, người chơi vẫn còn")
	_check(is_equal_approx(bt.cooldown_t, 0.8 - 0.0) or bt.cooldown_t > 0.7, "bot hụt: hồi ~0.8 s (đọc %.2f)" % bt.cooldown_t)
	await _frames(14)
	_check(not pl.is_active() and pl.cooldown_t > 0.3 and pl.cooldown_t <= 0.5, "người chơi hụt: hồi %.2f s (<= 0.5)" % pl.cooldown_t)

	print("[bấm sớm xếp hàng]")
	started = 0
	var q: Node = _mk(true)
	q.cooldown_t = 0.3
	q._cd_total = 0.3
	q.press()
	_check(not q._queued, "còn 0.30 s hồi (> 0.12): không xếp hàng")
	q.cooldown_t = 0.10
	q.press()
	_check(q._queued and not q.is_active(), "còn 0.10 s hồi (<= 0.12): xếp hàng")
	await _frames(8)
	_check(q.is_active() and not q._queued, "hết hồi thì tự mở cửa sổ parry")
	_check(started >= 1, "phát parry_started đúng lúc tự mở (hình ảnh theo)")
	q.active_t = 0.0
	q.cooldown_t = 0.10
	q.press()
	q.locked = true   # Destabilized
	await _frames(10)
	_check(not q._queued and not q.is_active(), "Destabilized huỷ hàng đợi, không parry")
	var b2: Node = _mk(false)
	b2.cooldown_t = 0.05
	b2.press()
	_check(not b2._queued, "bot không có xếp hàng (số mặc định giữ nguyên)")

	print("[parry thành công vẫn đúng]")
	var p3: Node = _mk(true)
	p3.press()
	await _frames(10)
	var ok: bool = p3.try_parry({"kind": "hitscan"})
	_check(ok and p3.cooldown_t > 0.0 and p3.cooldown_t <= float(C["parry_hit_cooldown"]) + 0.001, "đòn tới giữa cửa sổ: parry được, hồi %.2f s" % p3.cooldown_t)

	print("[phản xạ người có kịp không (INFO)]")
	# Cue = tiếng "tick" lúc bắt đầu gồng. Đòn trúng sau windup w; parry được nếu bấm trong [w - cửa sổ, w].
	# Người chơi bấm sau r (phản xạ ~0.22 + trễ phím ~0.03 = 0.25 s) => cần w >= r. Cửa sổ rộng hơn chỉ nới khoảng bấm SỚM được
	# (w - cửa sổ), không cứu được đòn có w < r (windup ngắn hơn phản xạ).
	var r: float = 0.25
	var dm: float = float(Global.DIFFICULTY["punish_windup_mult"])
	var unreact: Array = []
	var early_old: float = 0.0
	for id in Global.BOT_ORDER:
		var cfg: Dictionary = Global.BOTS[id]
		if not bool(cfg.get("melee", false)) and id != "titan":
			continue
		for punish in [false, true]:
			var w: float = float(cfg["windup"]) * (dm if punish else 1.0)
			var reactable: bool = w >= r
			print("    %-9s%s windup %.2f s: %s; bấm được từ %.2f s (cũ %.2f s) tới %.2f s" % [id, " (phạt)" if punish else "", w, "kịp phản xạ" if reactable else "NGẮN HƠN PHẢN XẠ", maxf(w - float(C["parry_window"]), 0.0), maxf(w - 0.18, 0.0), w])
			if not reactable:
				unreact.append(id + ("*" if punish else ""))
	print("    Đòn không thể phản ứng theo cue (cần đoán trước, cửa sổ không cứu được): ", unreact, "  (* = sau khi người chơi bị phạt)")
	_check(float(C["parry_window"]) > 0.18, "khoảng bấm được rộng hơn trước (%.2f s so với 0.18 s)" % float(C["parry_window"]))
	print("---- ", "TẤT CẢ ĐẠT" if failures == 0 else "%d TEST FAIL" % failures)
	quit(1 if failures > 0 else 0)
