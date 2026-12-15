# Bản Bàn Giao: Kế thừa Model `X Bot` & Pose Đứng Thẳng (`Idle_Hold`) từ Unity sang Godot

> Tài liệu này dành cho **phiên chat phụ trách dự án Godot `D:\nham\gugugaga\redliner`**.
> Hãy đọc file này cùng `GEMINI.md`, `docs/handover.md`, `docs/interfaces.md`, `README.md`, và các skill `.agents/skills/godot-animation/SKILL.md`, `.agents/skills/godot-3d-essentials/SKILL.md`, `.agents/skills/godot-physics/SKILL.md` trước khi đề xuất/triển khai.

---

## 1. Quyết định đã chốt với người dùng
- **Phương án được duyệt:** **Phương án A** — Đưa hình khối/mesh **`X Bot.fbx`** (từ dự án thử nghiệm Unity) vào **đúng bộ 52 xương + 6 socket chuẩn** của `assets/characters/player.glb`, cập nhật clip `idle` thành pose đứng thẳng tự nhiên (`Idle_Hold`) và thêm dao động thở nhẹ (`IdleBreathing`).
- **Loại bỏ hoàn toàn Ponytail:** Người dùng đã hủy phần tóc đuôi ngựa vật lý — **không tạo Ponytail**.
- **Bảo toàn tương thích 100%:** Không phá vỡ `docs/interfaces.md`, `PlayerAnimation` (`scripts/player_animation.gd`), `RagdollController` (`scripts/ragdoll_controller.gd`), `AttachmentPoints` (`scripts/attachment_points.gd`), `FlightPoseRig`, `CharacterVariant` (`scripts/character_variant.gd`), `Boss`, `SpellCaster`, hay `40/40` bài test hiện có.

---

## 2. Nguồn Tài nguyên Đầu vào (bên `redliner-unity`)
- **Model gốc (Mixamo Mannequin):**
  `D:\nham\gugugaga\redliner-unity\Assets\_Project\Animations\Capoeira\X Bot.fbx`
- **Các file tham khảo pose đứng thẳng & script thở (bên Unity):**
  - `D:\nham\gugugaga\redliner-unity\Assets\_Project\Animations\Idle_Hold.anim`
  - `D:\nham\gugugaga\redliner-unity\Assets\_Project\Scripts\Editor\RedlinerSandboxBuilder.cs` (hàm `BuildIdleHoldClip`)
  - `D:\nham\gugugaga\redliner-unity\Assets\_Project\Scripts\Player\IdleBreathing.cs`
