extends SceneTree
## Kiểm thử mô hình đại trụ RUNE_PILLAR dựng bằng code (RunePillarMesh + DestructibleProp):
## - Enum VisualKind giữ nguyên giá trị (RUNE_PILLAR = 0).
## - Hình nhìn thấy nằm trong hộp va chạm prop_size với 3 kích thước đang dùng, 2 surface, số tam giác dưới trần.
## - Cùng seed cho cùng mesh; khác seed cho khác mesh. Lát gốc/đỉnh khớp chiều cao cắt.
## - Trên Map 1: cleave() cho gốc + khối đổ mang mesh trụ (không còn hộp trơn), vết nứt là tấm bát giác,
##   phá cả 6 trụ cùng lúc vẫn <= MAX_ACTIVE_DEBRIS (48).
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/rune_pillar_visual_test.gd

const SIZES: Array[Vector3] = [Vector3(2.2, 7.4, 2.2), Vector3(1.9, 6.4, 1.9), Vector3(2.4, 6.0, 2.4)]
const MAX_TRIANGLES := 1500
const FIT_EPS := 0.002
const EXPECTED_CHECKS := 31  # so _check truoc buoc tong ket; lech nghia la mot buoc bi ngat do loi script

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	await process_frame
	_check_mesh_math()
	await _check_in_world()
	_check(_checks == EXPECTED_CHECKS, "Chay du %d buoc kiem tra, khong bi ngat giua chung (ran %d)" % [EXPECTED_CHECKS, _checks])
	print("rune_pillar_visual_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _tri_count(mesh: ArrayMesh) -> int:
	var total := 0
	for i in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _verts(mesh: ArrayMesh, surface: int) -> PackedVector3Array:
	return mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array


func _check_mesh_math() -> void:
	_check(int(DestructibleProp.VisualKind.RUNE_PILLAR) == 0
		and int(DestructibleProp.VisualKind.FROST_CRYSTAL) == 1
		and int(DestructibleProp.VisualKind.RUIN_WALL) == 2,
		"VisualKind giu nguyen gia tri (RUNE_PILLAR = 0)")

	for size in SIZES:
		var m := RunePillarMesh.build(size, 101)
		var bb := m.get_aabb()
		var hx := size.x * 0.5 + FIT_EPS
		var hz := size.z * 0.5 + FIT_EPS
		_check(bb.position.x >= -hx and bb.end.x <= hx and bb.position.z >= -hz and bb.end.z <= hz,
			"Hinh tru %s nam trong hop va ccham (aabb x %.3f..%.3f, z %.3f..%.3f)" % [str(size), bb.position.x, bb.end.x, bb.position.z, bb.end.z])
		_check(bb.position.y >= -FIT_EPS and bb.end.y <= size.y + FIT_EPS,
			"Chieu cao hinh tru %s <= prop_size.y (%.3f..%.3f)" % [str(size), bb.position.y, bb.end.y])
		_check(m.get_surface_count() == 2 and m.surface_get_name(0) == RunePillarMesh.SURFACE_STONE
			and m.surface_get_name(1) == RunePillarMesh.SURFACE_GLOW,
			"Tru %s co 2 surface stone + glow (%d)" % [str(size), m.get_surface_count()])
		var tris := _tri_count(m)
		_check(tris > 100 and tris <= MAX_TRIANGLES, "Tru %s co %d tam giac (<= %d)" % [str(size), tris, MAX_TRIANGLES])

	var a := RunePillarMesh.build(SIZES[0], 7)
	var b := RunePillarMesh.build(SIZES[0], 7)
	var c := RunePillarMesh.build(SIZES[0], 8)
	_check(_verts(a, 0) == _verts(b, 0) and _verts(a, 1) == _verts(b, 1), "Cung seed cho cung mesh (tai lap)")
	_check(_verts(a, 0) != _verts(c, 0) or _verts(a, 1) != _verts(c, 1), "Khac seed cho mesh khac")

	var w_lo := RunePillarMesh.width_at(0.5)
	var w_hi := RunePillarMesh.width_at(0.02)
	_check(w_lo > 0.5 and w_lo < 1.0 and is_equal_approx(w_hi, 1.0), "width_at hop ly (than %.2f, chan %.2f)" % [w_lo, w_hi])

	var cut := 3.0
	var low := RunePillarMesh.build(SIZES[0], 101, 0.0, cut)
	var high := RunePillarMesh.build(SIZES[0], 101, cut, SIZES[0].y, true)
	_check(absf(low.get_aabb().end.y - cut) < 0.01 and low.get_aabb().position.y >= -FIT_EPS,
		"Lat goc dung chieu cao cat %.2f (end.y = %.3f)" % [cut, low.get_aabb().end.y])
	var half_h := (SIZES[0].y - cut) * 0.5
	_check(high.get_aabb().position.y >= -half_h - 0.01 and high.get_aabb().end.y <= half_h + 0.01,
		"Lat dinh can giua quanh goc toa do (%.3f..%.3f, nua cao %.3f)" % [high.get_aabb().position.y, high.get_aabb().end.y, half_h])
	_check(_tri_count(low) < _tri_count(RunePillarMesh.build(SIZES[0], 101)), "Lat goc it tam giac hon tru day du")


func _collect_pillars() -> Array[DestructibleProp]:
	var out: Array[DestructibleProp] = []
	for n in get_nodes_in_group(&"destructible_prop"):
		var dp := n as DestructibleProp
		if dp != null and is_instance_valid(dp) and not dp.is_queued_for_deletion() \
				and dp.visual_kind == DestructibleProp.VisualKind.RUNE_PILLAR:
			out.append(dp)
	return out


func _check_in_world() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	for _i in 4:
		await physics_frame
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)

	var pillars := _collect_pillars()
	_check(pillars.size() == 6, "Map 1 co 6 RUNE_PILLAR (%d)" % pillars.size())
	if pillars.size() < 2:
		world.queue_free()
		await process_frame
		return

	var p0 := pillars[0]
	var shaft := p0.get_node("VisualRoot/RunePillar") as MeshInstance3D
	_check(shaft != null and shaft.mesh is ArrayMesh, "Than tru la mot MeshInstance3D RunePillar (ArrayMesh)")
	_check(shaft.mesh.surface_get_material(0) != null and shaft.mesh.surface_get_material(1) != null,
		"Hai surface da gan vat lieu")
	_check((shaft.mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo,
		"Vat lieu da dung mau dinh (chan toi dan)")

	# Vết nứt: tấm bát giác bám thân
	var kids_before := p0.get_node("VisualRoot").get_child_count()
	p0.apply_impact(10.0, p0.global_position + Vector3(0.0, 2.0, 3.0), 8.0, Color(1.0, 0.5, 0.2))
	var vr := p0.get_node("VisualRoot")
	_check(vr.get_child_count() == kids_before + 1, "Va cham nhe them dung 1 vet nut (%d -> %d)" % [kids_before, vr.get_child_count()])
	var mark := vr.get_child(vr.get_child_count() - 1) as MeshInstance3D
	var plate := mark.mesh as CylinderMesh if mark else null
	_check(plate != null and plate.radial_segments == RunePillarMesh.SIDES
		and plate.top_radius <= p0.prop_size.x * 0.5 * 1.2,
		"Vet nut la tam bat giac bam than (r = %.2f)" % (plate.top_radius if plate else -1.0))

	# Chẻ đôi: gốc và khối đổ mang mesh trụ
	var p1 := pillars[1]
	var cut_world_y := p1.global_position.y + 3.0
	var top := p1.cleave(Vector3(p1.global_position.x, cut_world_y, p1.global_position.z), Vector3(1.0, 0.0, 0.0))
	_check(top != null, "cleave() tra ve khoi do")
	if top != null:
		var tm := top._visual_mesh.mesh as ArrayMesh
		_check(tm != null and tm.get_surface_count() >= 1 and top._visual_mesh.material_override == null,
			"Khoi do mang mesh tru, material_override da go")
		var stump_mesh: ArrayMesh = null
		for n in p1._extra_nodes:
			if n is StaticBody3D:
				for ch in n.get_children():
					if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is ArrayMesh:
						stump_mesh = (ch as MeshInstance3D).mesh as ArrayMesh
		_check(stump_mesh != null and absf(stump_mesh.get_aabb().end.y - 3.0) < 0.02,
			"Goc tru la lat mesh tru cao 3.0 (end.y = %.3f)" % (stump_mesh.get_aabb().end.y if stump_mesh else -1.0))

	# Phá đồng thời cả 6 trụ: mảnh vỡ không vượt trần (reset dựng lại sân nên phải gom lại trụ)
	director.reset_encounter()
	for _i in 3:
		await physics_frame
	pillars = _collect_pillars()
	_check(pillars.size() == 6, "Sau reset van co 6 RUNE_PILLAR (%d)" % pillars.size())
	for p in pillars:
		p.shatter(p.global_position + Vector3(0.0, 1.0, 1.5), 11.0)
	for _i in 2:
		await physics_frame
	var debris := get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size()
	_check(debris > 0 and debris <= DestructibleProp.MAX_ACTIVE_DEBRIS,
		"Pha ca 6 tru giu manh vo <= MAX_ACTIVE_DEBRIS=%d (got %d)" % [DestructibleProp.MAX_ACTIVE_DEBRIS, debris])

	director.reset_encounter()
	for _i in 3:
		await physics_frame
	pillars = _collect_pillars()
	var restored := 0
	for p in pillars:
		if p.is_intact():
			restored += 1
	_check(restored == pillars.size(), "reset_encounter khoi phuc du 6 tru (%d/6)" % restored)

	world.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)
