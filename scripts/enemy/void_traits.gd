class_name VoidTraits
extends Node
## Phần riêng của Hư Không Khôi (con của Boss): viền hư không trên thân và chiêu hút.
## Sát thương và vùng báo đỏ của cú nổ cuối do chiêu `void_pull` lo; ở đây chỉ kéo người chơi.

const PULL_ID := &"void_pull"
const PULL_IDS: Array[StringName] = [PULL_ID, &"void_collapse"]
const PULL_SPEED := 4.0  # thấp hơn đi bộ (5): chạy hoặc lăn thì thoát
const PULL_RADIUS := 18.0
const PULL_STOP := 1.5  # không kéo lồng vào thân Boss
const RING_WIDTH := 0.25
const RING_PERIOD := 0.6
const RIM_SHADER := preload("res://shaders/void_rim.gdshader")

var pulling := false
var skills: VoidSkills
var fx: VoidFx

var _boss: Boss
var _ring: MeshInstance3D
var _ring_time := 0.0


func _ready() -> void:
	_boss = get_parent() as Boss
	var rim := ShaderMaterial.new()
	rim.shader = RIM_SHADER
	rim.set_shader_parameter(&"rim_color", _boss.glow_color)
	_boss._overlay.next_pass = rim  # giữ viền cả khi thân lóe sáng báo đòn
	_boss.base_overlay = rim
	_boss._refresh_overlay()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 1.0 - RING_WIDTH / PULL_RADIUS
	mesh.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(_boss.glow_color, 0.55)
	mesh.material = mat
	_ring = MeshInstance3D.new()
	_ring.mesh = mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	skills = VoidSkills.new()
	add_child(skills)
	skills.setup(_boss)
	fx = VoidFx.new()
	fx.setup(_boss, self, skills)
	add_child(fx)


func _physics_process(delta: float) -> void:
	pulling = _boss._state == Boss.State.ATTACK and _boss._attack != null and _boss._attack.id in PULL_IDS \
			and _boss._attack_time < _boss._attack.hit_times[0]
	_ring.visible = pulling
	if not pulling:
		_ring_time = 0.0
		return
	_ring_time = fmod(_ring_time + delta, RING_PERIOD)
	_ring.global_position = _boss.global_position + Vector3.UP * 0.2
	_ring.scale = Vector3.ONE * lerpf(PULL_RADIUS, PULL_STOP, _ring_time / RING_PERIOD)
	_pull(delta)


func _pull(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if player == null:
		return
	var to := _boss.global_position - player.global_position
	to.y = 0.0
	var dist := to.length()
	if dist > PULL_RADIUS or dist <= PULL_STOP:
		return
	# Đẩy riêng ngoài `velocity` để không bị điều khiển của Player ghi đè; vẫn chặn bởi tường.
	player.move_and_collide(to / dist * minf(PULL_SPEED * delta, dist - PULL_STOP))
