# Quy trình & Quy tắc Làm việc — Redliner

> File này áp dụng tự động cho **mọi phiên làm việc (kể cả chat mới)** trong workspace `redliner`.

## 1. Đọc ngữ cảnh bắt buộc trước khi làm bất cứ thứ gì

Trước khi phân tích, đề xuất hoặc sửa file, **bắt buộc** đọc theo thứ tự:
1. `docs/handover.md` — tiến độ hiện tại, mục tiêu, lộ trình và các quyết định đã chốt.
2. `docs/interfaces.md` — hợp đồng giao diện giữa các hệ thống (signal, chữ ký hàm, quy ước).
3. `README.md` — điều khiển, cấu trúc thư mục và quy ước socket/asset.

---

## 2. Quy trình 5 Bước Bắt Buộc (Approval-First)

Mọi yêu cầu từ người dùng phải đi theo đúng trình tự sau:

### Bước 1: Phân tích & Đề xuất (KHÔNG CODE)
- Đọc các file liên quan trong codebase để nắm chính xác trạng thái hiện tại.
- Tự động đọc `SKILL.md` của các skill phù hợp trong `.agents/skills/` (vd: `godot-physics`, `physics-tuning`, `godot-3d-essentials`, `godot-audio`, `redliner-vfx`, `ponytail`...) để bám đúng kỹ thuật chuẩn.
- Phân tích yêu cầu, nêu rõ:
  - Phương án / ý kiến kỹ thuật đề xuất (và các lựa chọn thay thế nếu có), kèm **các skill dự kiến áp dụng**.
  - Danh sách file dự kiến tạo mới / chỉnh sửa (`[NEW]`, `[MODIFY]`, `[DELETE]`).
  - Rủi ro hoặc thay đổi giao diện công khai (nếu đụng `docs/interfaces.md`).
- **Không viết code game, không sửa scene/resource, không chạy lệnh làm thay đổi repo ở bước này.**

### Bước 2: Chờ Người Dùng Duyệt
- Dừng lại và chờ người dùng xác nhận duyệt phương án rõ ràng.
- **Tuyệt đối không tự ý triển khai** khi chưa được duyệt (trừ khi người dùng ra lệnh thực hiện trực tiếp một tác vụ cụ thể ngay trong prompt).

### Bước 3: Triển khai
- Làm việc trên nhánh `feature/<ten-ngan>` khi phát triển tính năng mới (chỉ gộp vào `main` ở Bước 5 khi được lệnh).
- Tuân thủ kiến trúc dự án:
  - **"Call down, signal up"**: node con báo lên bằng signal; các node FX/Audio chỉ nghe signal, không can thiệp logic gameplay.
  - Hằng số đặt tên rõ ràng (không dùng magic number rải rác).
  - Giữ kích thước mỗi file gọn theo phân tầng: GDScript thông thường `< 1200` dòng, file điều phối trung tâm (như `player.gd`, `boss.gd`) tối đa `1500` dòng, script tool Python (`tools/*.py`) `< 2000` dòng; chỉ tách module khi có cụm trách nhiệm độc lập rõ ràng (không tách vụn gượng ép để né số dòng).
  - Không đổi chữ ký public đã chốt trong `docs/interfaces.md` nếu chưa báo và được duyệt.
  - Không sửa tay file `.glb` được sinh từ script (`tools/build_player.py`, `tools/build_boss.py`); khi chạy lại hoặc sinh model mới trên Windows local, dùng `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe -b --python <script.py> -- <output.glb>`. Nếu mở rộng khung xương hoặc dùng model `.glb` ngoài, đảm bảo tương thích với socket và AnimationTree hiện có.
  - Không commit các file `.import` và `.uid` do Godot tự sinh.

### Bước 4: Kiểm thử & Chụp Screenshot Kiểm Tra Giai Đoạn
Sau khi triển khai xong một giai đoạn/tính năng, bắt buộc thực hiện đầy đủ 2 bước kiểm chứng trước khi báo cáo:

