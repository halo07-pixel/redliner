extends SceneTree
## Test WardModel (kết giới hấp thụ sát thương, layer, cung chắn). Chạy: godot --headless -s tests/ward_model_test.gd

var _failures: int = 0


func _initialize() -> void:
	_test_levels()
	_test_absorb()
	_test_layers()
	_test_time_and_upgrade()
	_test_arc()
	print("WardModel test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _test_levels() -> void:
	_check(WardModel.layers_for(1) == 1 and WardModel.layers_for(2) == 3 and WardModel.layers_for(3) == 7, "so layer theo cap 1/3/7")
	_check(WardModel.absorb_for(1) == 40.0 and WardModel.absorb_for(2) == 90.0 and WardModel.absorb_for(3) == 160.0, "hap thu theo cap")
	_check(WardModel.duration_for(1) == 5.0 and WardModel.duration_for(2) == 7.0 and WardModel.duration_for(3) == 9.0, "thoi gian theo cap")
	_check(WardModel.layers_for(9) == 7 and WardModel.layers_for(0) == 1, "cap ngoai khoang bi kep")
	_check(is_equal_approx(WardModel.layer_hp_for(3), 160.0 / 7.0) and is_equal_approx(WardModel.layer_hp_for(2), 30.0), "luong hap thu chia deu cac layer")
	_check(WardModel.art_indices(1).size() == 1 and WardModel.art_indices(2).size() == 3 and WardModel.art_indices(3) == [0, 1, 2, 3, 4, 5, 6], "cap 3 dung du bay hinh ward_0..6")
	var l2 := WardModel.art_indices(2)
	_check(l2[0] < l2[1] and l2[1] < l2[2] and l2[2] <= 6 and l2[0] >= 0, "cap 2 chon 3 hinh khac nhau")
	_check(WardModel.layer_depth(0) == 0.0 and is_equal_approx(WardModel.layer_depth(1), WardModel.LAYER_GAP), "layer xep song song moi lop ~0.2 m")
	_check(WardModel.LAYER_GAP > 0.15 and WardModel.LAYER_GAP < 0.3, "khoang cach layer ~0.2 m")


func _test_absorb() -> void:
	var w := WardModel.new(1)
	_check(w.active() and w.remaining_ratio() == 1.0 and w.layers_left() == 1, "cap 1 moi dung: day, 1 layer")
	var overflow := w.absorb(10.0)
	_check(overflow == 0.0 and is_equal_approx(w.hp, 30.0) and w.layers_left() == 1, "hap thu tron 10, van 1 layer")
	overflow = w.absorb(35.0)
	_check(is_equal_approx(overflow, 5.0) and w.broken and not w.active(), "vo: phan du 5 di qua")
	_check(w.absorb(5.0) == 5.0 and w.layers_left() == 0, "da vo thi khong hap thu")
	_check(w.absorb(-3.0) == 0.0, "sat thuong am khong lam gi")


func _test_layers() -> void:
	var w := WardModel.new(3)  # 160 / 7 layer = 22,857 mỗi layer
	_check(w.layers_left() == 7, "cap 3 day 7 layer")
	w.absorb(20.0)
	_check(w.layers_left() == 7, "con 140 > 6 layer, 20 chua vo layer nao (%d)" % w.layers_left())
	w.absorb(10.0)  # 130 còn lại -> 130 / 22,857 = 5,69 -> 6 layer
	_check(w.layers_left() == 6, "vo layer ngoai cung truoc (%d)" % w.layers_left())
	w.absorb(60.0)  # 70 còn lại -> 3,06 -> 4 layer
	_check(w.layers_left() == 4, "tiep tuc vo tung layer (%d)" % w.layers_left())
	w.absorb(60.0)  # 10 còn lại -> 1 layer
	_check(w.layers_left() == 1, "con it van con 1 layer (%d)" % w.layers_left())
	_check(w.layer_broken_count(7) == 6, "so layer da vo = 6")
	var overflow := w.absorb(30.0)
	_check(is_equal_approx(overflow, 20.0) and w.layers_left() == 0 and w.broken, "vo het: phan du 20 di xuyen qua")

	var two := WardModel.new(2)  # 90 / 3 = 30 mỗi layer
	two.absorb(31.0)
	_check(two.layers_left() == 2, "cap 2: 31 vo dung 1 layer (%d)" % two.layers_left())
	two.absorb(30.0)
	_check(two.layers_left() == 1, "cap 2: 61 con 1 layer (%d)" % two.layers_left())


func _test_time_and_upgrade() -> void:
	var t := WardModel.new(2)
	t.tick(6.9)
	_check(t.active() and not t.expired, "chua het gio")
	t.tick(0.2)
	_check(t.expired and not t.active() and t.layers_left() == 0, "het gio")
	_check(t.absorb(10.0) == 10.0, "het gio thi khong hap thu")

	var up := WardModel.new(1)
	up.absorb(30.0)
	up.upgrade(3)
	_check(up.level == 3 and up.hp == 160.0 and up.time_left == 9.0 and up.layers_left() == 7, "gia co len cap 3: day lai, du 7 layer")
	up.upgrade(2)
	_check(up.level == 3, "khong ha cap")
	var gone := WardModel.new(1)
	gone.absorb(999.0)
	gone.upgrade(3)
	_check(gone.level == 1 and not gone.active(), "da vo thi khong gia co")


func _test_arc() -> void:
	var front := Vector3(0, 0, -1)
	_check(WardModel.ARC_HALF_DEG == 70.0, "cung chan nua goc 70 do")
	_check(WardModel.arc_blocks(Vector3(0, 0, -1), front), "don tu chinh dien thi chan")
	_check(WardModel.arc_blocks(Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(69.0)), front), "lech 69 do van chan")
	_check(not WardModel.arc_blocks(Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(72.0)), front), "lech 72 do di xuyen")
	_check(not WardModel.arc_blocks(Vector3(1, 0, 0), front), "don tu suon di xuyen")
	_check(not WardModel.arc_blocks(Vector3(0, 0, 1), front), "don tu sau lung di xuyen")
	_check(WardModel.arc_blocks(Vector3(0, 5, -0.2), front) == true, "don ngay tren dau, gan chinh dien: chan")
	_check(WardModel.arc_blocks(Vector3(0.0, 0.0, 0.0), front), "khong biet huong thi coi nhu chinh dien")
	_check(WardModel.arc_blocks(Vector3(3, 2, -3), front), "do cao khong lam lech cung (chi xet mat phang ngang)")
	var east := Vector3(1, 0, 0)
	_check(WardModel.arc_blocks(Vector3(1, 0, 0), east) and not WardModel.arc_blocks(Vector3(-1, 0, 0), east), "cung xoay theo huong nhin")


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
