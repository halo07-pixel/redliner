extends SceneTree
## Test VFX báo đòn & đạn Boss: hai shader biên dịch được và có đúng uniform, Telegraph đẩy
## màu/tiến độ vào shader (giữ nguyên chữ ký show_circle/show_line/set_color/clear), BossProjectile
## dựng dải màu tối -> giữa -> lõi và đổi theo màu khi bị phản, vùng sương lạnh dùng shader vùng nguy hiểm.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/boss_vfx_test.gd
## Shader biên dịch hỏng thì danh sách uniform rỗng nên phép kiểm uniform bên dưới sẽ FAIL, đồng thời log có
## `SHADER ERROR` (chạy kèm `2>&1 | grep "SHADER ERROR"` phải rỗng).

const TELEGRAPH_SHADER := "res://shaders/telegraph.gdshader"
const PROJECTILE_SHADER := "res://shaders/boss_projectile.gdshader"
const TELEGRAPH_UNIFORMS: Array[String] = [
	"tint", "base_alpha", "rim_alpha", "rim_width", "rim_boost", "progress",
	"pulse_min", "pulse_max", "pulse_depth", "phase", "is_line", "mesh_radius"]
const PROJECTILE_UNIFORMS: Array[String] = [
	"dark_color", "mid_color", "core_color", "part", "intensity", "flicker", "seed", "tail_length"]

var _failures: int = 0
var _holder: Node3D


