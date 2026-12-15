class_name AirCastRig
extends Node
## Hình ảnh phép khi thi triển lúc đang bay (phương án A, vòng cổ tay): thay cho bốn vòng lớn và sáu
## vệ tinh của SpellRig (bị công tắc `air_cast` tắt, tránh che boss khi chúi xuống). Ba vòng nhỏ quanh
## tay cầm gậy xoay ngược chiều; mỗi chữ RUNE đúng làm một vòng bừng sáng và quay nhanh lên; lên cấp
## thêm vòng thứ tư; gồng thì siết sát vào gậy; bắn thì trượt ra đầu gậy thành phễu ngắn rồi tan khi tia phóng.
## Tia, hạt, ánh sáng vẫn do SpellRig lo. Chỉ nghe signal của SpellCaster; toán nằm ở AirCastMath (có test).

const CIRCLE_SHADER := preload("res://shaders/spell_circle.gdshader")
const ART: Array[Texture2D] = [
	preload("res://assets/spell/ring_sat_0.png"),
	preload("res://assets/spell/ring_sat_1.png"),
	preload("res://assets/spell/ring_sat_2.png"),
	preload("res://assets/spell/ring_sat_3.png"),
]
## Xương gắn: socket tay cầm gậy (trục +Y chạy dọc thân gậy, xem AttachmentPoints).
const SOCKET_BONE := "Socket_HandRight"
## Độ sáng chung (rõ nét hơn khi bay).
const BRIGHTNESS := 0.95
const CHARGE_FOLLOW := 6.0  # 1/s
const FLASH_DECAY := 4.0  # đơn vị/giây
const SPIN_BOOST_DECAY := 2.5
const EXTRA_RISE := 4.0  # vòng thứ tư mọc: đơn vị/giây
const LEVEL_UP_FLASH := 0.7
const FIRE_FLASH := 1.0
## Sau khi tia phóng, vòng còn ở đầu gậy bấy nhiêu giây rồi tan trong FADE_TIME.
const FIRE_HOLD := 0.25
const FADE_TIME := 0.35
const FIZZLE_FADE_TIME := 0.15
const MIN_FUNNEL_TIME := 0.1

@export var model: Node3D
@export var caster: SpellCaster

var _attach: BoneAttachment3D
var _nodes: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _angles: Array[float] = [0.0, 60.0, 120.0, 200.0]
var _state := AirCastMath.State.new()
var _active: bool = false
var _t: float = 0.0
var _beats: int = 0
var _charge_target: float = 0.0
var _funnel_target: float = 0.0
var _funnel_time: float = MIN_FUNNEL_TIME
var _hold_left: float = -1.0
var _fading: bool = false
var _fade_time: float = FADE_TIME


func _ready() -> void:
	set_process(false)
	if model == null or caster == null:
		push_warning("AirCastRig: chưa gán model hoặc caster.")
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("AirCastRig: không có Skeleton3D trong model.")
		return
	var skeleton := found[0] as Skeleton3D
	if skeleton.find_bone(SOCKET_BONE) < 0:
		push_warning("AirCastRig: thiếu xương %s." % SOCKET_BONE)
		return
	_attach = BoneAttachment3D.new()
	_attach.name = "AirCastAttach"
	skeleton.add_child(_attach)
	_attach.bone_name = SOCKET_BONE
	for i in AirCastMath.RING_COUNT:
		_build_ring(i)
	caster.phase_changed.connect(_on_phase_changed)
	caster.charge_updated.connect(func(progress: float, _level: int) -> void: _charge_target = progress)
	caster.beat.connect(_on_beat)
	caster.released.connect(_on_released)
	caster.interrupted.connect(_start_fade.bind(FIZZLE_FADE_TIME))
	caster.fizzled.connect(_start_fade.bind(FIZZLE_FADE_TIME))


func _build_ring(i: int) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.orientation = PlaneMesh.FACE_Y  # vòng nằm vuông góc thân gậy (+Y)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CIRCLE_SHADER
	mat.set_shader_parameter("art", ART[i % ART.size()])
	mat.set_shader_parameter("seed", float(i) * 3.7)
	mat.set_shader_parameter("sweep_speed", 0.8 + 0.25 * float(i % 3))
	mat.set_shader_parameter("scan_strength", 0.0)
	mesh.material_override = mat
	mesh.visible = false
	_attach.add_child(mesh)
	_nodes.append(mesh)
	_mats.append(mat)


