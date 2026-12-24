# Prompt bàn giao: Redliner, phiên tiếp theo (viết 2026-12-25)

Repo `halo07-pixel/redliner` (Godot 4.7.2, GDScript). Giao tiếp tiếng Việt, ngắn, thẳng, phản biện khi cần, không khen xã giao.

## Đọc trước
`docs/handover.md`, `docs/interfaces.md`, `README.md`, `GEMINI.md`. Tài liệu mới nhất nằm trên nhánh `feature/raid-map`, chưa có trên `main`: `git fetch origin && git switch feature/raid-map`.

## Quy trình
Phân tích và đề xuất (không code) → chờ tôi duyệt rõ → nhánh `feature/<tên>` → test + ảnh → cập nhật `docs/handover.md` → chỉ gộp `main` khi tôi nói "gộp". Mỗi đợt xong thì báo ngắn rồi dừng. "Continue / tiếp tục" không phải là duyệt đề xuất mới.

## Quy tắc khóa
- Không đổi va chạm Player–Boss, `Player.collision_mask = 1`, `Ground.collision_layer = 17`. Đổi mask/layer/enum phải báo trước, liệt kê trước và sau.
- Không đổi chữ ký public cũ (chỉ thêm, ghi vào `interfaces.md`). FX chỉ nghe signal.
- `MAX_ACTIVE_DEBRIS = 48`. GDScript < 1200 dòng, `boss.gd` tối đa 1500 (đang 1432: phần mới của Boss viết ở file riêng).
- Không commit `.uid`, `.import`, file Godot; không sửa tay `.glb`; không hạ ngưỡng test cho qua (đổi test thì nêu cũ → mới và lý do).
- Test mới/sửa phải kiểm ngược: cố ý phá code thì test phải trượt.
- Không khẳng định cảm giác chơi từ test headless. Ảnh phải ghi rõ renderer.

## Trạng thái
- `main` (`94d4b69`): 3 Boss, Hỗn Chiến, lướt, phản hồi khi bị đánh, vệt báo xung phong.
- `feature/raid-map` (chờ tôi chơi thử rồi "gộp"): map Hỗn Chiến 75 m (đợt 1/3 của Boss hợp thể), sửa capsule dùng chung giữa 3 Boss, sửa Boss kẹt chân thềm. 81/81 test lúc hoàn thành đợt.

## Việc tiếp theo, theo thứ tự
1. Hỏi tôi kết quả chơi thử Hỗn Chiến (sân có quá rộng không; trận có quá khó sau khi sửa kẹt không). Ổn và tôi nói "gộp" thì gộp.
2. "Khoảnh khắc kết trận" (CHƯA duyệt): trễ bảng thắng ~1.5 s / thua ~1 s, khựng và đẩy camera ở đòn kết liễu, bảng thua ghi % máu Boss còn lại, `R` đấu lại.
3. Đợt 2 Boss hợp thể (kế hoạch đã chốt): xác nằm lại, con thứ 3 gục thì cả 3 phân rã cùng lúc, bay vào tâm, hợp thể; trời/sương/đuốc/rune đổi sang tím trong ~4 s (chỉ đổi màu, KHÔNG dựng lại địa hình). Bất tử trong đoạn này, bỏ qua được, hồi đầy máu và mana; chết thì làm lại từ lúc hợp thể.
4. Đợt 3: Hư Không Khôi (tím, viền hư không trên thân, chiêu gom từ 3 con + 1 chiêu hút vào tâm; dùng model sẵn). Vùng báo đòn giữ đỏ sáng, không phủ hiệu ứng toàn màn hình.

## Còn ngỏ
Chưa có phản hồi chơi thật cho các đợt Boss, Hỗn Chiến, lướt, viền đỏ; chưa đo FPS; `map1_m1_1a_test` từng trượt chập chờn; đĩa viền sân vẫn che vật liệu sàn riêng.

## Môi trường cloud
Godot 4.7.2 tải từ GitHub `godotengine/godot-builds` vào `/tmp` (không commit). Sau đổi nhánh chạy `--import`. Cả bộ test mất khoảng 10 phút, chạy nền. Forward+ cần `mesa-vulkan-drivers libvulkan1` + `xvfb-run`, `--rendering-method forward_plus --audio-driver Dummy`.
