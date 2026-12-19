extends SceneTree
## Nền chung cho test headless (`-s tests/<ten>_test.gd`): `_check` đếm lỗi vào `_failures` và in `FAIL: <msg>` ra stderr.
## Test muốn in thêm `PASS: <msg>` thì ghi đè `_prints_pass()`. Mã thoát vẫn do từng test tự `quit(...)`.

var _failures: int = 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
	elif _prints_pass():
		print("PASS: ", msg)


func _prints_pass() -> bool:
	return false
