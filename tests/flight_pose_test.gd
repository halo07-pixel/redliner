extends SceneTree
## Test phần toán thuần của tư thế bay (FlightPoseMath), không cần cảnh hay xương.
## Quy ước góc: xem scripts/flight/flight_pose_math.gd (cùng quy ước tools/build_player.py).
## Chạy: godot --headless -s tests/flight_pose_test.gd

const DT := 1.0 / 60.0

var _failures: int = 0


func _initialize() -> void:
	_test_euler_convention()
	_test_mirror()
	_test_hover()
	_test_forward_and_boost()
	_test_side()
	_test_brake_back_vertical()
	_test_dash_curve()
	_test_takeoff_curve()
	_test_cast()
	_test_limits()
	_test_weights()
	print("Flight pose test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _solve(setup: Callable = Callable()) -> FlightPoseMath.Pose:
	var s := FlightPoseMath.State.new()
	if setup.is_valid():
		setup.call(s)
	return FlightPoseMath.solve(s)


func _x(pose: FlightPoseMath.Pose, bone: String) -> float:
	return (pose.euler.get(bone, Vector3.ZERO) as Vector3).x


func _test_euler_convention() -> void:
	# Chỉ xoay X: trục quay là X, góc đúng, dù thứ tự euler nào.
	var q := Quaternion(FlightPoseMath.bone_basis("UpperLeg_L", Vector3(0.4, 0.0, 0.0)))
	_check(q.get_axis().is_equal_approx(Vector3.RIGHT) and is_equal_approx(q.get_angle(), 0.4), "xoay X thuan")
	# Xương thường (Blender XYZ): X áp trước, rồi Z => R = Rz * Rx.
	var leg := FlightPoseMath.bone_basis("UpperLeg_L", Vector3(0.3, 0.0, 0.5))
	var expect_leg := Basis(Vector3.BACK, 0.5) * Basis(Vector3.RIGHT, 0.3)
	_check(leg.is_equal_approx(expect_leg), "xuong thuong: R = Rz * Rx")
	# Cánh tay trên (Blender ZXY): Z áp trước (xoè), rồi X (vung) => R = Rx * Rz.
	var arm := FlightPoseMath.bone_basis("UpperArm_R", Vector3(0.9, 0.0, 0.4))
	var expect_arm := Basis(Vector3.RIGHT, 0.9) * Basis(Vector3.BACK, 0.4)
	_check(arm.is_equal_approx(expect_arm), "canh tay tren: R = Rx * Rz")
	_check(FlightPoseMath.bone_basis("Hips", Vector3.ZERO).is_equal_approx(Basis.IDENTITY), "khong goc la don vi")


func _test_mirror() -> void:
	var src := {"UpperArm_L": Vector3(0.5, 0.2, -0.7), "Hips": Vector3(0.3, 0.1, 0.2)}
	var m := FlightPoseMath.mirror(src)
	var arm := m["UpperArm_R"] as Vector3
	_check(is_equal_approx(arm.x, 0.5) and is_equal_approx(arm.y, -0.2) and is_equal_approx(arm.z, 0.7), "guong: X giu, Y va Z doi dau")
	var hips := m["Hips"] as Vector3
	_check(is_equal_approx(hips.x, 0.3) and is_equal_approx(hips.y, -0.1) and is_equal_approx(hips.z, -0.2), "guong xuong giua")
	var back := FlightPoseMath.mirror(m)
	_check((back["UpperArm_L"] as Vector3).is_equal_approx(src["UpperArm_L"]), "guong hai lan = ban dau")


func _test_hover() -> void:
	var a := _solve()
	_check(a.euler.has("UpperLeg_L") and a.euler.has("Hips"), "lo lung co tu the")
	_check(_x(a, "LowerLeg_L") < _x(a, "LowerLeg_R") - 0.2, "lo lung: mot goi co hon goi kia")
	_check(_x(a, "Foot_L") < 0.0 and _x(a, "Foot_R") < 0.0, "lo lung: mui chan duoi")
	_check(absf(_x(a, "Hips")) < 0.05, "lo lung: than thang")
	var bob_a := _solve(func(s: FlightPoseMath.State) -> void: s.time = 0.0).offset.y
	var bob_b := _solve(func(s: FlightPoseMath.State) -> void: s.time = 1.0 / FlightPoseMath.HOVER_BOB_HZ * 0.25).offset.y
	_check(bob_b > bob_a + 0.005, "lo lung: nhap nho theo thoi gian")
	_check(absf(bob_b) <= FlightPoseMath.HOVER_BOB_AMPLITUDE + 0.0001, "nhap nho trong bien do")


func _test_forward_and_boost() -> void:
	var fwd := _solve(func(s: FlightPoseMath.State) -> void: s.fwd = 1.0)
	var hover := _solve()
	_check(_x(fwd, "UpperLeg_L") < _x(hover, "UpperLeg_L"), "bay toi: chan duoi ra sau")
	_check(_x(fwd, "UpperArm_L") < 0.0 and _x(fwd, "UpperArm_R") < 0.0, "bay toi: tay ep ra sau")
	var boost := _solve(func(s: FlightPoseMath.State) -> void:
		s.fwd = 1.0
		s.boost = 1.0)
	_check(_x(boost, "Hips") <= -0.8, "tang toc: than gan nam ngang (Hips chui them >= 46 do)")
	_check(_x(boost, "Hips") >= -1.0, "tang toc: khong gap qua 57 do them")
	_check(_x(boost, "UpperArm_L") < _x(fwd, "UpperArm_L"), "tang toc (H1): tay ra sau hon bay thuong")
	_check(_x(boost, "Head") > _x(fwd, "Head"), "tang toc: ngang dau len de nhin truoc")
	var half := _solve(func(s: FlightPoseMath.State) -> void:
		s.fwd = 1.0
		s.boost = 0.5)
	_check(_x(half, "Hips") > _x(boost, "Hips") and _x(half, "Hips") < _x(fwd, "Hips"), "tang toc noi suy lien tuc")


func _test_side() -> void:
	var right := _solve(func(s: FlightPoseMath.State) -> void: s.side = 1.0)
	var left := _solve(func(s: FlightPoseMath.State) -> void: s.side = -1.0)
	var rl := right.euler["UpperLeg_L"] as Vector3
	var rr := right.euler["UpperLeg_R"] as Vector3
	_check(rl.z > 0.2 and rr.z > 0.2, "sang phai: ca hai chan van sang trai (z duong)")
	var ll := left.euler["UpperLeg_L"] as Vector3
	var lr := left.euler["UpperLeg_R"] as Vector3
	_check(ll.z < -0.2 and lr.z < -0.2, "sang trai: ca hai chan van sang phai (z am)")
	# Tay ngoài (phía ngược hướng đi) xoè rộng hơn tay trong.
	var outer_right := (right.euler["UpperArm_R"] as Vector3).z
	var inner_right := (right.euler["UpperArm_L"] as Vector3).z
	_check(absf(outer_right) > absf(inner_right) + 0.2, "sang phai: tay trai (ngoai) xoe rong hon")
	var outer_left := (left.euler["UpperArm_L"] as Vector3).z
	_check(absf(outer_left) > absf((left.euler["UpperArm_R"] as Vector3).z) + 0.2, "sang trai: tay phai (ngoai) xoe rong hon")


func _test_brake_back_vertical() -> void:
	var hover := _solve()
	var brake := _solve(func(s: FlightPoseMath.State) -> void:
		s.fwd = 0.8
		s.accel = -1.0)
	var cruise := _solve(func(s: FlightPoseMath.State) -> void: s.fwd = 0.8)
	_check(_x(brake, "UpperLeg_L") > _x(cruise, "UpperLeg_L") + 0.2, "phanh: chan da ra truoc")
	_check(_x(brake, "Chest") > _x(cruise, "Chest"), "phanh: nguc ngả sau")
	var back := _solve(func(s: FlightPoseMath.State) -> void: s.fwd = -1.0)
	_check(_x(back, "UpperLeg_L") > _x(hover, "UpperLeg_L") + 0.2, "lui: chan da ra truoc")
	_check(_x(back, "Hips") > 0.0, "lui: nguc ngả sau")
	var up := _solve(func(s: FlightPoseMath.State) -> void: s.vert = 1.0)
	var down := _solve(func(s: FlightPoseMath.State) -> void: s.vert = -1.0)
	_check(_x(up, "UpperArm_L") > 1.0, "len: tay vuon len cao")
	_check(_x(down, "LowerLeg_L") < _x(up, "LowerLeg_L") - 0.5, "xuong: goi co hon len")
	_check(absf((down.euler["UpperArm_L"] as Vector3).z) > absf((up.euler["UpperArm_L"] as Vector3).z), "xuong: tay dang rong hon")


func _test_dash_curve() -> void:
	_check(FlightPoseMath.dash_curve(-1.0) == 0.0, "chua luot: 0")
	_check(FlightPoseMath.dash_curve(0.0) == 0.0, "vua bat dau: 0")
	_check(FlightPoseMath.dash_curve(FlightPoseMath.DASH_TUCK_END) <= -0.99, "co lai truoc: -1")
	_check(FlightPoseMath.dash_curve(FlightPoseMath.DASH_BURST_END) >= 0.99, "bung thang: +1")
	_check(FlightPoseMath.dash_curve(FlightPoseMath.DASH_TIME) == 0.0, "het cu luot: 0")
	_check(FlightPoseMath.dash_curve(FlightPoseMath.DASH_TIME + 1.0) == 0.0, "sau cu luot: 0")
	_check(FlightPoseMath.DASH_TIME <= 0.25 + 0.0001, "toan cu luot khong qua 0,25 s")
	var tuck_first := false
	var extend_after := false
	var t := 0.0
	var last := 0.0
	while t < FlightPoseMath.DASH_TIME:
		var v := FlightPoseMath.dash_curve(t)
		tuck_first = tuck_first or v < -0.5
		if tuck_first and v > 0.5:
			extend_after = true
		_check(v >= -1.0 and v <= 1.0, "duong cong luot trong -1..1")
		# Cú bung -1 -> +1 trong 0,06 s là chủ đích (~4 khung 60 Hz), nhưng không được nhảy cả biên độ trong một khung.
		_check(absf(v - last) < 0.9, "duong cong luot khong nhay vot (t=%s)" % t)
		last = v
		t += DT
	_check(tuck_first and extend_after, "co lai roi moi bung thang")
	var tuck := _solve(func(s: FlightPoseMath.State) -> void: s.dash_t = FlightPoseMath.DASH_TUCK_END)
	var burst := _solve(func(s: FlightPoseMath.State) -> void: s.dash_t = FlightPoseMath.DASH_BURST_END)
	_check(_x(tuck, "LowerLeg_L") < _x(burst, "LowerLeg_L") - 0.8, "luot: co goi roi duoi thang")
	_check(_x(burst, "Hips") < _x(tuck, "Hips"), "luot: bung ra thi chui ve truoc")


func _test_takeoff_curve() -> void:
	var none := FlightPoseMath.takeoff_curve(-1.0)
	_check(none == Vector3.ZERO, "chua cat canh: 0")
	var crouch := FlightPoseMath.takeoff_curve(FlightPoseMath.TAKEOFF_CROUCH_PEAK)
	_check(crouch.x >= 0.99, "nhun hong dat dinh")
	var extend := FlightPoseMath.takeoff_curve(FlightPoseMath.TAKEOFF_EXTEND_PEAK)
	_check(extend.y >= 0.99 and extend.x < 0.2, "bat len: duoi thang, het nhun")
	var droop := FlightPoseMath.takeoff_curve(FlightPoseMath.TAKEOFF_DROOP_PEAK)
	_check(droop.z >= 0.99, "chan buong dat dinh")
	_check(FlightPoseMath.takeoff_curve(FlightPoseMath.TAKEOFF_TIME + 0.1) == Vector3.ZERO, "het cat canh: 0")
	var low := _solve(func(s: FlightPoseMath.State) -> void: s.takeoff_t = FlightPoseMath.TAKEOFF_CROUCH_PEAK)
	_check(low.offset.y < -0.05, "nhun hong: ha hong xuong")
	var knees := _solve(func(s: FlightPoseMath.State) -> void: s.takeoff_t = FlightPoseMath.TAKEOFF_CROUCH_PEAK)
	_check(_x(knees, "LowerLeg_L") < _x(_solve(), "LowerLeg_L") - 0.5, "nhun hong: co goi")


func _test_cast() -> void:
	var run := func(s: FlightPoseMath.State) -> void:
		s.fwd = 1.0
		s.boost = 1.0
	var flying := _solve(run)
	var casting := _solve(func(s: FlightPoseMath.State) -> void:
		run.call(s)
		s.cast = 1.0)
	_check(absf(_x(casting, "Hips")) < 0.2, "thi trien khi bay: dung han, than thang (du dang tang toc)")
	_check(_x(flying, "Hips") < -0.8, "doi chung: bay tang toc van chui")
	# Gồng: ngả sau, chân duỗi, run theo cấp.
	var idle_cast := _solve(func(s: FlightPoseMath.State) -> void: s.cast = 1.0)
	var charge := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.charge = 1.0
		s.level = 3)
	_check(_x(charge, "Hips") > _x(idle_cast, "Hips") + 0.08, "gong: nga ra sau")
	_check(_x(charge, "LowerLeg_L") > _x(idle_cast, "LowerLeg_L"), "gong: chan duoi them")
	var tremble_1 := _tremble_amplitude(1)
	var tremble_3 := _tremble_amplitude(3)
	_check(tremble_3 > tremble_1 * 1.5, "gong: run manh hon khi len cap (%s vs %s)" % [tremble_1, tremble_3])
	_check(_tremble_amplitude(0) == 0.0, "chua gong: khong run")
	# Giật vai theo từng chữ: cộng thêm (additive) lên ngực, không thay tư thế tay.
	var beat := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.beat = 1.0)
	_check(beat.add.has("Chest") and absf((beat.add["Chest"] as Vector3).x) > 0.05, "chu dung: vai giat nhe")
	_check(not beat.euler.has("UpperArm_L") or FlightPoseMath.blend_weight("UpperArm_L", 1.0) == 0.0, "chu dung: khong de len tay cua lop phep")
	# Bắn: gập theo aim_pitch (ngắm xuống = chúi, ngắm lên = ngả), giật lùi hình.
	var aim_down := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.aim_pitch = -0.8)
	var aim_up := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.aim_pitch = 0.8)
	_check((aim_down.add["Chest"] as Vector3).x < 0.0 and (aim_up.add["Chest"] as Vector3).x > 0.0, "ban: gap theo huong ngam")
	var recoil := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.recoil = 1.0)
	_check(recoil.offset.z > 0.05, "ban: giat lui (hong ra sau, +Z)")
	# Gõ hỏng: hụt xuống một nhịp.
	var stumble := _solve(func(s: FlightPoseMath.State) -> void:
		s.cast = 1.0
		s.stumble = 1.0)
	_check(stumble.offset.y < -0.1, "go hong: hut xuong")
	_check((stumble.add["Spine"] as Vector3).x < 0.0, "go hong: gap nguoi")


