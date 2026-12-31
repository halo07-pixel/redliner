class_name LightingRig
extends Node
## Ánh sáng động và hậu kỳ cho màn đấu boss. Cấu hình tĩnh (đèn mặt trời, môi trường, SSAO, sương)
## nằm trong world.tscn; node này chỉ cấu hình thêm vài thứ lúc chạy và phản ứng qua signal:
##   - Boss.glow_changed  -> đèn đỏ quanh thân boss khi báo đòn
##   - LockOn.target_changed -> làm mờ xa (DoF) rất nhẹ khi khóa mục tiêu; chỉ mờ phía SAU mục tiêu
##     để boss, tia và vòng phép luôn nét.
## _process chỉ chạy khi đang khóa mục tiêu (cập nhật khoảng cách bắt đầu mờ); còn lại chạy theo signal hoặc Tween.

# ---------------------------------------------------------------- hằng số chỉnh nhanh
const BOSS_LIGHT_ENABLED := true
const BOSS_LIGHT_COLOR := Color(1.0, 0.25, 0.12)
const BOSS_LIGHT_MAX_ENERGY := 6.0
const BOSS_LIGHT_RANGE := 9.0
const BOSS_LIGHT_HEIGHT := 1.6

const DOF_ENABLED := true
const DOF_FAR_DISTANCE := 14.0  # chỉ là giá trị đầu; khi khóa mục tiêu dùng far_distance_for
const DOF_FAR_TRANSITION := 18.0
const DOF_AMOUNT := 0.02
## Mờ bắt đầu cách mục tiêu bao nhiêu mét về phía sau (tia phép dài nhất ~28 m vẫn nằm trong vùng nét).
const DOF_TARGET_MARGIN := 30.0
const DOF_FADE_TIME := 0.35

const VIGNETTE_ENABLED := true
const VIGNETTE_STRENGTH := 0.4
const VIGNETTE_INNER := 0.3  # bán kính (tính từ tâm màn hình) bắt đầu tối dần
const VIGNETTE_OUTER := 0.8  # bán kính tối nhất
## Bay nhanh: vignette đậm thêm và lấn vào gần tâm hơn (cường độ tốc độ 0..1 từ FlightFx).
const VIGNETTE_SPEED_EXTRA := 0.3
const VIGNETTE_SPEED_INNER := 0.18
const VIGNETTE_SHADER := """shader_type canvas_item;
uniform float strength = 0.5;
uniform float inner = 0.3;
uniform float outer = 0.8;
void fragment() {
	float d = length(UV - vec2(0.5));
	COLOR = vec4(0.0, 0.0, 0.0, smoothstep(inner, outer, d) * strength);
}
"""

const GRADE_ENABLED := true
const GRADE_BRIGHTNESS := 1.04
const GRADE_CONTRAST := 1.08
const GRADE_SATURATION := 0.9

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)
@export var lock_on: LockOn
@export var reflection_probe: ReflectionProbe

var _boss_light: OmniLight3D
var _vignette_material: ShaderMaterial
var _attributes: CameraAttributesPractical
var _tween: Tween
var _target: Node3D
var _bound_boss: Boss


func _ready() -> void:
	set_process(false)
	if sun == null and get_parent():
		sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if reflection_probe == null and get_parent():
		reflection_probe = get_parent().get_node_or_null("ReflectionProbe") as ReflectionProbe
	_setup_reflection_probe()
	_setup_grade()
	_setup_vignette()
	_setup_dof()
	_setup_boss_light()


## Ánh môi trường thấp để mặt trời chếch đổ bóng rõ khối, nhân vật bật khỏi nền tối.
const AMBIENT_ENERGY := 0.38


## Đồng bộ bầu trời, sương và mặt trời theo ArenaTheme.
func apply_theme(theme: ArenaTheme) -> void:
	if theme == null:
		return
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
			sky_mat.sky_top_color = theme.sky_top_color
			sky_mat.sky_horizon_color = theme.sky_horizon_color
			sky_mat.ground_horizon_color = theme.sky_horizon_color
			sky_mat.ground_bottom_color = theme.sky_top_color.darkened(0.35)
			sky_mat.sky_curve = 0.14
			sky_mat.sun_angle_max = 18.0
			sky_mat.sun_curve = 0.12
		env.ambient_light_color = theme.sky_horizon_color.lerp(theme.sun_color, 0.22)
		env.ambient_light_energy = AMBIENT_ENERGY
		env.fog_light_color = theme.fog_color
		env.fog_density = theme.fog_density
		env.volumetric_fog_albedo = theme.fog_color.lerp(Color.WHITE, 0.25)
		env.volumetric_fog_length = maxf(theme.arena_radius * 2.4, 100.0)
	if sun == null and get_parent():
		sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_color = theme.sun_color
		sun.light_energy = theme.sun_energy
	if reflection_probe:
		reflection_probe.visible = false
		reflection_probe.set_deferred(&"visible", true)


func bind_boss(new_boss: Boss) -> void:
	boss = new_boss
	if is_inside_tree():
		_bind_boss_internal(new_boss)


