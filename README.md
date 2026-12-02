# Redliner

Dự án Godot 4.7: thế giới phẳng tối giản và nhân vật mannequin góc nhìn thứ 3.
Hướng game chưa chốt; hiện chỉ có nhân vật, nền và các hệ thống dùng chung.

Bản trắng cũ nằm ở commit `b7dfeeb` trong lịch sử git (`git checkout b7dfeeb`).

## Điều khiển

| Phím | Tác dụng |
| --- | --- |
| W A S D | Di chuyển |
| Shift | Chạy nhanh |
| Space | Nhảy |
| Ctrl (giữ) | Ngồi (đi khom) |
| Chuột phải (giữ) | Ngắm: nhân vật quay mặt theo camera, đi ngang và lùi được |
| C | Ngã sấp về phía trước rồi tự đứng dậy (để thử animation) |
| R | Ragdoll: mềm người ngã theo vật lý, tự đứng dậy (bấm R lần nữa để đứng dậy sớm) |
| 1 / 2 / 3 | Gắn hoặc gỡ mũ / ba lô / gậy (tay phải) |
| T | Đổi màu phe |
| B | Đổi thân hình (thường, cao, thấp, vạm vỡ) |
| Chuột, con lăn | Xoay camera, zoom. Esc để thả chuột |

Các phím 1/2/3/T/B nằm trong `scripts/loadout_demo.gd` (tạm thời để thử, xóa được khi có menu thật).

## Cấu trúc

- `scenes/world.tscn`: thế giới (một mặt sàn, trời, sương chân trời).
- `scenes/player/player.tscn`: nhân vật, camera, animation, điểm gắn đồ, biến thể.
- `scenes/items/`: các món đồ mẫu (mũ, ba lô, gậy).
- `scripts/player.gd`: vật lý và trạng thái (đi, nhảy, ngồi, ngắm, ngã). Giao tiếp qua signal.
- `scripts/player_animation.gd`: AnimationTree dựng bằng code, chọn clip theo trạng thái.
- `scripts/ragdoll_controller.gd`: ragdoll bằng PhysicalBone3D trên chính khung xương (dựng khi bắt đầu, dọn khi xong).
- `scripts/attachment_points.gd`: gắn/gỡ đồ vào các socket của nhân vật.
- `scripts/character_variant.gd`: màu phe và kiểu thân hình (khung va chạm và camera theo kịp).
- `assets/characters/player.glb`: model, xương, animation (sinh ra từ script, đừng sửa tay).
- `tools/build_player.py`: dựng lại model bằng Blender 5.3 (`python tools/build_player.py assets/characters/player.glb`).

## Gắn đồ lên nhân vật

Model có các socket: `head`, `back`, `hand_right`, `hand_left`, `hip_right`, `hip_left`.
Món đồ là một `PackedScene`, gốc tại điểm bám:

- `head`, `back`, `hip_*`: dựng thẳng đứng (+Y là hướng lên, -Z là phía trước).
- `hand_*`: +Y là hướng **ra trước** (thân vật cầm nằm ngang xuyên qua nắm tay), +Z là hướng lên.
  Khi gắn món vào tay, ngón tay tự nắm lại quanh nó; gỡ ra thì tay thả lỏng.

```gdscript
@onready var attachments: AttachmentPoints = $Attachments
attachments.equip(&"head", preload("res://scenes/items/hat.tscn"))
attachments.unequip(&"head")
```

Lưu ý: hậu tố `_L`/`_R` của các xương là bên +X/-X. Nhân vật quay mặt -Z nên bên phải của nó là +X, tức xương `_L`.
Tên socket dùng bên thực của nhân vật (`hand_right` ở +X).
