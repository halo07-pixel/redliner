# Cảm giác parry (nhánh `feature/parry-feel`)

Phản hồi người chơi: khó parry (cửa sổ ngắn), hình ảnh/âm parry có vấn đề.

## Đổi (chỉ người chơi; bot giữ số cũ)
- `COMBAT.parry_window` 0.18 -> **0.28** s; `parry_miss_cooldown` 0.8 -> **0.5** s; mất thế khi hụt 25 -> **15** (`INSTABILITY.parry_miss_loss_player`).
- **Bấm sớm xếp hàng** (`COMBAT.parry_buffer` 0.12 s): bấm khi đang hồi mà còn <= 0.12 s thì tự mở cửa sổ khi hết hồi (không phạt; Destabilized huỷ hàng đợi).
- Bot giữ `bot_parry_window` 0.18 / `bot_parry_miss_cooldown` 0.8 / `parry_miss_loss` 25: không dễ parry hơn. `ParryComponent.configure()` đặt số cho người chơi; mặc định = số bot.
- Hình ảnh theo cửa sổ mới sẵn (tay, tín hiệu chớp của bot dùng `parry_window`); bóng người chơi dùng cửa sổ + 0.1 s.

## Số đo (test_parry_feel, phản xạ người ~0.25 s sau tiếng "tick")
Cửa sổ rộng hơn chỉ nới khoảng bấm SỚM được. Những đòn có windup < 0.25 s KHÔNG thể phản ứng theo tín hiệu, bất kể cửa sổ: Lao nhanh (0.18), Tinh nhuệ (0.22), và Lính kiếm sau khi người chơi bị phạt (punish: 0.18). Cần đoán trước. Muốn sửa phải tăng windup bot (đổi cân bằng, chưa làm, chờ quyết định).

## Khác
- Sửa 2 FAIL cũ của `test_m18` (đỡ kiếm): test chờ timer thật trong khi tay chỉ chạy qua `update()`; nay chạy 6 khung update. Hoạt ảnh thật đã đo: tay vào thế đỡ trong ~0.1 s, giữ tới ~0.4 s.
- Chưa kiểm bằng người: cảm giác 0.28 s, hình ảnh/âm khi parry trên GPU thật; chưa rõ "sai" cụ thể ở đâu (cần mô tả).
