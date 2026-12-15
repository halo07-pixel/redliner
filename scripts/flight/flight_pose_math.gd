class_name FlightPoseMath
extends RefCounted
## Toán thuần của tư thế bay: từ các đặc trưng chuyển động (vận tốc cục bộ, gia tốc, tăng tốc, lướt,
## cất cánh, thi triển) ra góc xoay của từng xương. Không đụng node, không đọc Input; FlightPose
## (SkeletonModifier3D) lấy đặc trưng từ nhân vật rồi áp kết quả lên xương.
##
## Quy ước góc: cùng tools/build_player.py. Mỗi xương một Vector3 (x, y, z) radian, xoay trong hệ trục
## của chính xương đó, tính từ tư thế nghỉ (quaternion trong glb = rest × euler).
##  - Xương chỉ xuống (tay, chân): x dương = vung ra trước; z âm = xoè ra ngoài với xương bên L.
##  - Xương đi lên (hông, cột sống, cổ, đầu): x dương = ngả ra sau, x âm = chúi tới.
##  - Bàn chân (chĩa ra trước): x âm = mũi chân chúc xuống (duỗi mũi chân).
##  - Bên L = +X = TAY/CHÂN PHẢI của nhân vật (cầm gậy). Bên R đối xứng: y và z đổi dấu.
## Mọi hằng số tư thế là điểm khởi đầu để chỉnh khi chơi thử; không có gì được xem bằng mắt trong phiên viết.

# ---------------------------------------------------------------- hằng số
const BONES: Array[String] = [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"Clavicle_L", "UpperArm_L", "UpperArmTwist_L", "LowerArm_L", "ForearmTwist_L", "Hand_L",
	"Clavicle_R", "UpperArm_R", "UpperArmTwist_R", "LowerArm_R", "ForearmTwist_R", "Hand_R",
	"UpperLeg_L", "LowerLeg_L", "Foot_L", "UpperLeg_R", "LowerLeg_R", "Foot_R",
]
## Xương thân trên: khi lớp phép đang chạy thì nhường cho clip phép (tư thế bay chỉ cộng thêm).
const UPPER_BONES: Array[String] = [
	"Spine", "Chest", "Neck", "Head",
	"Clavicle", "UpperArm", "UpperArmTwist", "LowerArm", "ForearmTwist", "Hand",
]
const ADD_BONES: Array[String] = ["Spine", "Chest", "Neck", "Head"]
## Trần góc của mọi thành phần (rad) và độ lệch hông tối đa (m), để cộng dồn nhiều lớp không bẻ gãy người.
const MAX_ANGLE := 2.4
const MAX_OFFSET := 0.4

# Lơ lửng
const HOVER_BOB_HZ := 0.35
const HOVER_BOB_AMPLITUDE := 0.03  # m

# Lướt: co lại, bung thẳng, hạ dần; tổng 0,25 s.
const DASH_TIME := 0.25
const DASH_TUCK_END := 0.08
const DASH_BURST_END := 0.14

# Cất cánh (giây): nhún hông -> bật lên, duỗi thẳng -> chân buông.
const TAKEOFF_TIME := 0.6
const TAKEOFF_CROUCH_PEAK := 0.15
const TAKEOFF_EXTEND_PEAK := 0.28
const TAKEOFF_DROOP_PEAK := 0.45
const TAKEOFF_DROP := 0.12  # m, hông hạ khi nhún
const TAKEOFF_RISE := 0.05  # m, hông nâng khi bật

# Thi triển khi bay
const TREMBLE_BASE := 0.01  # rad
const TREMBLE_PER_LEVEL := 0.012
const TREMBLE_HZ := 14.0
const BEAT_KICK_PITCH := 0.10
const BEAT_KICK_TWIST := 0.08
const AIM_FOLD_CHEST := 0.4  # rad ngực gập cho mỗi rad aim_pitch
const AIM_FOLD_SPINE := 0.25
const AIM_FOLD_MAX := 1.2
const RECOIL_BACK := 0.14  # m, giật lùi (chỉ là hình)
const RECOIL_CHEST := 0.12
const STUMBLE_DROP := 0.18  # m, hụt xuống khi gõ hỏng
const STUMBLE_FOLD := 0.22

