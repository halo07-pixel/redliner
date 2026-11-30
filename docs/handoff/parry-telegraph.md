# Báo đòn dễ đọc (nhánh `feature/parry-telegraph`, dựng trên `feature/parry-feel`)

Phản hồi người chơi: đòn của bot dễ gây nhầm lẫn nên cảm giác parry có vấn đề.

## Đổi (chỉ phía bot; hằng số trong `scripts/data/bot_data.gd`)
- **Sàn thời gian dợm** `DIFFICULTY.tell_windup_floor` = 0.28 s cho đòn kiếm bot (người phản ứng ~0.25 s). Lao nhanh 0.18 -> 0.28, Tinh nhuệ 0.22 -> 0.28, Lính kiếm 0.30 giữ.
- **Bù nhịp**: `attack_cd` giảm đúng phần windup tăng thêm (Lao nhanh 0.8 -> 0.7, Tinh nhuệ 1.0 -> 0.94) nên chu kỳ (windup + hồi) giữ nguyên (0.98 / 1.22 s).
- **Punish không rút ngắn windup**: `punish_windup_mult` 0.6 -> 1.0 (vẫn hồi nhanh và chạy nhanh hơn khi người chơi mất thế).
- **Một tín hiệu cho đòn kiếm**: đúng lúc cửa sổ parry người chơi mở (`parry_window` trước khi đòn chạm) kiếm chớp TRẮNG + tiếng "tick" (trước đây tick ở đầu windup, chớp ở lúc khác).
- **Đòn bắn/ném**: kiếm/súng chớp ĐỎ lúc bắn (không parry được, cần né). Bắn chưa có windup nên chớp đỏ trùng lúc bắn, chưa phải cảnh báo trước. Titan giữ vạch báo sẵn (stomp/swipe marker).
- `flash_weapon(duration, tint)` có thêm màu (mặc định cyan-trắng cũ).

## Test
`test_parry_telegraph` (sàn >= phản xạ + 0.02, punish không rút ngắn, mọi bot cận chiến parry kịp với phản xạ 0.25 s, chu kỳ đòn giữ nguyên, windup thật của bot >= sàn); `test_smart_bots` cập nhật theo punish mới.

## Chưa kiểm bằng người
Cảm giác 0.28 s / tick + chớp trắng trên GPU thật; có cần thêm cảnh báo trước cho đòn bắn (cần windup bắn, đổi cân bằng) thì quyết sau.