- *(Tùy chọn tham khảo nếu muốn retarget thêm clip về sau)*: 39 file FBX Capoeira nằm cùng thư mục `D:\nham\gugugaga\redliner-unity\Assets\_Project\Animations\Capoeira\`.

---

## 3. Quy ước Khung xương & Bản đồ Ánh xạ (Cực kỳ quan trọng)

### 3.1. Quy ước hướng của `redliner` (`tools/build_player.py`)
- Trong Blender: đơn vị mét, cao **~1.8 m**, gốc tọa độ ở chân (`z = 0`), nhân vật quay mặt **`+Y` Blender** (khi xuất `.glb` Y-up của Godot, mặt hướng **`-Z`**).
- **Quy ước `_L` / `_R` của `build_player.py` (LƯU Ý TRÁNH ĐẢO TRÁI/PHẢI):**
  - Hậu tố `_L` nằm ở phía **`+X`**, hậu tố `_R` nằm ở phía **`-X`**.
  - Vì nhân vật quay mặt `+Y` Blender (`-Z` Godot), **phía `+X` là tay/chân PHẢI theo giải phẫu của nhân vật**, còn **`-X` là bên TRÁI**!
  - Chính vì vậy trong `build_player.py`:
    - `Socket_HandRight` gắn vào xương **`Hand_L`** (`+X`).
    - `Socket_HandLeft` gắn vào xương **`Hand_R`** (`-X`).
  - Trong khi đó ở **`X Bot.fbx` (Mixamo)**, `mixamorig:Right*` là bên phải giải phẫu của nhân vật, `mixamorig:Left*` là bên trái giải phẫu.
  - **Vì vậy khi map mesh/trọng số hoặc transfer pose từ `X Bot.fbx` sang armature `player.glb`:**
    - Nếu xoay `X Bot` quay mặt **`+Y` Blender** (`-Z` Godot), bên phải của `X Bot` (`mixamorig:Right*`) nằm ở **`+X`**, nên khớp với **`*_L`** trong `build_player.py`; và `mixamorig:Left*` nằm ở **`-X`**, khớp với **`*_R`** trong `build_player.py`!
    - **Kiểm tra trực quan bằng Blender & `model_anatomy_test.gd` + `world_shots.gd`** để đảm bảo tay cầm gậy (`Socket_HandRight`) nằm đúng tay phải nhân vật và khi ragdoll/ngã khớp không bị gập ngược.

### 3.2. Bộ 52 xương & 6 Socket bắt buộc của `player.glb` (`tests/model_anatomy_test.gd`)
Bất kỳ script Blender mới nào (ví dụ `tools/build_player_xbot.py`) phải xuất ra đủ **52 xương** (không thêm/bớt):
- **Thân & Đầu (6):** `Root`, `Hips`, `Spine`, `Chest`, `Neck`, `Head`
- **Tay mỗi bên `s` ∈ `{L, R}` (6 × 2 = 12):**
  `Clavicle_{s}`, `UpperArm_{s}`, `UpperArmTwist_{s}`, `LowerArm_{s}`, `ForearmTwist_{s}`, `Hand_{s}`
  - *Ánh xạ từ Mixamo:*
    - `Hips` ← `mixamorig:Hips`
    - `Spine` ← `mixamorig:Spine`
    - `Chest` ← `mixamorig:Spine1` + `mixamorig:Spine2` (chia trọng số mượt hoặc gộp vào `Chest`)
    - `Neck` ← `mixamorig:Neck`
    - `Head` ← `mixamorig:Head`
    - `Clavicle` ← `mixamorig:*Shoulder`
    - `UpperArm` (+ `UpperArmTwist`) ← `mixamorig:*Arm`
    - `LowerArm` (+ `ForearmTwist`) ← `mixamorig:*ForeArm`
    - `Hand` ← `mixamorig:*Hand`
- **Ngón tay mỗi bên (5 ngón × 2 đốt × 2 bên = 20):**
  `Index1_{s}`, `Index2_{s}`, `Middle1_{s}`, `Middle2_{s}`, `Ring1_{s}`, `Ring2_{s}`, `Pinky1_{s}`, `Pinky2_{s}`, `Thumb1_{s}`, `Thumb2_{s}`
  *(Gộp trọng số đốt 3 Mixamo vào đốt 2 tương ứng vì `PLAYER_RIG` dùng 2 đốt/ngón để đủ 52 xương).*
- **Chân mỗi bên (4 × 2 = 8):**
  `UpperLeg_{s}`, `LowerLeg_{s}`, `Foot_{s}`, `Toe_{s}`
  ← `mixamorig:*UpLeg`, `mixamorig:*Leg`, `mixamorig:*Foot`, `mixamorig:*ToeBase`
- **6 Socket (6):**
  `Socket_Head` (cha `Head`), `Socket_Back` (cha `Chest`), `Socket_HandRight` (cha `Hand_L`), `Socket_HandLeft` (cha `Hand_R`), `Socket_HipRight` (cha `Hips`), `Socket_HipLeft` (cha `Hips`).

### 3.3. Yêu cầu Vật liệu cho `CharacterVariant` (`scripts/character_variant.gd`)
`CharacterVariant` đổi màu theo phe và làm tối vùng khớp dựa trên **2 material trên mesh `player.glb`**:
- `material_index = 0`: Thân giáp/mảng chính (tương ứng mảng sáng của `X Bot`, ví dụ `Beta_Surface`).
- `material_index = 1`: Khớp tối (`Beta_Joints` trên `X Bot`) — nhận `JOINT_DARKEN` và `JOINT_METALLIC`.
→ Khi import `X Bot.fbx` vào Blender, giữ nguyên 2 slot material này (index 0 = bề mặt chính, index 1 = khớp nối) để hệ thống đổi màu phe `CharacterVariant` hoạt động ngay!

### 3.4. Ngân sách tam giác & Kích thước (`tests/model_anatomy_test.gd`)
- `BONE_COUNT == 52`
- **Đã chốt (không Decimate):** Giữ nguyên lưới gốc **`49.112` tam giác** của `X Bot.fbx`, và nâng `MAX_TRIANGLES` trong `tests/model_anatomy_test.gd` từ `45.000` lên **`100.000`** theo quyết định người dùng.
- Chiều cao AABB: `1.70 m < size.y < 1.95 m` (thực tế `1.81 m`), bề ngang `size.x < 1.0 m` (thực tế `0.51 m`).
- Giữ đủ **14+ clip bắt buộc** (và toàn bộ clip `REQUIRED_CLIPS`, `SPELL_CLIPS`, `ATTACK_CLIPS`, `HIT_CLIP`, `ROLL_CLIP` từ `tools/build_player.py`).

---

## 4. Spec Tư thế Đứng Thẳng (`idle`) & Thở Nhẹ (`IdleBreathing`) đã chốt

### 4.1. Tiêu chuẩn Pose Đứng Thẳng (`idle` trong `player.glb`)
> **Lưu ý Rest Pose & Tạo clip `idle`:** `X Bot.fbx` gốc ở T-pose, còn `player.glb` dùng **rest pose xuôi tay** (gập vai `4°` + cánh tay `79°`, cách phương thẳng đứng `7°`) để bảo toàn toàn bộ 16+ clip, `FlightPoseMath` và `RagdollController`. File `Idle_Hold.anim` bên Unity lưu muscle Humanoid đo trên T-pose nên **không convert thẳng**; thay vào đó clip `idle` được dựng trực tiếp trong `tools/build_player_xbot.py` trên rest pose xuôi tay mới (tĩnh hoàn toàn, không bake thở vào clip), tham chiếu dáng đứng thẳng sau:
- **Thân & Chậu:** Xương chậu trung tính (không đẩy hông ra sau so với vai, lệch trước-sau `HipsToChest ≈ -2 mm`), lưng thẳng tự nhiên (`Tilt ≈ 1.8°`), đầu nhìn thẳng.
- **Chân & Bàn chân:** Hai gối gần duỗi thẳng (`~171.5°`), khoảng cách hai chân rộng bằng vai (`~0.31 m`), hai bàn chân chạm sàn phẳng (lệch Y `<= 2 cm`, không chìm không lơ lửng) và **xoè ra ngoài ~9°–10°** (không quá `10°`).
- **Tay & Bàn tay:** Hai vai thả lỏng, cánh tay buông tự nhiên bên hông có khoảng hở với đùi, khuỷu gập nhẹ, cẳng tay xoay để **lòng bàn tay hướng vào phía đùi**, các ngón tay hơi khum tự nhiên.

### 4.2. Spec `IdleBreathing` (`scripts/player/idle_breathing.gd` & `idle_breathing_rig.gd`)
- Gắn `IdleBreathing` (`SkeletonModifier3D`) vào `Skeleton3D` thông qua `IdleBreathingRig` trong `scenes/player/player.tscn` (đặt **trước** `FlightPoseRig` trong thứ tự modifier).
- Chỉ hoạt động khi `PlayerAnimation.is_pure_idle()` là `true` (đang ở state `Idle`, không di chuyển/ngồi/xoay, không bay/ngã/ragdoll/lăn, không đánh/niệm phép/bị đánh).
- Cộng dao động hình sin lên xương `Spine` và `Chest` quanh trục cục bộ X:
  - **Biên độ:** `1.5°` mỗi xương (đã nâng từ `0.65°` theo quyết định người dùng để nhìn rõ nhịp thở ở camera thứ 3).
  - **Chu kỳ:** `~4.0 giây`.
  - **Chuyển tiếp:** Ramp trọng số (`move_toward`, `blend_speed = 4.0`) về `0.0` mượt khi rời `Idle`, và tắt ngay về `0.0` khi `ragdoll_started` để không tranh chấp với `PhysicalBoneSimulator3D`.

---

## 5. Trạng thái Thực thi (`feature/xbot-player-model`)
- **Mốc 1 (Đã commit `f7b7555`):** `tools/build_player_xbot.py`, `assets/characters/player.glb` (`49.112` tam giác, `52` xương + `6` socket, `Mannequin` + `Joint`), `tests/model_anatomy_test.gd` (`MAX_TRIANGLES = 100000`). Đạt `40/40` tests & audit skin weight sạch.
- **Mốc 2:** Hoàn thiện clip `idle` đứng thẳng (không thở trong clip), `scripts/player/idle_breathing.gd`, `scripts/player/idle_breathing_rig.gd`, `PlayerAnimation.is_pure_idle()`, `scenes/player/player.tscn`, `tests/idle_breathing_test.gd` và ảnh chụp `Forward+` 3 góc.