# Sắp hết giờ bay: người chao qua lại
const SWAY_START := 2.0  # s
const SWAY_ANGLE := 0.12
const SWAY_HZ := 1.4

static var _layers: Dictionary = {}


## Đặc trưng chuyển động. Tất cả đã làm mượt ở FlightPose; ở đây chỉ đọc.
class State:
	extends RefCounted
	## Vận tốc cục bộ chuẩn hoá -1..1: tiến, sang phải, lên.
	var fwd: float = 0.0
	var side: float = 0.0
	var vert: float = 0.0
	## Gia tốc tiến chuẩn hoá -1..1 (âm = đang phanh).
	var accel: float = 0.0
	## 0..1: giữ Q (mức tốc độ 3).
	var boost: float = 0.0
	## Giây từ lúc bắt đầu lướt / cất cánh; âm = không có.
	var dash_t: float = -1.0
	var takeoff_t: float = -1.0
	var time: float = 0.0
	var time_left: float = 99.0
	## 0..1: đang thi triển; charge 0..1 và level 0..3: đang gồng.
	var cast: float = 0.0
	var charge: float = 0.0
	var level: int = 0
	## Xung 0..1, tự tắt dần ở FlightPose: gõ đúng chữ, bắn, gõ hỏng.
	var beat: float = 0.0
	var recoil: float = 0.0
	var stumble: float = 0.0
	## aim_pitch của SpellCaster (rad, dương = ngắm lên); 0 khi không ngắm trên không.
	var aim_pitch: float = 0.0


## Kết quả: `euler` là tư thế đích (pha trộn thay thế animation theo trọng số blend_weight),
## `add` là phần cộng thêm lên animation hiện có (thân trên khi đang thi triển), `offset` là
## độ lệch hông trong hệ trục mô hình (x phải, y lên, z ra SAU).
class Pose:
	extends RefCounted
	var euler: Dictionary = {}
	var add: Dictionary = {}
	var offset: Vector3 = Vector3.ZERO


# ---------------------------------------------------------------- giải tư thế
static func solve(s: State) -> Pose:
	var layers := _get_layers()
	var p := Pose.new()
	for bone in ADD_BONES:
		p.add[bone] = Vector3.ZERO
	var cast := clampf(s.cast, 0.0, 1.0)
	var keep := 1.0 - cast  # đang thi triển thì dừng hẳn: chuyển động bay không còn ảnh hưởng tư thế
	var fwd := clampf(s.fwd, -1.0, 1.0) * keep
	var side := clampf(s.side, -1.0, 1.0) * keep
	var vert := clampf(s.vert, -1.0, 1.0) * keep
	var boost := clampf(s.boost, 0.0, 1.0) * keep
	var brake := clampf(-s.accel, 0.0, 1.0) * clampf(fwd, 0.0, 1.0)
	var hover := clampf(1.0 - maxf(maxf(absf(fwd), absf(side)), maxf(absf(vert), boost)), 0.0, 1.0)

	_accumulate(p.euler, layers["hover"], hover)
	_accumulate(p.euler, layers["forward"], clampf(fwd, 0.0, 1.0) * (1.0 - boost))
	_accumulate(p.euler, layers["boost"], boost)
	_accumulate(p.euler, layers["back"], clampf(-fwd, 0.0, 1.0))
	_accumulate(p.euler, layers["brake"], brake)
	_accumulate(p.euler, layers["side_right"], clampf(side, 0.0, 1.0))
	_accumulate(p.euler, layers["side_left"], clampf(-side, 0.0, 1.0))
	_accumulate(p.euler, layers["up"], clampf(vert, 0.0, 1.0))
	_accumulate(p.euler, layers["down"], clampf(-vert, 0.0, 1.0))
	p.offset.y += HOVER_BOB_AMPLITUDE * sin(TAU * HOVER_BOB_HZ * s.time) * hover

	var dash := dash_curve(s.dash_t)
	_accumulate(p.euler, layers["tuck"], maxf(-dash, 0.0))
	_accumulate(p.euler, layers["extend"], maxf(dash, 0.0))

	var takeoff := takeoff_curve(s.takeoff_t)
	_accumulate(p.euler, layers["takeoff_crouch"], takeoff.x)
	_accumulate(p.euler, layers["takeoff_extend"], takeoff.y)
	_accumulate(p.euler, layers["takeoff_droop"], takeoff.z)
	p.offset.y += -TAKEOFF_DROP * takeoff.x + TAKEOFF_RISE * takeoff.y

	if s.time_left < SWAY_START:
		var amount := 1.0 - clampf(s.time_left / SWAY_START, 0.0, 1.0)
		_add_to(p.euler, "Hips", Vector3(0.0, 0.0, SWAY_ANGLE * amount * sin(TAU * SWAY_HZ * s.time)))

	_solve_cast(p, s, layers, cast)
	_clamp_pose(p)
	return p