1. **Chuẩn bị Godot Engine (Local hoặc Cloud)**:
   - Kiểm tra xem máy hiện tại đã có Godot 4.7 chưa:
     - Trên Windows local: ưu tiên dùng `D:\Godot_v4.7.2-stable_win64_console.exe` (test/CLI) hoặc `D:\Godot_v4.7.2-stable_win64.exe` (render screenshot), hoặc `godot` trong `PATH`.
     - Nếu đang ở môi trường cloud / máy mới chưa có Godot: **tải bản Godot 4.7 stable từ GitHub Releases** (`https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/` hoặc `4.7-stable`) về thư mục tạm ngoài git (ví dụ `/tmp/gdbin` trên Linux hoặc thư mục scratch/tạm), giải nén rồi dùng trực tiếp — **tuyệt đối không commit file thực thi Godot vào repo**.
2. **Chạy Import, Kiểm tra Skill & Test Headless**:
   ```powershell
   <GODOT_CONSOLE> --headless --path . --import
   <GODOT_CONSOLE> --headless --path . --script .agents/skills/godot-gdscript/assets/check_scripts_compile.gd
   <GODOT_CONSOLE> --headless --path . --script .agents/skills/godot-audio/assets/check_audio_buses.gd
   <GODOT_CONSOLE> --headless --path . --fixed-fps 60 -s tests/<ten_test>_test.gd
   ```
   Mọi test liên quan phải thoát với mã `0` (`check_scripts_compile.gd` báo `broken: 0`). Lưu ý: `check_3d_scene.gd` chỉ dùng tham khảo vì đấu trường mở 360° có cột/núi nằm phía sau camera.
3. **Chụp Screenshot Trực Quan để Người Dùng Kiểm Tra**:
   - Chạy scene game chính hoặc scene xem thử (`scenes/dev/*_preview.tscn`, `scenes/world.tscn` hoặc script chụp tự động qua biến môi trường `SHOT=<thu_muc_anh>`).
   - Lưu ảnh PNG (góc nhìn chính, góc nhìn hiệu ứng/UI mới, các trạng thái chính của giai đoạn) vào thư mục artifact của phiên chat (hoặc thư mục tạm chỉ định) và **hiển thị/đính kèm ảnh trong báo cáo** để người dùng check trực quan từng giai đoạn.
   - Lưu ý khi chụp trên môi trường không có GPU rời (headless/Compatibility): ghi chú rõ ảnh chụp bằng renderer nào (`Forward+` hay `Compatibility`), vì độ sáng glow/bloom thật phụ thuộc `Forward+`.

### Bước 5: Cập nhật Bàn giao & Gộp Nhánh
- Cập nhật `docs/handover.md` ngay sau khi hoàn thành giai đoạn: ghi rõ những gì đã xong, ảnh/test đã kiểm tra, điểm còn mở và mục tiêu kế tiếp.
- Cập nhật `README.md` / `docs/interfaces.md` nếu có thay đổi điều khiển hoặc giao diện công khai.
- Chỉ gộp nhánh `feature/...` vào `main` (hoặc push) khi người dùng ra lệnh.

---

## 3. Thứ tự ưu tiên Skill & Giao tiếp
- **Thứ tự ưu tiên**: `GEMINI.md` > `docs/interfaces.md` > các skill trong `.agents/skills/` (bao gồm `ponytail`).
- `ponytail` chỉ áp dụng vào tư duy viết code tối giản, không over-engineer ở Bước 3; **tuyệt đối không** dùng để cắt bỏ bước chờ duyệt, bước kiểm thử/chụp screenshot hay các hạng mục đã được người dùng chốt.
- Giao tiếp với người dùng bằng **tiếng Việt**, ngắn gọn, đi thẳng vào trọng tâm.
- Ghi rõ đường dẫn file kèm link click được khi trích dẫn.
- Chỉ báo cáo những gì đã trực tiếp kiểm tra/chạy sau lần chỉnh sửa cuối cùng.
