class_name GreatswordVisual
extends Node3D
## Điều khiển shader mạch Anti-Magic trên Demon-Slayer Sword & vỏ năng lượng Black Divider theo Nộ/Tụ lực.
## Thuần hiển thị, không can thiệp gameplay hay hitbox.

const BLADE_SHADER := preload("res://shaders/anti_magic_blade.gdshader")
const DIVIDER_SHADER := preload("res://shaders/black_divider_shell.gdshader")
const SHELL_BASE_LEN := 1.65
const SHELL_DIVIDER_LEN := 2.22
const SHELL_BASE_WIDTH := 1.04
const SHELL_DIVIDER_WIDTH := 1.18

var _blade_mats: Array[ShaderMaterial] = []
var _shell: MeshInstance3D
var _shell_mat: ShaderMaterial
var _rage: Rage
var _combat: PlayerCombat
var _skills: GreatswordSkills
var _ratio: float = 0.0
var _boost: float = 0.0
var _swing_glow: float = 0.0


func _ready() -> void:
	_setup_blade_materials()
	_build_divider_shell()
	_find_player_nodes.call_deferred()


func _find_player_nodes() -> void:
	var cur: Node = get_parent()
	while cur != null:
		if cur.is_in_group(&"player"):
			_rage = cur.get_node_or_null("Rage") as Rage
			_combat = cur.get_node_or_null("Combat") as PlayerCombat
			_skills = cur.get_node_or_null("GreatswordSkills") as GreatswordSkills
			return
		cur = cur.get_parent()


func _setup_blade_materials() -> void:
	var blade := find_child("Blade", true, false) as MeshInstance3D
	if blade == null or blade.mesh == null:
		return
	var surf_count := blade.mesh.get_surface_count()
	for i in surf_count:
		var sm := ShaderMaterial.new()
		sm.shader = BLADE_SHADER
		sm.set_shader_parameter(&"is_edge", 1.0 if i == 1 else 0.0)
		sm.set_shader_parameter(&"anti_magic_ratio", 0.0)
		sm.set_shader_parameter(&"divider_boost", 0.0)
		blade.set_surface_override_material(i, sm)
		_blade_mats.append(sm)


func _build_divider_shell() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = DIVIDER_SHADER
	_shell_mat.set_shader_parameter(&"intensity", 0.0)
	_shell = MeshInstance3D.new()
	_shell.name = "BlackDividerShell"
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.mesh = _make_shell_mesh()
	_shell.material_override = _shell_mat
	_shell.visible = false
	model.add_child(_shell)


func _make_shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dựng hình thoi/lưỡi kiếm mảnh gọn ôm sát dáng Demon-Slayer dọc +Y (từ y=0.14 đến y=1.0 chuẩn hóa)
	var rings := [
		[0.14, 0.145, 0.028, 0.0],
		[0.45, 0.155, 0.026, 0.35],
		[0.82, 0.140, 0.022, 0.78],
		[0.93, 0.095, 0.014, 0.92],
		[1.00, 0.004, 0.004, 1.0],
	]
	var prev_ring: Array = []
	for r: Array in rings:
		var y: float = r[0]
		var hw: float = r[1]
		var ht: float = r[2]
		var v: float = r[3]
		var pts := [
			[Vector3(0.0, y, ht), Vector2(0.0, v)],
			[Vector3(hw, y, 0.0), Vector2(1.0, v)],
			[Vector3(0.0, y, -ht), Vector2(0.0, v)],
			[Vector3(-hw, y, 0.0), Vector2(1.0, v)],
		]
		if not prev_ring.is_empty():
			for j in 4:
				var jn := (j + 1) % 4
				var a0: Vector3 = prev_ring[j][0]
				var b0: Vector3 = prev_ring[jn][0]
				var a1: Vector3 = pts[j][0]
				var b1: Vector3 = pts[jn][0]
				var ua0: Vector2 = prev_ring[j][1]
				var ub0: Vector2 = prev_ring[jn][1]
				var ua1: Vector2 = pts[j][1]
				var ub1: Vector2 = pts[jn][1]
				st.set_uv(ua0); st.add_vertex(a0)
				st.set_uv(ub0); st.add_vertex(b0)
				st.set_uv(ub1); st.add_vertex(b1)
				st.set_uv(ua0); st.add_vertex(a0)
				st.set_uv(ub1); st.add_vertex(b1)
				st.set_uv(ua1); st.add_vertex(a1)
		prev_ring = pts
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	var target_ratio := 0.0
	var target_boost := 0.0
	if _rage != null and _rage.max_rage > 0.0:
		target_ratio = maxf(target_ratio, clampf(_rage.current / _rage.max_rage, 0.0, 1.0))
	if _combat != null:
		if _combat.is_gs_charging():
			var ct := float(_combat.get("_gs_charge_time"))
			target_ratio = maxf(target_ratio, clampf(0.45 + ct * 0.6, 0.0, 1.0))
			target_boost = clampf(ct / 0.85, 0.15, 1.0)
		elif _combat.is_swinging():
			var charged_hit := bool(_combat.get("_gs_is_charged_hit"))
			var step := int(_combat.get("_gs_step"))
			if charged_hit:
				target_boost = 1.0
				target_ratio = 1.0
			elif step == 2 and target_ratio >= 0.45:
				target_boost = 0.72
	if _skills != null and _skills.is_black_asta():
		target_ratio = 1.0
		target_boost = maxf(target_boost, 0.92)
	if _skills != null and _skills.is_busy():
		target_ratio = 1.0
		target_boost = maxf(target_boost, 0.85)

	var sm := 1.0 - exp(-10.0 * delta)
	_ratio = lerpf(_ratio, target_ratio, sm)
	_boost = lerpf(_boost, target_boost, sm)
	var glow_target := 0.0
	if _combat != null and _combat.is_gs_charging():
		glow_target = 0.3
	elif _combat != null and _combat.is_swinging():
		# lấy đà chỉ ửng nhẹ, rực lên đúng lúc lưỡi quét
		glow_target = 1.0 if float(_combat.get("_gs_time")) >= _combat.gs_contact_time() - 0.08 else 0.25
	_swing_glow = move_toward(_swing_glow, glow_target, delta * (14.0 if glow_target > _swing_glow else 4.0))

	for m in _blade_mats:
		m.set_shader_parameter(&"anti_magic_ratio", _ratio)
		m.set_shader_parameter(&"divider_boost", _boost)
		m.set_shader_parameter(&"swing_glow", _swing_glow)
	if _shell != null and _shell_mat != null:
		_shell.visible = _boost > 0.02
		if _shell.visible:
			_shell_mat.set_shader_parameter(&"intensity", _boost)
			var w := lerpf(SHELL_BASE_WIDTH, SHELL_DIVIDER_WIDTH, _boost)
			var l := lerpf(SHELL_BASE_LEN, SHELL_DIVIDER_LEN, _boost)
			_shell.scale = Vector3(w, l, w)