static func _solve_cast(p: Pose, s: State, layers: Dictionary, cast: float) -> void:
	if cast > 0.0:
		_accumulate(p.euler, layers["cast_base"], cast)
		var charge := clampf(s.charge, 0.0, 1.0) * cast
		_accumulate(p.euler, layers["cast_charge"], charge)
		# Gồng: run theo cấp, chỉ ở thân trên (cộng thêm lên clip phép).
		var amp := (TREMBLE_BASE + TREMBLE_PER_LEVEL * float(s.level)) * charge
		var shake := sin(TAU * TREMBLE_HZ * s.time)
		_add_to(p.add, "Chest", Vector3(0.0, 0.0, shake * amp))
		_add_to(p.add, "Spine", Vector3(0.0, 0.0, cos(TAU * TREMBLE_HZ * 1.3 * s.time) * amp * 0.5))
		_add_to(p.add, "Head", Vector3(shake * amp * 0.6, 0.0, 0.0))
		# Mỗi chữ gõ đúng: vai giật nhẹ.
		var beat := clampf(s.beat, 0.0, 1.0) * cast
		_add_to(p.add, "Chest", Vector3(-BEAT_KICK_PITCH * beat, BEAT_KICK_TWIST * beat, 0.0))
		# Bắn: thân trên gập theo hướng ngắm (ngắm lên = ngả ra sau, ngắm xuống = chúi).
		var aim := clampf(s.aim_pitch, -AIM_FOLD_MAX, AIM_FOLD_MAX) * cast
		_add_to(p.add, "Chest", Vector3(aim * AIM_FOLD_CHEST, 0.0, 0.0))
		_add_to(p.add, "Spine", Vector3(aim * AIM_FOLD_SPINE, 0.0, 0.0))
	# Giật lùi và hụt xuống là xung ngắn, không phụ thuộc lớp phép còn bật hay không.
	var recoil := clampf(s.recoil, 0.0, 1.0)
	_accumulate(p.euler, layers["recoil"], recoil)
	p.offset.z += RECOIL_BACK * recoil
	_add_to(p.add, "Chest", Vector3(RECOIL_CHEST * recoil, 0.0, 0.0))
	var stumble := clampf(s.stumble, 0.0, 1.0)
	_accumulate(p.euler, layers["stumble"], stumble)
	p.offset.y -= STUMBLE_DROP * stumble
	_add_to(p.add, "Spine", Vector3(-STUMBLE_FOLD * stumble, 0.0, 0.0))
	_add_to(p.add, "Head", Vector3(0.1 * stumble, 0.0, 0.0))


# ---------------------------------------------------------------- đường cong thời gian
## -1 = co lại hết cỡ, +1 = bung thẳng hết cỡ, 0 = bình thường. `t` là giây từ lúc lướt.
static func dash_curve(t: float) -> float:
	if t <= 0.0 or t >= DASH_TIME:
		return 0.0
	if t < DASH_TUCK_END:
		return -smoothstep(0.0, DASH_TUCK_END, t)
	if t < DASH_BURST_END:
		return lerpf(-1.0, 1.0, smoothstep(DASH_TUCK_END, DASH_BURST_END, t))
	return 1.0 - smoothstep(DASH_BURST_END, DASH_TIME, t)


## (nhún hông, bật duỗi thẳng, chân buông), mỗi thành phần 0..1. `t` là giây từ lúc cất cánh.
static func takeoff_curve(t: float) -> Vector3:
	if t <= 0.0 or t >= TAKEOFF_TIME:
		return Vector3.ZERO
	return Vector3(
		_bump(t, 0.0, TAKEOFF_CROUCH_PEAK, TAKEOFF_EXTEND_PEAK),
		_bump(t, TAKEOFF_CROUCH_PEAK, TAKEOFF_EXTEND_PEAK, TAKEOFF_DROOP_PEAK),
		_bump(t, TAKEOFF_EXTEND_PEAK, TAKEOFF_DROOP_PEAK, TAKEOFF_TIME))