# ---------------------------------------------------------------- signal từ SpellCaster
func _on_phase_changed(phase: int, level: int) -> void:
	var skill := caster.active_skill
	if skill and skill.effect_kind == SpellSkill.EffectKind.BARRAGE:
		return  # Vạn Pháp Trận có BarrageRig riêng
	if phase == SpellCaster.Phase.CAST:
		if caster.air_cast:
			_begin(skill)
		return
	if not _active:
		return
	match phase:
		SpellCaster.Phase.CHALLENGE, SpellCaster.Phase.CHARGE, SpellCaster.Phase.READY:
			_on_level(level)
		SpellCaster.Phase.RELEASE:
			_funnel_target = 1.0
			_funnel_time = maxf(skill.fire_delay if skill else MIN_FUNNEL_TIME, MIN_FUNNEL_TIME)
			if skill and skill.effect_kind >= SpellSkill.EffectKind.NOVA:
				_on_released(level, 0.0)
		SpellCaster.Phase.RECOVER, SpellCaster.Phase.IDLE:
			_start_fade(FADE_TIME)


func _begin(skill: SpellSkill) -> void:
	_state = AirCastMath.State.new()
	_t = 0.0
	_beats = 0
	_charge_target = 0.0
	_funnel_target = 0.0
	_hold_left = -1.0
	_fading = false
	_fade_time = FADE_TIME
	_active = true
	if skill:
		for mat in _mats:
			mat.set_shader_parameter("tint", skill.color_main)
			mat.set_shader_parameter("accent", skill.color_accent)
	set_process(true)


func _on_level(level: int) -> void:
	if level <= _state.level:
		return
	_state.level = level
	for i in _state.flash.size():
		_state.flash[i] = maxf(_state.flash[i], LEVEL_UP_FLASH)


func _on_beat() -> void:
	if not _active:
		return
	var ring := AirCastMath.ring_for_beat(_beats, AirCastMath.ring_count(_state.level))
	_beats += 1
	_state.flash[ring] = 1.0
	_state.spin_boost = 1.0


func _on_released(_level: int, _yaw: float) -> void:
	if not _active:
		return
	_funnel_target = 1.0
	_hold_left = FIRE_HOLD
	for i in _state.flash.size():
		_state.flash[i] = FIRE_FLASH


func _start_fade(duration: float) -> void:
	if not _active:
		return
	_fade_time = minf(_fade_time, duration) if _fading else duration
	_fading = true
	_charge_target = 0.0


# ---------------------------------------------------------------- mỗi khung hình
func _process(delta: float) -> void:
	if not _active:
		set_process(false)
		return
	_t += delta
	_state.appear = AirCastMath.appear_for_time(_t)
	_state.charge = FlightFeel.follow(_state.charge, _charge_target, CHARGE_FOLLOW, CHARGE_FOLLOW, delta)
	_state.funnel = move_toward(_state.funnel, _funnel_target, delta / _funnel_time)
	_state.spin_boost = maxf(_state.spin_boost - SPIN_BOOST_DECAY * delta, 0.0)
	for i in _state.flash.size():
		_state.flash[i] = maxf(_state.flash[i] - FLASH_DECAY * delta, 0.0)
	if _state.level >= AirCastMath.EXTRA_RING_LEVEL:
		_state.extra = minf(_state.extra + EXTRA_RISE * delta, 1.0)
	if _hold_left >= 0.0:
		_hold_left -= delta
		if _hold_left < 0.0:
			_start_fade(FADE_TIME)
	if _fading:
		_state.fade = maxf(_state.fade - delta / maxf(_fade_time, 0.01), 0.0)
		if _state.fade <= 0.0:
			_finish()
			return
	for i in AirCastMath.RING_COUNT:
		_update_ring(i, delta)


func _update_ring(i: int, delta: float) -> void:
	var node := _nodes[i]
	node.visible = AirCastMath.ring_visible(i, _state)
	if not node.visible:
		return
	_angles[i] = fposmod(_angles[i] + AirCastMath.spin_speed(i, _state) * delta, 360.0)
	var scale_value := maxf(AirCastMath.radius(i, _state), 0.001)
	var rotation_basis := Basis(Vector3.UP, deg_to_rad(_angles[i]))
	node.transform = Transform3D(rotation_basis.scaled(Vector3.ONE * scale_value),
		Vector3(0.0, AirCastMath.height(i, _state), 0.0))
	var mat := _mats[i]
	mat.set_shader_parameter("intensity", AirCastMath.intensity(i, _state) * BRIGHTNESS)
	mat.set_shader_parameter("reveal", _state.appear)
	mat.set_shader_parameter("dissolve", 1.0 - _state.fade)


func _finish() -> void:
	_active = false
	for node in _nodes:
		node.visible = false
	set_process(false)
