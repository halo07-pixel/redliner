extends SceneTree
## Test hàm thuần cảm giác tốc độ khi bay (FlightFeel), vignette theo tốc độ (LightingRig) và
## tiếng gió (FlightAudio). Không cần cảnh.
## Chạy: godot --headless -s tests/flight_feel_test.gd

const DT := 1.0 / 60.0

var _failures: int = 0


func _initialize() -> void:
	_test_fov_curve()
	_test_fov_cap()
	_test_camera_lag()
	_test_intensity_and_follow()
	_test_flicker()
	_test_spiral()
	_test_vignette()
	_test_audio()
	print("Flight feel test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_fov_curve() -> void:
	_check(FlightFeel.fov_for_speed(0.0) == 0.0, "dung yen: khong gian FOV")
	_check(is_equal_approx(FlightFeel.fov_for_speed(9.0), 6.0), "bay ngang 9 m/s: +6")
	_check(is_equal_approx(FlightFeel.fov_for_speed(14.0), 16.0), "giu Q 14 m/s: +16")
	_check(is_equal_approx(FlightFeel.fov_for_speed(18.0), 24.0), "dinh luot 18 m/s: +24")
	_check(is_equal_approx(FlightFeel.fov_for_speed(40.0), 24.0), "vuot toc do luot thi giu +24")
	_check(FlightFeel.fov_for_speed(-5.0) == 0.0, "toc do am khong the am FOV")
	var mid := FlightFeel.fov_for_speed(11.5)
	_check(mid > 6.0 and mid < 16.0, "giua 9 va 14 thi noi suy: %s" % mid)
	var last := -1.0
	var rising := true
	for i in 41:
		var fov := FlightFeel.fov_for_speed(i * 0.5)
		rising = rising and fov >= last
		last = fov
	_check(rising, "FOV khong bao gio giam khi toc do tang")


func _test_fov_cap() -> void:
	_check(is_equal_approx(FlightFeel.total_fov(75.0, 0.0, 0.0, 6.0, 0.0), 81.0), "duoi tran: cong thang")
	# Lướt (+24) cộng zoom bắn cấp 3 (+7 × 1,4) cộng nước rút và rung: phải bị chặn ở trần.
	var worst := FlightFeel.total_fov(75.0, 8.0, 9.8, 24.0, 6.0)
	_check(worst == FlightFeel.FOV_TOTAL_MAX, "tong FOV bi chan o tran: %s" % worst)
	_check(FlightFeel.total_fov(75.0, 0.0, -90.0, 0.0, 0.0) == FlightFeel.FOV_TOTAL_MIN, "zoom vao qua tay bi chan o san")
	_check(FlightFeel.FOV_TOTAL_MAX <= 100.0, "tran khong qua 100")


func _test_camera_lag() -> void:
	_check(FlightFeel.lag_for_speed(0.0) == 0.0, "dung yen: khong lui")
	_check(is_equal_approx(FlightFeel.lag_for_speed(14.0), 1.5), "14 m/s: lui toi da 1,5 m")
	_check(is_equal_approx(FlightFeel.lag_for_speed(30.0), 1.5), "nhanh hon nua van khong qua 1,5 m")
	var half := FlightFeel.lag_for_speed(7.0)
	_check(is_equal_approx(half, 0.75), "7 m/s: lui nua duong")
	_check(FlightFeel.camera_back(1.5, FlightFeel.DASH_KICK) == FlightFeel.LAG_TOTAL_MAX, "lui + giat bi chan o tran 2,2 m")
	_check(FlightFeel.camera_back(0.5, 0.0) == 0.5 and FlightFeel.camera_back(-1.0, 0.0) == 0.0, "khong lui am")
	var kick := FlightFeel.DASH_KICK
	for i in 18:  # 0,3 giây
		kick = FlightFeel.decay_kick(kick, DT)
	_check(kick < FlightFeel.DASH_KICK * 0.07, "cu giat luot duoi kip sau ~0,3 s: %s" % kick)
	_check(FlightFeel.decay_kick(0.5, DT) < 0.5 and FlightFeel.decay_kick(0.0, DT) == 0.0, "giat chi giam")


func _test_intensity_and_follow() -> void:
	_check(FlightFeel.intensity_for_speed(0.0) == 0.0 and FlightFeel.intensity_for_speed(3.0) == 0.0, "cham: cuong do 0")
	_check(FlightFeel.intensity_for_speed(18.0) == 1.0 and FlightFeel.intensity_for_speed(99.0) == 1.0, "luot: cuong do 1")
	_check(FlightFeel.intensity_for_speed(14.0) > FlightFeel.intensity_for_speed(9.0), "nhanh hon thi manh hon")
	var up := FlightFeel.follow(0.0, 10.0, 8.0, 2.0, DT)
	var down := FlightFeel.follow(10.0, 0.0, 8.0, 2.0, DT)
	_check(up > 0.0 and up < 10.0, "tang: tien ve dich nhung chua toi")
	_check(10.0 - down < up, "giam cham hon tang (rate_down < rate_up)")
	var v := 0.0
	for i in 600:
		v = FlightFeel.follow(v, 6.0, 8.0, 2.0, DT)
	_check(absf(v - 6.0) < 0.001, "hoi tu ve dich")
	# Độc lập tốc độ khung: 1 bước 1/30 giây = 2 bước 1/60 giây.
	var one := FlightFeel.follow(0.0, 1.0, 5.0, 5.0, 1.0 / 30.0)
	var two := FlightFeel.follow(FlightFeel.follow(0.0, 1.0, 5.0, 5.0, DT), 1.0, 5.0, 5.0, DT)
	_check(absf(one - two) < 0.0001, "khong phu thuoc toc do khung")


func _test_flicker() -> void:
	_check(FlightFeel.flicker_alpha(5.0, 0.1) == 1.0 and FlightFeel.flicker_alpha(2.01, 0.1) == 1.0, "con tren 2 s: sang deu")
	var dark := false
	var bright := false
	for i in 120:
		var a := FlightFeel.flicker_alpha(1.0, i * DT)
		dark = dark or a == FlightFeel.FLICKER_LOW
		bright = bright or a == 1.0
	_check(dark and bright, "con duoi 2 s: chap chon (co ca toi va sang)")


func _test_spiral() -> void:
	var forward := Vector3(0.0, 0.0, -1.0)
	for angle in [0.0, 1.0, 2.5, 4.0]:
		var o := FlightFeel.spiral_offset(angle, forward, 0.55)
		_check(is_equal_approx(o.length(), 0.55), "vong xoan dung ban kinh (goc %s)" % angle)
		_check(absf(o.dot(forward)) < 0.0001, "vong xoan vuong goc huong bay (goc %s)" % angle)
	var diagonal := FlightFeel.spiral_offset(1.3, Vector3(1.0, 1.0, -1.0), 0.4)
	_check(absf(diagonal.dot(Vector3(1.0, 1.0, -1.0).normalized())) < 0.0001, "huong cheo van vuong goc")
	var straight_up := FlightFeel.spiral_offset(0.7, Vector3.UP, 0.4)
	_check(is_equal_approx(straight_up.length(), 0.4) and absf(straight_up.y) < 0.0001, "bay thang len khong suy bien")
	var still := FlightFeel.spiral_offset(0.7, Vector3.ZERO, 0.4)
	_check(is_equal_approx(still.length(), 0.4), "dung yen van co vong (huong mac dinh)")


func _test_vignette() -> void:
	var rest := LightingRig.vignette_for_speed(0.0)
	var full := LightingRig.vignette_for_speed(1.0)
	_check(is_equal_approx(rest.x, LightingRig.VIGNETTE_STRENGTH) and is_equal_approx(rest.y, LightingRig.VIGNETTE_INNER), "cham: vignette nhu cu")
	_check(full.x > rest.x, "nhanh thi vignette dam hon")
	_check(full.y < rest.y, "nhanh thi vignette lan vao gan tam hon")
	_check(LightingRig.vignette_for_speed(5.0) == full and LightingRig.vignette_for_speed(-1.0) == rest, "cuong do bi chan 0..1")
	_check(full.x <= 0.8, "van khong den qua 0,8")


func _test_audio() -> void:
	_check(FlightAudio.pitch_for(1.0) > FlightAudio.pitch_for(0.0), "gio cao dan theo toc do")
	_check(FlightAudio.volume_for(1.0) > FlightAudio.volume_for(0.0), "gio to dan theo toc do")
	_check(FlightAudio.pitch_for(9.0) == FlightAudio.pitch_for(1.0), "pitch bi chan o cuong do 1")
	var wind := FlightAudio.make_wind_loop(0.5)
	var expected := int(0.5 * FlightAudio.MIX_RATE) - int(FlightAudio.WIND_CROSSFADE * FlightAudio.MIX_RATE)
	_check(wind.data.size() == expected * 2, "tieng gio: do dai mau dung (%d byte)" % wind.data.size())
	_check(wind.loop_mode == AudioStreamWAV.LOOP_FORWARD and wind.loop_end == expected, "tieng gio lap lai tron ven")
	var burst := FlightAudio.make_dash_burst(0.2)
	_check(burst.data.size() == int(0.2 * FlightAudio.MIX_RATE) * 2, "no luot: do dai mau dung")
	_check(burst.loop_mode == AudioStreamWAV.LOOP_DISABLED, "no luot khong lap")
	var loud := false
	for i in range(0, wind.data.size(), 2):
		if absi(wind.data.decode_s16(i)) > 2000:
			loud = true
			break
	_check(loud, "tieng gio khong bi cam")


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
