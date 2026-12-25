# Prompt bàn giao: Redliner, phiên tiếp theo (viết 2026-12-25)

Repo `halo07-pixel/redliner` (Godot 4.7.2, GDScript). Giao tiếp tiếng Việt, ngắn, thẳng, phản biện khi cần, không khen xã giao.

## Đọc trước
`docs/handover.md`, `docs/interfaces.md`, `README.md`, `GEMINI.md`. Tài liệu mới nhất nằm trên nhánh `feature/void-boss`: `git fetch origin && git switch feature/void-boss`.

## Quy trình
Phân tích và đề xuất (không code) → chờ tôi duyệt rõ → nhánh `feature/<tên>` → test + ảnh → cập nhật `docs/handover.md` → chỉ gộp `main` khi tôi nói "gộp". Mỗi đợt xong thì báo ngắn rồi dừng. "Continue / tiếp tục" không phải là duyệt đề xuất mới.

## Quy tắc khóa
- Không đổi va chạm Player–Boss, `Player.collision_mask = 1`, `Ground.collision_layer = 17`. Đổi mask/layer/enum phải báo trước, liệt kê trước và sau.
- Không đổi chữ ký public cũ (chỉ thêm, ghi vào `interfaces.md`). FX chỉ nghe signal.
- `MAX_ACTIVE_DEBRIS = 48`. GDScript < 1200 dòng, `boss.gd` tối đa 1500 (đang khoảng 1450: phần mới của Boss viết ở file riêng).
- Không commit `.uid`, `.import`, file Godot; không sửa tay `.glb`; không hạ ngưỡng test cho qua (đổi test thì nêu cũ → mới và lý do).
- Test mới/sửa phải kiểm ngược: cố ý phá code thì test phải trượt.
- Không khẳng định cảm giác chơi từ test headless. Ảnh phải ghi rõ renderer.

## Trạng thái
- `main`: map Hỗn Chiến 75 m, khoảnh khắc kết trận, chuỗi hợp thể (đã gộp 2026-12-25).
- `feature/void-boss` (chờ tôi chơi thử rồi "gộp"): đợt 3/3, Hư Không Khôi. Kế hoạch "Boss hợp thể" xong.

## Việc tiếp theo
1. Hỏi tôi kết quả chơi thử Hư Không Khôi: khó/dễ (1800 máu), chiêu hút có né được không, Boss có rõ trên sân tím không, FPS. Ổn và tôi nói "gộp" thì gộp.
2. Chỉnh cân bằng theo phản hồi trước khi nghĩ tới tính năng mới.

## Còn ngỏ
Chưa có phản hồi chơi thật cho các đợt Boss, lướt, viền đỏ; chưa đo FPS; `map1_m1_1a_test` từng trượt chập chờn; đĩa viền sân vẫn che vật liệu sàn riêng.

## Môi trường cloud
Godot 4.7.2 tải từ GitHub `godotengine/godot-builds` vào `/tmp` (không commit). Sau đổi nhánh chạy `--import`. Cả bộ test mất khoảng 10 phút, chạy nền. Forward+ cần `mesa-vulkan-drivers libvulkan1` + `xvfb-run`, `--rendering-method forward_plus --audio-driver Dummy`.