func _tremble_amplitude(level: int) -> float:
	var peak := 0.0
	var t := 0.0
	while t < 0.5:
		var p := _solve(func(s: FlightPoseMath.State) -> void:
			s.cast = 1.0
			s.charge = 1.0 if level > 0 else 0.0
			s.level = level
			s.time = t)
		peak = maxf(peak, absf((p.add.get("Chest", Vector3.ZERO) as Vector3).z))
		t += DT
	return peak


func _test_limits() -> void:
	var worst := _solve(func(s: FlightPoseMath.State) -> void:
		s.fwd = 1.0
		s.side = 1.0
		s.vert = -1.0
		s.accel = -1.0
		s.boost = 1.0
		s.dash_t = FlightPoseMath.DASH_TUCK_END
		s.takeoff_t = FlightPoseMath.TAKEOFF_CROUCH_PEAK
		s.cast = 1.0
		s.charge = 1.0
		s.level = 3
		s.beat = 1.0
		s.recoil = 1.0
		s.stumble = 1.0
		s.aim_pitch = 1.2
		s.time_left = 0.5)
	var bounded := true
	for bone in worst.euler:
		var e := worst.euler[bone] as Vector3
		bounded = bounded and absf(e.x) <= FlightPoseMath.MAX_ANGLE and absf(e.y) <= FlightPoseMath.MAX_ANGLE and absf(e.z) <= FlightPoseMath.MAX_ANGLE
	for bone in worst.add:
		var e := worst.add[bone] as Vector3
		bounded = bounded and absf(e.x) <= FlightPoseMath.MAX_ANGLE and absf(e.y) <= FlightPoseMath.MAX_ANGLE and absf(e.z) <= FlightPoseMath.MAX_ANGLE
	_check(bounded, "moi goc deu trong +-MAX_ANGLE khi cong don moi lop")
	_check(absf(worst.offset.x) < 0.5 and absf(worst.offset.y) < 0.5 and absf(worst.offset.z) < 0.5, "do lech hong < 0,5 m")
	# Mọi xương trong tư thế phải là xương có thật của người mẫu.
	var valid := true
	for bone in worst.euler:
		valid = valid and FlightPoseMath.BONES.has(bone)
	for bone in worst.add:
		valid = valid and FlightPoseMath.BONES.has(bone)
	_check(valid, "chi dung ten xuong co that")
	# Sắp hết giờ bay: người chao nhẹ qua lại.
	var sway_a := _sway(1.0, 0.0)
	var sway_b := _sway(1.0, 0.3)
	_check(absf(sway_a - sway_b) > 0.01, "sap het gio: nguoi chao qua lai")
	_check(_sway(9.0, 0.3) == 0.0, "con nhieu gio: khong chao")
	_check(absf(_sway(0.2, 0.3)) <= FlightPoseMath.SWAY_ANGLE + 0.0001, "chao trong bien do")


func _sway(time_left: float, clock: float) -> float:
	var p := _solve(func(s: FlightPoseMath.State) -> void:
		s.time_left = time_left
		s.time = clock)
	return (p.euler["Hips"] as Vector3).z


func _test_weights() -> void:
	_check(FlightPoseMath.blend_weight("Hips", 1.0) == 1.0, "hong luon theo tu the bay")
	_check(FlightPoseMath.blend_weight("UpperLeg_R", 1.0) == 1.0, "chan luon theo tu the bay")
	_check(FlightPoseMath.blend_weight("UpperArm_L", 1.0) == 0.0, "dang thi trien: nhuong tay cho lop phep")
	_check(FlightPoseMath.blend_weight("Chest", 1.0) == 0.0, "dang thi trien: nhuong nguc cho lop phep")
	_check(is_equal_approx(FlightPoseMath.blend_weight("UpperArm_L", 0.25), 0.75), "nhuong theo ti le")
	_check(FlightPoseMath.blend_weight("UpperArm_L", 0.0) == 1.0, "khong thi trien: tay theo tu the bay")


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
