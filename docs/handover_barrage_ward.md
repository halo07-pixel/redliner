# Bàn giao: Vạn Pháp Trận (phép 2) và Thất Tinh Kết Giới (phòng thủ phím F)

Người giao: phiên A. Nhánh làm việc: `feature/barrage-ward-art` (đã push, chưa gộp vào main).
Đọc trước: `CLAUDE.md` của người dùng (quy trình 5 bước, bắt buộc), `docs/interfaces.md`, `README.md`.

## 1. Trạng thái hiện tại (giai đoạn 1 xong bản đầu, CẦN LÀM LẠI THEO MỤC 2 VÀ 3)

Đã có trên nhánh, chỉ là file mới, chưa nối vào game:
- `tools/make_barrage_art.py` sinh `assets/spell/barrage_0..3.png` (vòng nhỏ 5-8 cánh) và `ward_0..6.png` (bảy hình kết giới). Dùng `Canvas` của `tools/make_spell_art.py` (kênh R nét sắc, G quầng gần, B quầng rộng).
- Shader `shaders/barrage_circle.gdshader` (instance uniform `reveal`, `flash`, `spin`, `seed`) và `shaders/ward_shell.gdshader`.
- `scripts/spell/art_textures.gd` (nạp texture kèm mipmap lúc chạy vì file .import không nằm trong repo).
- `scripts/spell/barrage/barrage_plan.gd` + `barrage_rig.gd`; `scripts/spell/ward/ward_model.gd`, `barrier.gd`, `ward_rig.gd`.
- Cảnh xem thử `scenes/dev/barrage_preview.tscn`, `ward_preview.tscn` (có chế độ `-- auto` chụp ảnh qua biến môi trường `SHOT`), `scripts/dev/spell_stage.gd`.
- Test: `tests/barrage_plan_test.gd`, `ward_model_test.gd`, `barrier_test.gd` (đều đạt ở bản đầu).

Bản đầu bị người dùng chê: Vạn Pháp Trận thiếu chiều sâu, khiên là quả cầu có vòng dưới chân. Làm lại theo dưới đây.

## 2. Vạn Pháp Trận: đặc tả đã duyệt

Phép tầng 3, mana 60, hồi chiêu 12 s, RUNE 6-8 chữ, `ready_hold` bật (nhập xong chờ ngắm, bấm lại phím để xả). Màu xanh trắng băng.

**Vòng lớn sau lưng (mới):** một vòng phép khổng lồ đứng thẳng sau lưng, mặt quay ra phía trước, cao ngang người, đường kính ~5 / 7 / 9 m theo cấp. Hoa văn gốc mới `barrage_grand.png` (thêm vào `make_barrage_art.py`): nhiều lớp vòng đồng tâm xoay ngược chiều, cách nhau vài chục cm theo trục sâu để có độ dày 3D, cấp cao thêm lớp và sáng hơn, vài hạt sáng trôi quanh. Mọc đầu tiên, theo hướng nhân vật, **đứng yên ở sau lưng khi vòng nhỏ bay đi**, tan sau khi đợt bắn kết thúc.

**Vòng nhỏ:** số vòng 8 / 16 / 28 theo cấp, mọc theo cấp như bản đầu (đúng ý người dùng, giữ). Bố trí tránh vùng sau lưng (để lộ vòng lớn), chia ba lớp độ sâu gần / giữa / xa (khác cỡ, độ sáng). Khi chờ, mỗi vòng **xoay đều tại chỗ trong mặt phẳng của nó**, không trôi nhấp nhô, gắn theo nhân vật.

**Xả (sau mini game và bấm lại phím):**
1. Từng vòng nhỏ lần lượt tách khỏi nhân vật (cách nhau 0,04-0,09 s), **xoay mặt phẳng hướng vào kẻ địch** (~0,15 s).
2. Bay truy đuổi theo quỹ đạo cong, tốc độ quay hướng có giới hạn (không dính tuyệt đối).
3. Vào tầm ~6-8 m quanh mục tiêu thì dừng lơ lửng, vẫn hướng mặt vào địch, bắn một mũi tia từ tâm vòng.

**Độ chính xác (KHÔNG chắc 100%):** mũi tia là đạn thật, kiểm va chạm với `Hurtbox`; trượt thì bay qua. Sai số hướng ngắm ±8° / ±5° / ±3° theo cấp, kèm chút dự đoán đường đi của địch. Kỳ vọng trúng ~55% / 70% / 85% (khởi điểm, chỉnh sau khi chơi thử). Sát thương mỗi mũi 7 / 8 / 8 (nhân `SPELL_DAMAGE` của Loadout như phép 1). Không dùng hit-stop từng mũi (28 phát sẽ giật).

## 3. Thất Tinh Kết Giới: đặc tả đã duyệt