static func _bump(t: float, from: float, peak: float, to: float) -> float:
	if t <= from or t >= to:
		return 0.0
	if t < peak:
		return smoothstep(from, peak, t)
	return 1.0 - smoothstep(peak, to, t)


# ---------------------------------------------------------------- áp lên xương
## Trọng số pha trộn thay thế animation: thân dưới luôn theo tư thế bay; thân trên nhường cho lớp phép.
static func blend_weight(bone: String, cast: float) -> float:
	if bone.get_slice("_", 0) in UPPER_BONES:
		return 1.0 - clampf(cast, 0.0, 1.0)
	return 1.0


## Ma trận xoay của xương theo đúng thứ tự euler của build_player: Blender XYZ (X áp trước) là
## ZYX của Godot; cánh tay trên dùng Blender ZXY (Z xoè áp trước, rồi X vung) là YXZ của Godot.
static func bone_basis(bone: String, euler: Vector3) -> Basis:
	var order := EULER_ORDER_YXZ if bone.begins_with("UpperArm_") else EULER_ORDER_ZYX
	return Basis.from_euler(euler, order)


## Đối xứng trái/phải: đổi tên xương _L <-> _R, giữ x, đổi dấu y và z.
static func mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for bone in pose:
		var name := str(bone)
		var v: Vector3 = pose[bone]
		if name.ends_with("_L"):
			name = name.trim_suffix("_L") + "_R"
		elif name.ends_with("_R"):
			name = name.trim_suffix("_R") + "_L"
		out[name] = Vector3(v.x, -v.y, -v.z)
	return out


static func _add_to(dst: Dictionary, bone: String, value: Vector3) -> void:
	dst[bone] = (dst.get(bone, Vector3.ZERO) as Vector3) + value


static func _accumulate(dst: Dictionary, layer: Dictionary, weight: float) -> void:
	if weight <= 0.0:
		return
	for bone in layer:
		_add_to(dst, str(bone), (layer[bone] as Vector3) * weight)


static func _clamp_pose(p: Pose) -> void:
	for dict in [p.euler, p.add]:
		for bone in dict:
			var v: Vector3 = dict[bone]
			dict[bone] = Vector3(
				clampf(v.x, -MAX_ANGLE, MAX_ANGLE),
				clampf(v.y, -MAX_ANGLE, MAX_ANGLE),
				clampf(v.z, -MAX_ANGLE, MAX_ANGLE))
	p.offset = Vector3(
		clampf(p.offset.x, -MAX_OFFSET, MAX_OFFSET),
		clampf(p.offset.y, -MAX_OFFSET, MAX_OFFSET),
		clampf(p.offset.z, -MAX_OFFSET, MAX_OFFSET))


# ---------------------------------------------------------------- các lớp tư thế
## Đối xứng: giá trị cho bên L, bên R tự lấy gương. `centre` cho xương giữa (hông, cột sống...).
static func _pair(sided: Dictionary, centre: Dictionary = {}) -> Dictionary:
	var out := centre.duplicate()
	for base in sided:
		var v: Vector3 = sided[base]
		out[str(base) + "_L"] = v
		out[str(base) + "_R"] = Vector3(v.x, -v.y, -v.z)
	return out


static func _v(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z)