func _initialize() -> void:
	await process_frame
	_test_shaders_compile()
	await _test_telegraph()
	await _test_projectile_palette()
	await _test_projectile_styles()
	await _test_chill_field_zone()
	await _cleanup()
	print("boss_vfx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("  FAIL: ", message)


func _cleanup() -> void:
	if is_instance_valid(_holder):
		_holder.queue_free()
		_holder = null
		await process_frame
		await process_frame


func _fresh_holder() -> void:
	await _cleanup()
	_holder = Node3D.new()
	root.add_child(_holder)
	await process_frame


func _uniform_names(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for u in shader.get_shader_uniform_list():
		names.append(String(u.get("name", "")))
	return names


func _test_shaders_compile() -> void:
	for entry in [[TELEGRAPH_SHADER, TELEGRAPH_UNIFORMS], [PROJECTILE_SHADER, PROJECTILE_UNIFORMS]]:
		var shader := load(entry[0]) as Shader
		_check(shader != null, "load duoc %s" % entry[0])
		if shader == null:
			continue
		var names := _uniform_names(shader)
		for uniform_name in entry[1]:
			_check(uniform_name in names, "%s co uniform %s" % [entry[0], uniform_name])


## Tham số shader chưa được đặt trả về null: đọc qua hàm này để thiếu tham số thành FAIL chứ không làm lỗi runtime
## và dừng hàm test giữa chừng (exit vẫn 0 dù đã bỏ sót phép kiểm).
func _num(mat: ShaderMaterial, param: StringName) -> float:
	var v: Variant = mat.get_shader_parameter(param)
	return float(v) if v != null else NAN


func _col(mat: ShaderMaterial, param: StringName) -> Color:
	var v: Variant = mat.get_shader_parameter(param)
	return v as Color if v is Color else Color(-1.0, -1.0, -1.0, -1.0)


func _shader_mat(mesh: MeshInstance3D) -> ShaderMaterial:
	return mesh.material_override as ShaderMaterial if mesh else null


func _test_telegraph() -> void:
	await _fresh_holder()
	var tg := Telegraph.new()
	_holder.add_child(tg)
	await process_frame
	# Cảnh báo vẽ đè lên hiệu ứng phép và có viền tối ở lớp ngoài.
	for mesh: MeshInstance3D in tg.find_children("*", "MeshInstance3D", true, false):
		var mat := mesh.material_override as ShaderMaterial
		_check(mat.render_priority > 0, "canh bao ve sau hieu ung phep")
	for outer: MeshInstance3D in [tg._circle_outer, tg._line_outer]:
		var width: Variant = (outer.material_override as ShaderMaterial).get_shader_parameter(&"outline_width")
		_check(width != null and float(width) > 0.0, "lop ngoai co vien toi")
	for method in [&"show_circle", &"show_line", &"set_color", &"clear"]:
		_check(tg.has_method(method), "Telegraph giu ham public %s" % method)
	var cyan := Color(0.2, 0.8, 1.0)
	tg.set_color(cyan)
	tg.show_circle(Vector3.ZERO, 4.0, 0.4)
	for mesh in [tg._circle_outer, tg._circle_fill]:
		var mat := _shader_mat(mesh)
		_check(mat != null, "lop vong tron dung ShaderMaterial")
		if mat == null:
			continue
		_check(mesh.visible, "lop vong tron hien khi show_circle")
		_check(is_equal_approx(_num(mat, &"progress"), 0.4), "progress 0.4 duoc day vao shader (vong tron)")
		var tint := _col(mat, &"tint")
		_check(tint.is_equal_approx(cyan), "set_color day mau Boss vao shader")
		_check(_num(mat, &"is_line") == 0.0, "vong tron khong bat is_line")
	_check(not tg._line_fill.visible, "dai khong hien khi ve vong tron")
	tg.show_line(Vector3.ZERO, 0.0, 10.0, 2.0, 0.75)
	for mesh in [tg._line_outer, tg._line_fill]:
		var mat := _shader_mat(mesh)
		_check(mat != null and _num(mat, &"is_line") == 1.0, "dai bat is_line")
		_check(mat != null and is_equal_approx(_num(mat, &"progress"), 0.75), "progress 0.75 duoc day vao shader (dai)")
	_check(is_equal_approx(tg._line_fill.scale.z, 7.5), "do dai phan dang day = 10 m x 0.75 (hinh hoc khong doi)")
	tg.clear()
	_check(not tg._circle_outer.visible and not tg._line_outer.visible, "clear an moi lop")


func _test_projectile_palette() -> void:
	await _fresh_holder()
	var proj := BossProjectile.new()
	_holder.add_child(proj)
	var color := Color(0.4, 0.85, 1.0)
	proj.launch(Vector3(0, 1, 0), Vector3.FORWARD, 12.0, 10.0, 3.0, 0.35, color)
	for mat in [proj._core_mat, proj._aura_mat, proj._tail_mat]:
		_check(mat != null, "du 3 phan lop shader (loi, quang, duoi)")
	var parts: Array[int] = []
	for mat in [proj._core_mat, proj._aura_mat, proj._tail_mat]:
		if mat == null:
			continue
		parts.append(int(_num(mat, &"part")))
		var dark := _col(mat, &"dark_color")
		var mid := _col(mat, &"mid_color")
		var core := _col(mat, &"core_color")
		_check(mid.is_equal_approx(color), "mau giua = mau he")
		_check(dark.v < mid.v and mid.v <= core.v, "dai mau toi < giua <= loi")
		var seed_value := _num(mat, &"seed")
		_check(seed_value >= 0.0 and seed_value <= 1.0, "seed pha nhap nhay trong [0, 1]")
	_check(parts == [BossProjectile.Part.CORE, BossProjectile.Part.AURA, BossProjectile.Part.TAIL], "ba phan khac nhau theo thu tu CORE/AURA/TAIL")
	# Bị phản/hất ngược: màu chuyển sang vàng và shader phải theo.
	proj.deflect_toward(Vector3.BACK, null, 1.2)
	var gold := proj.color
	_check(not gold.is_equal_approx(color), "deflect_toward doi mau dan")
	_check(_col(proj._aura_mat, &"mid_color").is_equal_approx(gold), "shader theo mau dan sau khi bi phan")


func _spawn_styled(style: BossProjectile.Style) -> BossProjectile:
	var proj := BossProjectile.new()
	_holder.add_child(proj)
	proj.style = style
	proj.launch(Vector3(0, 1, 0), Vector3.FORWARD, 12.0, 10.0, 3.0, 0.4, Color(0.4, 0.85, 1.0))
	return proj


func _test_projectile_styles() -> void:
	await _fresh_holder()
	_check(BossProjectile.style_for_trait(BossProfile.TraitKind.NONE) == BossProjectile.Style.ORB, "trait NONE -> ORB")
	_check(BossProjectile.style_for_trait(BossProfile.TraitKind.FROST_DOMAIN) == BossProjectile.Style.SHARD, "FROST_DOMAIN -> SHARD")
	_check(BossProjectile.style_for_trait(BossProfile.TraitKind.IRON_COLOSSUS) == BossProjectile.Style.EMBER, "IRON_COLOSSUS -> EMBER")
	_check(BossProjectile.style_for_trait(BossProfile.TraitKind.SKY_SERAPH) == BossProjectile.Style.STREAK, "SKY_SERAPH -> STREAK")
	var orb := _spawn_styled(BossProjectile.Style.ORB)
	var shard := _spawn_styled(BossProjectile.Style.SHARD)
	var ember := _spawn_styled(BossProjectile.Style.EMBER)
	var streak := _spawn_styled(BossProjectile.Style.STREAK)
	_check(BossProjectile.new().style == BossProjectile.Style.ORB, "mac dinh la ORB (giu nguyen giao dien cu)")
	_check(is_equal_approx(_num(orb._tail_mat, &"facets"), 0.0), "ORB khong chia bac vien")
	_check(is_equal_approx(_num(shard._tail_mat, &"facets"), 4.0), "SHARD chia 4 bac vien (tinh the)")
	_check(is_equal_approx(_num(ember._tail_mat, &"flicker"), 0.35), "EMBER nhap nhay manh")
	_check(is_equal_approx(_num(streak._tail_mat, &"flicker"), 0.04), "STREAK gan nhu khong nhap nhay")
	_check(streak._tail_mesh.scale.y > orb._tail_mesh.scale.y * 1.5, "STREAK co duoi dai hon ORB")
	_check(shard._tail_mesh.scale.x < orb._tail_mesh.scale.x, "SHARD co duoi manh hon ORB")
	_check(ember._tail_mesh.scale.x > orb._tail_mesh.scale.x, "EMBER co duoi day hon ORB")
	# Đầu nhọn của đuôi luôn chồng nhẹ vào thân đạn bất kể độ dài (không hở, không chui qua mũi đạn).
	for proj in [orb, shard, ember, streak]:
		var tip_z: float = proj._tail_mesh.position.z - BossProjectile.TAIL_HALF_HEIGHT * proj._tail_mesh.scale.y
		_check(is_equal_approx(tip_z, -BossProjectile.TAIL_TIP_OVERLAP * proj.radius), "dau nhon duoi dat dung vi tri (style %d)" % proj.style)


func _test_chill_field_zone() -> void:
	await _fresh_holder()
	var hz := BossHazard.new()
	_holder.add_child(hz)
	hz.setup_chill_field(null, Vector3.ZERO, 6.0, 5.0, Color(0.5, 0.9, 1.0))
	var mat := hz._mesh.material_override as ShaderMaterial if hz._mesh else null
	_check(mat != null, "vung suong lanh dung shader vung nguy hiem")
	if mat != null:
		_check(is_equal_approx(_num(mat, &"mesh_radius"), 6.0), "mesh_radius = ban kinh vung (6 m)")
		_check(hz.is_in_group(&"boss_hazard"), "van thuoc nhom boss_hazard de reset_encounter don")