- **Chỉ chắn một hướng:** một vòng phép thẳng đứng trước mặt nhân vật (cách ~1,2 m, đường kính ~2,4 m), hướng theo hướng nhìn của camera/nhân vật.
- **Bỏ hẳn** vỏ cầu và mọi vòng nằm ngang, **không có vòng phép dưới chân**.
- **Cấp cao thêm layer:** cấp 1 = 1 vòng, cấp 2 = 3 layer, cấp 3 = 7 layer (đủ bảy hình `ward_0..6`). Layer xếp song song theo chiều sâu (~0,2 m), xoay ngược chiều nhau.
- **Vỡ từng layer:** lượng hấp thụ tổng 40 / 90 / 160 chia đều các layer; layer ngoài cùng vỡ trước (bung mảnh). Phần sát thương dư khi vỡ hết đi xuyên qua.
- **Cung chắn:** chỉ chặn đòn từ cung ~±70° phía trước. Đòn từ sườn / sau lưng đi xuyên, nhân vật bị đẩy lùi như thường. Chỉ chặn đẩy lùi với đòn thật sự bị chặn. Hướng đòn lấy từ vị trí `source` (nếu có), không thì từ `impulse`.
- Phản hồi trúng đòn: gợn sóng trên mặt vòng tại điểm trúng, layer gần nhất chớp sáng.
- Giữ nguyên: mana 25, hồi chiêu 8 s tính từ lúc hết/vỡ, thời gian 5 / 7 / 9 s, dựng cấp 1 ngay khi bấm F rồi gõ RUNE 2-3 chữ để gia cố lên cấp 2/3, F hủy phép đang niệm (không hoàn mana), không dùng khi ngã / ragdoll / lăn. Khung bất tử khi lăn vẫn ưu tiên (không tốn kết giới).

## 4. Việc cần làm, theo thứ tự

**Giai đoạn 1b (chỉ file của giai đoạn 1, không đụng file của phiên khác):**
1. Test trước (TDD) rồi sửa `barrage_plan.gd` (vùng bố trí tránh sau lưng, lớp độ sâu, sai số theo cấp, tầm dừng), `ward_model.gd` (layer 1/3/7, vỡ từng layer), `barrier.gd` (cung chắn theo hướng; chữ ký đề xuất `intercept(damage, from_position, facing)`).
2. Thêm `barrage_grand.png` vào `make_barrage_art.py`; sinh lại ảnh.
3. Viết lại `barrage_rig.gd` (vòng lớn, vòng nhỏ xoay, truy đuổi, đạn thật) và `ward_rig.gd` (một mặt phẳng nhiều layer).
4. Sửa hai cảnh xem thử; chụp ảnh bằng `-- auto` và xvfb (`--rendering-driver opengl3`); người dùng chạy thật trên máy (RTX 3050, Forward+) để chỉnh màu / độ dày.

**Giai đoạn 2 (CHỈ sau khi B gộp M5/M6; hỏi người dùng trước, vì đụng file của B):**
- `SpellSkill`: thêm loại hiệu ứng BARRAGE (hoặc trường tương đương) và `data/skills/` cho Vạn Pháp Trận, thay `arcane_barrage_lite.tres` (nhớ cập nhật `tests/spell_test.gd`, `scripts/dev/challenge_preview.gd` đang tham chiếu file này).
- `SpellCaster`: nhánh bắn BARRAGE dùng `BarrageRig`, `ready_hold`; ô phòng thủ F riêng (action `defense` trong `project.godot`, không thuộc `skill_1..5`).
- `Hurtbox`: gọi `Barrier.intercept` trước `health.take_damage` (thêm thuộc tính tùy chọn, boss không gán); `Player.apply_hit` bỏ đẩy lùi khi khiên chặn.
- `player.tscn`: thêm `Barrier`, `WardRig`; HUD ô F.
- `KeyPool` (phiên B): thêm `KEY_C` vào `DEFAULT_KEYS`, thêm `KEY_F` vào `FORBIDDEN_KEYS`, sửa thông báo trong `rune_sequence.gd`, comment `spell_skill.gd`, `tests/rune_sequence_test.gd`.
- Cập nhật `README.md` (phím F, mô tả phép) và `docs/interfaces.md`.

## 5. Quy tắc bắt buộc

- Quy trình 5 bước trong `CLAUDE.md`: đề xuất (không code) -> chờ duyệt -> làm trên nhánh `feature/...` -> chờ lệnh gộp -> gộp. **Trước khi tạo bất kỳ thứ gì phải hỏi người dùng.** Không push `main`.
- Trả lời tiếng Việt, báo cáo ngắn. Hằng số có tên, file < 800 dòng, không thêm code vào `spell_rig.gd` (648 dòng).
- File `.import` và `.uid` do Godot sinh, repo không theo dõi: không commit.
- Chạy test: Godot có tại `/tmp/gdbin/godot` trên máy chủ cũ (nếu mất thì tải Godot 4.7 stable). `godot --headless --path . --import` trước, rồi `godot --headless --path . --fixed-fps 60 -s tests/<tên>_test.gd` (mã thoát 0 là đạt). Nhớ 3 lỗi số/đường cong cũ của `spell_test` không phải của phiên này.
- Gotcha Godot test: node thêm vào root trong `_initialize` chỉ chạy `_ready` sau `await process_frame`; gán export trước `add_child`.
- Máy chủ chỉ dựng được Compatibility; màu và glow thật phải do người dùng xem trên Forward+.