func _bind_boss_internal(new_boss: Boss) -> void:
	if _bound_boss == new_boss and is_instance_valid(_bound_boss):
		return
	if is_instance_valid(_bound_boss) and _bound_boss.glow_changed.is_connected(_on_boss_glow_changed):
		_bound_boss.glow_changed.disconnect(_on_boss_glow_changed)
	_bound_boss = new_boss
	if _boss_light:
		_boss_light.visible = false
		_boss_light.light_energy = 0.0
		if is_instance_valid(_bound_boss) and "glow_color" in _bound_boss:
			_boss_light.light_color = _bound_boss.glow_color
	if is_instance_valid(_bound_boss) and BOSS_LIGHT_ENABLED and _boss_light:
		_bound_boss.glow_changed.connect(_on_boss_glow_changed)


func _setup_reflection_probe() -> void:
	if reflection_probe == null:
		return
	reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	reflection_probe.intensity = 0.72
	reflection_probe.enable_shadows = false


func _setup_grade() -> void:
	if not GRADE_ENABLED or world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_brightness = GRADE_BRIGHTNESS
	env.adjustment_contrast = GRADE_CONTRAST
	env.adjustment_saturation = GRADE_SATURATION


func _setup_vignette() -> void:
	if not VIGNETTE_ENABLED:
		return
	var layer := CanvasLayer.new()
	layer.layer = 0  # dưới HUD (layer 1), trên cảnh 3D
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("strength", VIGNETTE_STRENGTH)
	mat.set_shader_parameter("inner", VIGNETTE_INNER)
	mat.set_shader_parameter("outer", VIGNETTE_OUTER)
	rect.material = mat
	_vignette_material = mat
	layer.add_child(rect)
	add_child(layer)


## (độ đậm, bán kính bắt đầu tối) của vignette theo cường độ tốc độ 0..1.
static func vignette_for_speed(intensity: float) -> Vector2:
	var k := clampf(intensity, 0.0, 1.0)
	return Vector2(VIGNETTE_STRENGTH + VIGNETTE_SPEED_EXTRA * k, lerpf(VIGNETTE_INNER, VIGNETTE_SPEED_INNER, k))


## Nối với signal `speed_changed` của FlightFx.
func set_speed_vignette(intensity: float) -> void:
	if _vignette_material == null:
		return
	var v := vignette_for_speed(intensity)
	_vignette_material.set_shader_parameter("strength", v.x)
	_vignette_material.set_shader_parameter("inner", v.y)


func _setup_dof() -> void:
	if not DOF_ENABLED:
		return
	if world_environment == null:
		push_warning("LightingRig: chưa gán world_environment, bỏ qua DoF.")
		return
	_attributes = CameraAttributesPractical.new()
	_attributes.dof_blur_far_enabled = true
	_attributes.dof_blur_far_distance = DOF_FAR_DISTANCE
	_attributes.dof_blur_far_transition = DOF_FAR_TRANSITION
	_attributes.dof_blur_amount = 0.0
	world_environment.camera_attributes = _attributes
	if lock_on == null:
		push_warning("LightingRig: chưa gán lock_on, DoF sẽ không bật khi khóa mục tiêu.")
		return
	lock_on.target_changed.connect(_on_lock_target_changed)


func _setup_boss_light() -> void:
	if not BOSS_LIGHT_ENABLED:
		return
	_boss_light = OmniLight3D.new()
	_boss_light.top_level = true
	_boss_light.light_color = BOSS_LIGHT_COLOR
	_boss_light.omni_range = BOSS_LIGHT_RANGE
	_boss_light.light_energy = 0.0
	_boss_light.shadow_enabled = false
	_boss_light.visible = false
	add_child(_boss_light)
	if boss == null:
		push_warning("LightingRig: chưa gán boss, bỏ qua đèn báo đòn.")
		return
	_bound_boss = boss
	if not boss.glow_changed.is_connected(_on_boss_glow_changed):
		boss.glow_changed.connect(_on_boss_glow_changed)


# ---------------------------------------------------------------- signal
func _on_boss_glow_changed(amount: float) -> void:
	if not is_instance_valid(boss):
		return
	var k := clampf(amount, 0.0, 1.0)
	_boss_light.light_color = boss.glow_color if "glow_color" in boss else BOSS_LIGHT_COLOR
	_boss_light.visible = k > 0.01
	_boss_light.light_energy = BOSS_LIGHT_MAX_ENERGY * k
	_boss_light.global_position = boss.global_position + Vector3.UP * BOSS_LIGHT_HEIGHT


func _process(_delta: float) -> void:
	if _attributes == null or not is_instance_valid(_target):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_attributes.dof_blur_far_distance = far_distance_for(camera.global_position.distance_to(_target.global_position))


## Khoảng cách (m) từ camera mà phía sau đó bắt đầu mờ: sau mục tiêu một đoạn `DOF_TARGET_MARGIN`.
static func far_distance_for(target_distance: float) -> float:
	return maxf(target_distance, 0.0) + DOF_TARGET_MARGIN


func _on_lock_target_changed(target: Node3D) -> void:
	_target = target
	set_process(target != null)
	var amount := DOF_AMOUNT if target != null else 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_attributes, "dof_blur_amount", amount, DOF_FADE_TIME)