static func _get_layers() -> Dictionary:
	if not _layers.is_empty():
		return _layers
	# Lơ lửng: thân thẳng, một gối co, mũi chân duỗi, tay buông nhẹ.
	_layers["hover"] = _pair({
		"Clavicle": _v(0.0, 0.0, 0.04), "UpperArm": _v(0.05, 0.0, -0.25),
		"LowerArm": _v(0.15, 0.0, 0.0), "ForearmTwist": _v(0.0, 0.10, 0.0), "Hand": _v(0.05, 0.0, 0.0)}, {
		"Hips": Vector3.ZERO, "Spine": Vector3.ZERO, "Chest": Vector3.ZERO, "Neck": Vector3.ZERO, "Head": _v(0.03, 0.0, 0.0),
		"UpperLeg_L": _v(0.10, 0.0, 0.0), "LowerLeg_L": _v(-0.55, 0.0, 0.0), "Foot_L": _v(-0.35, 0.0, 0.0),
		"UpperLeg_R": Vector3.ZERO, "LowerLeg_R": _v(-0.05, 0.0, 0.0), "Foot_R": _v(-0.45, 0.0, 0.0)})
	# Bay tới: chân duỗi ra sau, tay ép sau hông.
	_layers["forward"] = _pair({
		"UpperLeg": _v(-0.35, 0.0, 0.0), "LowerLeg": _v(-0.10, 0.0, 0.0), "Foot": _v(-0.5, 0.0, 0.0),
		"Clavicle": _v(0.12, 0.0, 0.04), "UpperArm": _v(-0.45, 0.0, -0.10),
		"LowerArm": _v(0.10, 0.0, 0.0), "ForearmTwist": _v(0.0, -0.15, 0.0)}, {
		"Hips": _v(-0.15, 0.0, 0.0), "Chest": _v(-0.10, 0.0, 0.0), "Neck": _v(0.10, 0.0, 0.0), "Head": _v(0.20, 0.0, 0.0)})
	# Tăng tốc (giữ Q): thân gần nằm ngang. Hông chúi thêm ~50 độ ngoài 25 độ model đã chúi (H1: hai tay ép ra sau).
	_layers["boost"] = _pair({
		"UpperLeg": _v(-0.10, 0.0, 0.0), "LowerLeg": _v(-0.05, 0.0, 0.0), "Foot": _v(-0.7, 0.0, 0.0),
		"Clavicle": _v(0.22, 0.0, 0.06), "UpperArm": _v(-0.90, 0.0, -0.06),
		"UpperArmTwist": _v(0.0, -0.15, 0.0), "LowerArm": _v(0.05, 0.0, 0.0), "ForearmTwist": _v(0.0, -0.25, 0.0)}, {
		"Hips": _v(-0.87, 0.0, 0.0), "Spine": _v(-0.08, 0.0, 0.0), "Chest": _v(-0.05, 0.0, 0.0),
		"Neck": _v(0.25, 0.0, 0.0), "Head": _v(0.55, 0.0, 0.0)})
	# Lùi: chân đá ra trước, ngực ngả sau.
	_layers["back"] = _pair({
		"UpperLeg": _v(0.5, 0.0, 0.0), "LowerLeg": _v(-0.25, 0.0, 0.0), "Foot": _v(0.1, 0.0, 0.0),
		"Clavicle": _v(-0.08, 0.0, -0.06), "UpperArm": _v(0.2, 0.0, -0.45), "LowerArm": _v(0.2, 0.0, 0.0)}, {
		"Hips": _v(0.10, 0.0, 0.0), "Chest": _v(0.15, 0.0, 0.0), "Head": _v(-0.05, 0.0, 0.0)})
	# Phanh khi đang tiến: như lùi nhưng mạnh hơn ở chân và hông.
	_layers["brake"] = _pair({
		"UpperLeg": _v(0.55, 0.0, 0.0), "LowerLeg": _v(-0.30, 0.0, 0.0),
		"Clavicle": _v(-0.14, 0.0, -0.10), "UpperArm": _v(0.4, 0.0, -0.5)}, {
		"Hips": _v(0.25, 0.0, 0.0), "Chest": _v(0.20, 0.0, 0.0)})
	# Sang phải: chân văng sang trái (cả hai chân z dương), tay trái (ngoài) xoè rộng.
	_layers["side_right"] = {
		"UpperLeg_L": _v(0.0, 0.0, 0.35), "UpperLeg_R": _v(0.0, 0.0, 0.35),
		"Clavicle_R": _v(0.0, 0.0, 0.14), "UpperArm_R": _v(0.1, 0.0, 0.8), "LowerArm_R": _v(0.2, 0.0, 0.0),
		"Clavicle_L": _v(0.0, 0.0, 0.04), "UpperArm_L": _v(0.05, 0.0, -0.15)}
	_layers["side_left"] = mirror(_layers["side_right"])
	# Lên: vươn người, tay vươn cao, chân khép, mũi chân duỗi. Xuống: gối co, tay dang.
	_layers["up"] = _pair({
		"UpperLeg": _v(0.05, 0.0, 0.08), "LowerLeg": _v(-0.05, 0.0, 0.0), "Foot": _v(-0.7, 0.0, 0.0),
		"Clavicle": _v(-0.16, 0.0, -0.24), "UpperArm": _v(1.78, 0.0, -0.08), "UpperArmTwist": _v(0.0, -0.18, 0.0)}, {
		"Hips": _v(0.04, 0.0, 0.0), "Chest": _v(0.05, 0.0, 0.0), "Head": _v(0.10, 0.0, 0.0)})
	_layers["down"] = _pair({
		"UpperLeg": _v(0.7, 0.0, -0.1), "LowerLeg": _v(-1.1, 0.0, 0.0), "Foot": _v(0.3, 0.0, 0.0),
		"Clavicle": _v(0.0, 0.0, -0.18), "UpperArm": _v(0.1, 0.0, -0.9), "LowerArm": _v(0.3, 0.0, 0.0)}, {"Chest": _v(-0.05, 0.0, 0.0)})
	# Lướt: co rồi bung.
	_layers["tuck"] = _pair({
		"UpperLeg": _v(0.9, 0.0, 0.0), "LowerLeg": _v(-1.6, 0.0, 0.0), "Foot": _v(0.3, 0.0, 0.0),
		"Clavicle": _v(-0.18, 0.0, 0.0), "UpperArm": _v(0.9, 0.0, -0.1)}, {"Chest": _v(-0.30, 0.0, 0.0), "Spine": _v(-0.10, 0.0, 0.0)})
	_layers["extend"] = _pair({
		"UpperLeg": _v(-0.2, 0.0, 0.0), "Foot": _v(-0.8, 0.0, 0.0),
		"Clavicle": _v(0.18, 0.0, 0.04), "UpperArm": _v(-0.7, 0.0, -0.1)}, {
		"Hips": _v(-0.35, 0.0, 0.0), "Neck": _v(0.10, 0.0, 0.0), "Head": _v(0.35, 0.0, 0.0)})
	# Cất cánh: nhún hông, bật duỗi (chân thẳng, tay vươn), chân buông.
	_layers["takeoff_crouch"] = _pair({
		"UpperLeg": _v(0.9, 0.0, 0.0), "LowerLeg": _v(-1.7, 0.0, 0.0), "Foot": _v(0.8, 0.0, 0.0),
		"UpperArm": _v(-0.4, 0.0, -0.2)}, {"Spine": _v(-0.15, 0.0, 0.0), "Chest": _v(-0.10, 0.0, 0.0)})
	_layers["takeoff_extend"] = {
		"UpperLeg_L": _v(-0.05, 0.0, 0.0), "UpperLeg_R": _v(-0.05, 0.0, 0.0),
		"LowerLeg_L": _v(0.5, 0.0, 0.0), "LowerLeg_R": _v(0.05, 0.0, 0.0),
		"Foot_L": _v(-0.9, 0.0, 0.0), "Foot_R": _v(-0.9, 0.0, 0.0),
		"UpperArm_L": _v(0.6, 0.0, -0.5), "UpperArm_R": _v(0.6, 0.0, 0.5)}
	_layers["takeoff_droop"] = _pair({
		"UpperLeg": _v(0.12, 0.0, 0.0), "LowerLeg": _v(-0.35, 0.0, 0.0), "Foot": _v(-0.3, 0.0, 0.0),
		"UpperArm": _v(0.1, 0.0, -0.3)})
	# Thi triển: chân buông; gồng thì ngả ra sau và duỗi chân.
	_layers["cast_base"] = _pair({
		"UpperLeg": _v(0.08, 0.0, 0.0), "LowerLeg": _v(-0.2, 0.0, 0.0), "Foot": _v(-0.25, 0.0, 0.0)})
	_layers["cast_charge"] = _pair({
		"UpperLeg": _v(-0.2, 0.0, 0.0), "LowerLeg": _v(0.2, 0.0, 0.0)}, {"Hips": _v(0.14, 0.0, 0.0)})
	_layers["recoil"] = _pair({"UpperLeg": _v(0.15, 0.0, 0.0), "LowerLeg": _v(-0.2, 0.0, 0.0)})
	_layers["stumble"] = _pair({"UpperLeg": _v(0.3, 0.0, 0.0), "LowerLeg": _v(-0.5, 0.0, 0.0)})
	return _layers
