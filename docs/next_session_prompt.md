# Prompt bàn giao: Redliner, làm Đại kiếm đợt A (viết 2026-12-27)

Repo `halo07-pixel/redliner` (Godot 4.7.2, GDScript). Giao tiếp tiếng Việt, ngắn, thẳng, phản biện khi cần, không khen xã giao.

## Đọc trước
`docs/handover.md`, `docs/interfaces.md`, `README.md`, `GEMINI.md`, skill phù hợp trong `.agents/skills/`.

## Việc được giao: Đợt A (ĐÃ DUYỆT, làm luôn)
Nhánh `feature/greatsword-air-guard` từ `main`. Số dưới đây là ước lượng, để thành hằng số đặt tên.

1. **Nhảy chém**: đang khoá mục tiêu ở trên cao, `Space` rồi `Q` thì phóng tới. Tầm ngang 10 m, cao 7 m, bay 0,45 s, chém một nhát rồi rơi. 30 thể lực, mỗi lần rời đất dùng một lần. Đại kiếm vẫn KHÔNG bay. Không có mục tiêu khoá trên cao thì `Q` giữ như cũ.
2. **Hạ Thiên Khôi**: trúng 2 nhát nhảy chém thì nó rơi xuống 3 s để xả combo. Nó đang lượn từ 4,4 m (`AERIAL_CRUISE_HEIGHT`, `scripts/enemy/boss.gd`). `boss.gd` gần trần 1500 dòng: kiểm `wc -l`, phần mới nên ở file riêng.
3. **Đỡ kiếm (`F`)**: 0,2 s đầu là parry, đỡ đúng thì mở riposte. Giữ tiếp là đỡ thường: chỉ chắn phía trước, vẫn mất một phần máu. Tốn thể lực, không tốn mana. KHÔNG dựng kết giới, không vòng phép, không dùng lại hiệu ứng phép. Gậy giữ nguyên `F` cũ (`scripts/spell/ward/ward_caster.gd`).
4. **Khoá `E` và ẩn 5 ô phép + ô `F` phép trên HUD** khi cầm đại kiếm (`scripts/combat/kinetic_grasp.gd`, `scripts/ui/`). Đổi vũ khí thì hiện lại.

Chưa chốt, bạn chọn mặc định hợp lý rồi ghi rõ trong báo cáo: riposte đánh ra đòn gì và cửa sổ bao lâu; tỉ lệ sát thương lọt khi đỡ thường; giá thể lực của đỡ; đạn và đòn diện rộng nào đỡ được. Phải hỏi trước nếu cần đổi mask/layer/enum hoặc chữ ký public cũ.

## Chưa duyệt, KHÔNG làm
- **B**: tụ lực (cú bổ chậm), chém đà ra từ chạy bứt (trượt 2-3 m).
- **C**: bụi, tia lửa, âm thanh lướt; dư ảnh xám có kiếm (đang màu xanh, không kiếm); dáng chạy bứt riêng.
- **D**: Nộ + 2 kỹ năng (chém xoay, lao đâm; phím 1-2).

## Quy trình
Test + ảnh Forward+ → cập nhật `docs/handover.md`, `docs/interfaces.md`, `README.md` → báo ngắn rồi dừng. Chỉ gộp `main` hoặc push khi tôi nói. "Continue / tiếp tục" không phải là duyệt đợt mới. Tài liệu MD mới chỉ tạo khi tôi yêu cầu.

## Quy tắc khoá
- Không đổi va chạm Player–Boss, `Player.collision_mask = 1`, `Ground.collision_layer = 17`. Đổi mask/layer/enum phải báo trước, liệt kê trước và sau.
- Không đổi chữ ký public cũ (chỉ thêm, ghi vào `interfaces.md`). FX và audio chỉ nghe signal.
- `MAX_ACTIVE_DEBRIS = 48`. GDScript < 1200 dòng, `player.gd` và `boss.gd` tối đa 1500.
- Không commit `.uid`, `.import`, file Godot, FBX Mixamo thô; không sửa tay `.glb`; giữ X Bot.
- Không hạ ngưỡng test cho qua (đổi test thì nêu cũ → mới và lý do). Test mới/sửa phải kiểm ngược.
- Không khẳng định cảm giác chơi từ headless. Ảnh ghi rõ renderer.

## Trạng thái
- `main`: đại kiếm đã có dáng đứng/chạy/lướt, combo 3 đòn, vệt chém nặng, lướt bứt + chạy bứt. 92/92 test đạt ngày 2026-12-27.
- TẠM: `max_stamina = 999` trong `scenes/player/player.tscn` (trả về 100 trước khi cân bằng). Vì vậy giá thể lực của đợt A không cảm nhận được khi chơi thử.

## Còn ngỏ
- Đại kiếm CHƯA ai chơi tay, CHƯA đo FPS, CHƯA nghe âm thanh. Nếu người dùng báo lướt 6 m hoặc chạy bứt 11,5 m/s sai thì sửa trước đợt A.
- Impact frame của đòn kết nổ cả khi chém hụt (đề xuất: chỉ khi trúng, chưa được trả lời).
- Chạy bứt chỉ tua nhanh clip chạy, có thể trượt chân.
- Lỗi log `"material" is null` khi render llvmpipe có sẵn từ trước.

## Môi trường cloud
Godot 4.7.2 tải từ GitHub `godotengine/godot-builds` vào `/tmp` (không commit). Sau đổi nhánh chạy `--import`. Cả bộ test mất khoảng 10 phút, chạy nền. Forward+ cần `mesa-vulkan-drivers libvulkan1` + `xvfb-run`, `--rendering-method forward_plus --audio-driver Dummy`.
