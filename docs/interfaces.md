# Hợp đồng giao diện: phép gõ chuỗi, mana, bay, mở rộng map

Chốt ở M0 (phiên A). Phiên B và C đọc bản này. **Muốn đổi chữ ký sau khi đã chốt phải báo người dùng.**

Quy ước chung:
- Ghi chú bên sở hữu: A = Trang bị và phép, B = Mini game, C = Thế giới.
- Mọi Resource chỉ đọc lúc chạy. `Loadout` trả đối tượng mới, không sửa đối tượng cũ.
- Phím so khớp bằng `physical_keycode`.
- Giao tiếp "call down, signal up": cha gọi hàm xuống con, con báo lên cha bằng signal.

## Mana (Node, `scripts/combat/mana.gd`): A

```gdscript
signal changed(current: float, maximum: float)
func try_use(cost: float) -> bool        # false nếu không đủ (khác Stamina), không trừ gì khi thất bại
func refund(amount: float) -> void       # không vượt max
func apply_stats(max_mana: float, regen_rate: float) -> void  # gọi khi Loadout đổi
func tick(delta: float) -> void          # test được không cần giao diện
```

Giá trị mana luôn nằm trong `[0, max]`.

## StatModifier (Resource, `scripts/loadout/stat_modifier.gd`): A

```gdscript
enum Stat { MELEE_DAMAGE, SPELL_DAMAGE, MAX_MANA, MANA_REGEN }
enum Op { ADD, MULTIPLY }
@export var stat: Stat
@export var op: Op
@export var value: float
```

Enum lưu trong `.tres` là số. Chỉ thêm mục mới ở **cuối** enum.

## Loadout (Node, `scripts/loadout/loadout.gd`): A

```gdscript
signal changed()                          # ảnh chụp mới, không sửa ảnh cũ
func main_weapon() -> ItemData            # tay phải trước, rồi tay trái; damage > 0
func can_cast() -> bool                   # có món enables_casting ở tay
func stat(s: StatModifier.Stat, base: float) -> float   # (base + Σ ADD) × Π MULTIPLY
```

Tổng hợp từ **mọi** món đang mặc (kể cả mũ, hông). Không có modifier thì trả về đúng `base`.

## SpellBook (Node, `scripts/spell/spell_book.gd`): A

```gdscript
signal learned(skill: SpellSkill)
func learn(id: StringName) -> bool        # cửa duy nhất; điều kiện mở phép gắn vào đây sau
func is_known(id: StringName) -> bool
func known_skills() -> Array[SpellSkill]   # theo thứ tự học
func skill_for(id: StringName) -> SpellSkill   # trong catalog, đã học hay chưa; null nếu không có
```

`learn` trả `false` nếu id không có trong catalog hoặc đã học.

## SkillBar (Node, `scripts/spell/skill_bar.gd`): A

```gdscript
const SLOT_COUNT := 5
signal changed()
func assign(slot: int, id: StringName) -> bool   # mỗi phép tối đa một ô; gán vào ô đang có phép thì đổi chỗ
func unassign(slot: int) -> bool
func id_at(slot: int) -> StringName              # &"" nếu rỗng
func skill_at(slot: int) -> SpellSkill           # null nếu rỗng hoặc chưa học
```

Action phím: `skill_1..skill_5`.

`skill_bar_hud.gd` (A) hiện hồi chiêu từ `SpellSkill.cooldown`, đọc phần còn lại qua `SpellCaster.cooldown_left(id)` (xem mục SpellCaster). Hồi chiêu tính **riêng từng phép** (theo id).

## CastChallenge (Node, `scripts/spell/challenge/cast_challenge.gd`): B

Mini game kiểu **RUNE**: gõ chuỗi phím cố định của phép (bản nhịp kiểu osu! đã bỏ).

```gdscript
signal started(keys: PackedInt32Array)
signal glyph_shown(index: int, key: int)        # chữ thứ index bắt đầu sống
signal glyph_hit(index: int, ratio: float)      # ratio = thời gian bấm / glyph_lifetime
signal mistake(keycode: int, count: int)        # bấm nhầm trong bộ phím (Z X V B G C)
signal finished(result: ChallengeResult)        # đúng MỘT lần mỗi lượt; level 0 = hỏng
signal aborted                                  # lượt đang chạy bị hủy, không có finished
func start(sequence: String, profile: ChallengeProfile) -> void
func abort() -> void
func feed(keycode: int, pressed: bool, t_usec: int) -> void
func tick(now_usec: int) -> void                # chấm hỏng khi chữ đã tắt
func is_running() -> bool
func index() -> int                             # số chữ đã gõ đúng
func life_left() -> float                       # 1 = chữ vừa hiện, 0 = tắt
func projected_level() -> int                   # theo tốc độ tới giờ, chặn theo tiến độ chuỗi
```

- Chấm theo con trỏ trong chuỗi. Giữ phím không tính hai lần: phải nhả rồi bấm lại.
- Phím ngoài bộ đi qua bình thường. Phím trong bộ bị chặn khi lượt đang chạy.
- Bấm nhầm: chữ đang hiện mất `mistake_penalty` × `glyph_lifetime` và tính một lỗi.
- Đồng hồ dùng `Time.get_ticks_usec()`, không dùng `delta` (hit-stop đổi `Engine.time_scale`).

## ChallengeProfile (Resource, `data/challenges/*.tres`): B

```gdscript
@export var glyph_lifetime: float = 1.6              # tầng 1/2/3: 1,6 / 1,3 / 1,0
@export var level3_ratio: float = 0.35
@export var level2_ratio: float = 0.65
@export var mistakes_cap: int = 3                    # từ đây trở lên tối đa cấp 1
@export var mistake_penalty: float = 0.3
@export var fizzle_cooldown_multiplier: float = 2.0  # M5 dùng
@export var fizzle_lock_time: float = 0.5            # M5 dùng
```

## RuneSequence (RefCounted, hàm tĩnh): B

```gdscript
static func error_for(text: String) -> String                    # "" nếu hợp lệ (2-8 ký tự Z X V B G C)
static func keys_for(text: String) -> PackedInt32Array
static func catalog_errors(skills: Array) -> PackedStringArray   # gồm cả trùng chuỗi
```

## ChallengeResult (RefCounted): B

```gdscript
var level: int             # 0 = hỏng, 1..3 = cấp phép
var mistakes: int
var typed: int             # số chữ gõ đúng
var total: int             # độ dài chuỗi
var average_ratio: float   # 0..1
```

## SpellSkill (Resource, `scripts/spell/spell_skill.gd`): A thêm trường M1/M2b; B thêm trường mini game

```gdscript
@export var mana_cost: float = 0.0                  # M1
@export_multiline var description: String = ""      # M2b
@export_range(1, 3) var tier: int = 1               # M2b
@export var sequence: String = ""                   # RUNE; rỗng = nạp kiểu cũ
@export var challenge: ChallengeProfile             # RUNE
@export var ready_hold: bool = false                # M5; chỉ phép tầng 3 bật
```

`cooldown` và `max_hold_time` có sẵn. `max_hold_time` cũng là thời gian chờ ngắm tối đa ở READY.

## SpellCaster (`scripts/spell/spell_caster.gd`): A đến hết M2b, rồi B ở M5

- Enum pha: thêm `Phase.CHALLENGE` rồi `Phase.READY` ở **cuối**, không đổi số các pha cũ.
- Thêm signal `fizzled`, `beat` (không tham số, phát mỗi chữ gõ đúng) và `selected_slot_changed(slot: int)` (`-1` = bỏ chọn).
- `selected_slot: int = -1`, `select_slot(slot: int) -> bool`: bấm `1–5` chọn hoặc bỏ chọn ô phép; chuột trái (`attack`) giữ để gồng qua `CAST -> CHARGE` (hoặc `CHALLENGE` khi `rune_enabled = true`), nhả để bắn (hoặc vào `READY` nếu `ready_hold` bật, bấm chuột trái lần nữa để xả). `PlayerCombat.set_spell_selected(slot)` khóa đánh gậy khi `selected_slot >= 0`.
- `@export var rune_enabled: bool = false`, `set_rune_enabled(bool)`: công tắc bật/tắt mini game RUNE cho phép 1–5 (mặc định tắt, nối từ `PauseMenu.rune_enabled_changed`). Phím `F` (`WardCaster`) vẫn gõ RUNE độc lập.
- `cooldown_left(id)`, `try_cast_slot(slot)` và việc tháo gậy thì hủy: giữ nguyên.
- Phép có `challenge` và `rune_enabled = true`: phát CAST rồi vào CHALLENGE ngay trong `begin` (gõ được lập tức). Gõ xong sớm thì chờ đủ `cast_time` mới sang bước sau.
- Khi nhận `finished`, kiểm `phase == CHALLENGE` (bỏ kết quả đến trễ).
- Hỏng (level 0): phát `fizzled`, **không hoàn mana**, hồi chiêu phép đó × `fizzle_cooldown_multiplier`, khóa thi triển `fizzle_lock_time`.
- Thành công (`challenge` hoặc nhả chuột từ `CHARGE`): `ready_hold` bật thì vào READY (bấm lại chuột trái để bắn, hết `max_hold_time` tự bắn), không thì RELEASE.
- Lên cấp trong CHALLENGE hoặc CHARGE: phát `phase_changed(CHARGE, cấp_mới)` **trước** `charge_updated(..., cấp_mới)`; phép `BARRAGE` dựng lại đàn vòng theo cấp.
- Bị đánh (`_on_damaged`) trong CHALLENGE/CAST/CHARGE/READY thì hủy và tính **đủ hồi chiêu** `skill.cooldown`. Lăn, ngã, mở túi, tháo gậy, chết hoặc mở menu tạm dừng thì hủy như thường (`CANCEL_COOLDOWN = 0.5 s`).
- `spell_rig.gd` chỉ sửa tối thiểu ở M5: (a) coi CHALLENGE và READY như CHARGE; (b) nghe `beat` để giật nhịp mỗi chữ đúng; (c) chớp tối khi hỏng. Không cần móc điều khiển vệ tinh.

## Bay (M7, đợt 1)

`SpellSkill` thêm `enum EffectKind { BEAM, SELF_BUFF, BARRAGE, NOVA, STRIKE, SLASH, PRISON, SIPHON }` và `@export var effect_kind` (chỉ thêm mục mới ở cuối), kèm `@export var effect_duration_levels: PackedFloat32Array` & `duration_for(level: int) -> float`. BARRAGE: xem mục Vạn Pháp Trận; NOVA..SIPHON: xem mục Bộ Phép Nguyên Tố (M2B).

`SpellCaster` thêm `signal buff_released(skill: SpellSkill, level: int)` (phép SELF_BUFF, không phát `released`) và `@export var flight`.

```gdscript
# FlightController (Node, scripts/flight/flight_controller.gd): không đụng vật lý
enum Reason { TIMEOUT, NO_MANA, LANDED, TOGGLED, INTERRUPTED, DEAD }
const TAKEOFF_MANA_COST := 10.0
@export var timed_mode: bool = false  # mặc định false: bay trừ mana liên tục, không hết giờ / không VBG
signal started(duration: float)
signal time_changed(left: float, total: float)
signal ended(reason: int)
signal dashed
signal heat_changed(stacks: float)
signal denied(reason: String)
func try_takeoff() -> bool               # kiểm tra và trừ 10 mana rồi gọi start(3)
func start(level: int = 3) -> bool
func stop(reason: int) -> void
func tick(delta: float) -> void
func is_flying() -> bool
func try_dash() -> bool
func set_boost_held(held: bool) -> void
```

`FlightMotion` (hàm tĩnh): `fly_angle`, `direction`, `step`, `dash_velocity`, `limit_ceiling`.

`Player`: bấm đôi `Space` (`DOUBLE_TAP_WINDOW = 0.25 s`, khi đang trên không và đủ mana) gọi `FlightController.try_takeoff()`; pha bật lò xo `takeoff_burst_time = 0.25 s` với `takeoff_speed = 9.0 m/s`; giữ `Ctrl` chạm sàn (`LANDED`) hoặc bấm đôi `Ctrl` giữa trời (`TOGGLED`) để tắt bay. Tín hiệu giữ nguyên: `begin_flight`, `end_flight`, `is_flying`, `flight_changed(bool)`, `flight_speed_changed(int)`.
`CameraRig` thêm signal `pitch_changed(float)`, `set_flying(bool)`, `pitch()`, `look(Vector2)`, `set_aiming(bool)` (zoom gần mượt khi giữ chuột phải), `is_aiming() -> bool`, `camera_node() -> Camera3D`.
`AimAssist` (`RefCounted`, `scripts/combat/aim_assist.gd`): `pick_point(...)` và `find_target(camera, tree, lock_on, max_angle_deg = 12.5, max_distance = 35.0)` — ưu tiên `LockOn` chuột giữa, khi không khóa thì hút nhẹ về mục tiêu nhóm `lock_target` gần tâm camera nhất trong nón `12.5°` (dùng cho cả đất & bay qua `FlightAim`, `SpellCaster`, `ElementalArsenal`, `FlightCrosshair`).
`FlightFx`: cất cánh sinh 4 vòng cổ ngữ xếp tầng giãn dọc trục Y như lò xo; lướt `Q` sinh 3 vòng cổ ngữ vuông góc hướng lướt như đệm bật (nóng dần sang cam theo `heat`).

Gia hạn (đợt 2): `FlightController` thêm `signal sustain_requested` (đúng một lần mỗi chu kỳ), `signal extended(seconds)`, `is_sustaining()`, `set_blocked(bool)`, `@export sustain: CastChallenge` (node riêng) và `sustain_profile`. Chuỗi `VBG`, `data/challenges/flight_sustain.tres`.

Cảm giác tốc độ (nhánh `flight-speed-feel`): `Player.flight_speed_changed` thêm mức **3 = tăng tốc** (giữ Q sau cú lướt; trước đây tính là 1). Mức 0/1/2 giữ nguyên nghĩa.
`FlightFeel` (RefCounted, hàm tĩnh, `scripts/flight/flight_feel.gd`): `fov_for_speed`, `total_fov` (trần 100°), `lag_for_speed`, `camera_back`, `decay_kick`, `intensity_for_speed`, `follow`, `flicker_alpha`, `spiral_offset`.
`CameraRig` thêm biến công khai `fov_speed` (độ), `back_offset` (m, cộng vào tay đòn, tách khỏi con lăn) và `rumble` (0..1, rung liên tục). `fov_boost`/`fov_zoom` giữ nguyên; tổng FOV đi qua `FlightFeel.total_fov`.
`FlightFx` (Node, `scripts/fx/flight_fx.gd`): signal `speed_changed(intensity)` (nối `LightingRig.set_speed_vignette` và `FlightAudio.on_speed_changed`), `hard_landing(fall_speed)` (nối `Animator.on_landed`). `MotionFx.on_dashed`, `FlightAudio.on_dashed`, `FlightFx.on_dashed` nối từ `FlightController.dashed`; `Player.rolled` không phát khi lướt.

Hoạt ảnh bay (nhánh `flight-anim`, không sửa `player.glb`): `FlightPoseMath` (RefCounted, hàm tĩnh, `scripts/flight/flight_pose_math.gd`): `solve(State) -> Pose` (`euler` = tư thế đích, `add` = cộng thêm lên thân trên, `offset` = lệch hông hệ mô hình, z dương = ra sau), `dash_curve`, `takeoff_curve`, `blend_weight`, `bone_basis`, `mirror`. Quy ước góc xem đầu file (cùng `tools/build_player.py`).
`FlightPose` (`SkeletonModifier3D`, `scripts/flight/flight_pose.gd`) chạy sau AnimationTree, con của `Skeleton3D`; do `FlightPoseRig` (Node trong `player.tscn`, exports `model/character/pivot/caster/flight`) tạo lúc chạy. Nghe: `Player.flight_changed`, `flight_speed_changed` (mức 3 = tăng tốc), `knocked_down`/`ragdoll_started`/`recovered`, `FlightController.dashed`/`time_changed`, `SpellCaster.beat`/`released`/`fizzled`/`charge_updated`; đọc `SpellCaster.phase`, `level`, `aim_pitch`, `aim_airborne`. Đang thi triển thì thân trên nhường cho clip phép (chỉ cộng thêm).

Bắn trên không (đợt 3): `released(level, yaw)` giữ nguyên chữ ký. `SpellCaster` thêm biến chỉ đọc `aim_pitch`, `aim_airborne` và `@export air_aim`. `FlightAim` (`angles_to`, `solve(chest_height)`, `on_floor()`). `FlightController.on_casting_changed` hoãn gia hạn khi đang thi triển.

## Hiển thị mini game (phiên B)

- Mỗi lần một chữ lớn, viền tối, màu `color_main`, vẽ trên màn hình (không cộng sáng), mờ dần theo thời gian sống.
- Vị trí ngẫu nhiên có seed trong vành quanh nhân vật, né mép và các vùng HUD, khác chỗ chữ trước.
- Bấm sai: chữ rung và chớp đỏ. Ẩn gợi ý: chỉ còn chấm tiến độ.
- Kiểu chữ theo hệ (lửa, băng, sét...) làm sau; hiện chỉ có RUNE.
- Gia hạn bay sau này dùng cùng `CastChallenge` với chuỗi 2-3 phím.

## Quyết định âm thanh (M0)

Tiếng của mini game (bấm đúng, bấm sai, hỏng) **sinh bằng code** (`AudioStreamWAV` dựng từ mảng mẫu): không cần file ngoài, không vướng giấy phép, độ trễ thấp. Repo hiện chưa có tài nguyên âm thanh nào.

## Kiểm kê cần sửa ở M2a/M2b (ĐÃ XỬ LÝ xong ở M2a và M2b, giữ lại làm lịch sử)

- `hotbar`, `held_slot`, `held_changed`, `use_hotbar`, `clear_hotbar`, `get_held_item`, `_holster`: `scripts/inventory.gd`, `scripts/ui/inventory_ui.gd`, `scripts/ui/item_slot.gd` (comment), `scripts/combat/player_combat.gd:60`, `scripts/spell/spell_caster.gd:112-120`, `tests/inventory_test.gd`.
- Action `hotbar_1..3`: `project.godot`. Action `spell`: `spell_caster.gd:30`.
- `ItemData.skill`: `data/items/baton.tres:18`, `spell_caster.gd:120`, `tests/spell_test.gd:148`.
- `print` gỡ lỗi: `spell_caster.gd:113`.
- README nhắc phím 1/2/3, ô cầm nhanh và Z: dòng 19, 23, 24, 38, 43.

## Phím mini game và phím phòng thủ (cập nhật theo yêu cầu người dùng)

- Phím C đã trống (bỏ ở M-key-rebind) nên **thêm vào bộ phím mini game**: bộ mặc định thành Z X V B G C (6 phím tay trái). Đã làm ở giai đoạn 2: `KeyPool.DEFAULT_KEYS`, thông báo trong `rune_sequence.gd`, comment `spell_skill.gd`, `tests/rune_sequence_test.gd`.
- Phím **F** dành cho ô phòng thủ (Thất Tinh Kết Giới, phiên A), action `defense` trong `project.godot`. F nằm trong `KeyPool.FORBIDDEN_KEYS`, không dùng cho mini game chính (xong ở giai đoạn 2).
- Ô phòng thủ có thể mở một lượt gõ RUNE ngắn (2-3 chữ) để gia cố kết giới; dùng `CastChallenge` công khai, không sửa lõi.

## Vạn Pháp Trận (BARRAGE) và Thất Tinh Kết Giới: A (giai đoạn 2, đã nối vào game)

```gdscript
# BarrageRig (Node3D, scripts/spell/barrage/barrage_rig.gd): chỉ vẽ, hẹn giờ và raycast
signal bolt_hit(index: int, position: Vector3, damage: float, hurtbox: Object)   # damage = BarragePlan.damage_per_bolt (7/8/8)
signal bolt_missed(index: int, position: Vector3)
signal all_fired
signal dismissed
func summon(level: int, seed_value: int) -> void     # dựng lại nếu gọi lại
func unleash(target_getter: Callable) -> void        # trả điểm đích toàn cục, hỏi mỗi khung
func dismiss() -> void
func clear() -> void
func is_busy() -> bool

# Barrier (Node3D, scripts/spell/ward/barrier.gd): con của người chơi
signal raised(level: int); signal upgraded(level: int); signal broken; signal expired
signal hit_absorbed(absorbed: float, overflow: float, direction: Vector3)
func raise(level: int = 1) -> void
func upgrade(level: int) -> void
func set_facing(direction: Vector3) -> void
func intercept(damage: float, from_position := Vector3.INF, facing := Vector3.ZERO, impulse := Vector3.ZERO) -> float  # trả phần dư
func knockback_blocked() -> bool

# WardCaster (Node, scripts/spell/ward/ward_caster.gd): phím F
const MANA_COST := 25.0; const COOLDOWN := 8.0; const ROLL_LOCK := 0.6
signal denied(reason: String)
func try_use() -> bool            # dựng cấp 1 ngay, hủy phép đang niệm, mở lượt gõ gia cố
func cooldown_left() -> float     # tính từ lúc kết giới hết giờ hoặc vỡ
func is_reinforcing() -> bool
func abort_reinforce() -> void
func set_blocked(value: bool); func on_rolled(); func on_knocked_down(); func on_ragdoll(velocity); func on_recovered()
```

- `SpellCaster` thêm `@export var barrage: BarrageRig` (nối `bolt_hit`), `@export var lock_on: LockOn` và `is_winding_up() -> bool`. Phép BARRAGE: dựng đàn vòng lúc vào CHALLENGE và dựng lại khi lên cấp (cùng một lượt gõ), xả ở RELEASE bằng `unleash`, **không phát `released`** (không có tia, không bật hitbox) nên `SpellRig` bỏ qua phép BARRAGE (`spell_rig.gd` chỉ thêm một điều kiện ở `_on_phase_changed`). Bị ngắt (đánh, lăn, ngã, mở túi, tháo gậy, tạm dừng) hoặc gõ hỏng thì `dismiss()`. `begin` im lặng từ chối khi đàn vòng trước còn bay. Mỗi `bolt_hit` gọi `Hurtbox.hit(damage × SPELL_DAMAGE, ZERO, body)`; collider không phải Hurtbox thì bỏ qua. Đích: mục tiêu đang khóa (cao 1,5 m), không khóa thì 12 m phía trước theo hướng ngắm.
- `Hurtbox` thêm `@export var barrier: Barrier` (người chơi gán, boss để trống). Thứ tự trong `hit`: khung bất tử (thoát sớm) -> `Barrier.intercept(damage, source.global_position hoặc INF, ZERO, impulse)` -> `Health.take_damage(phần dư)` -> `hit_received(phần dư, impulse, source)`. Đòn bị hút hết thì `hit_received` vẫn phát với 0 và `Health.damaged` không phát.
- `Player.apply_hit` bỏ đẩy lùi khi `Barrier.knockback_blocked()`; `Player` gọi `Barrier.set_facing(-Body.basis.z)` mỗi khung vật lý; `Player._ready` gọi `WardRig.bind(Barrier)`.
- Ô F dùng node `WardChallenge` (CastChallenge) riêng, cùng `WardHud`, `WardAudio` (mẫu giống `SustainChallenge`). Kết quả `finished` cấp 2/3 thì `Barrier.upgrade`, cấp 0/1 giữ cấp 1; gõ hỏng không phạt thêm, mana không hoàn. Vỡ hoặc hết giờ thì hủy lượt gõ đang chạy.
- `player.tscn`: nodes `Barrier`, `WardRig`, `WardChallenge`, `WardHud`, `WardAudio`, `Ward` (WardCaster), `UI/WardSlotHud`, `Body/BarrageRig`.

## Hiệu ứng niệm phép trên không (nhánh feature/flight-cast-visual)

- `SpellCaster.air_cast: bool` (chỉ đọc): `begin` đặt true khi niệm lúc đang bay. `SpellRig` đọc ở `_begin_cast` (`_air`): ở chế độ này không vẽ vòng phép trước ngực và không bắn vòng xung kích phía trước; tia, hạt, đèn giữ nguyên.
- `AirCastMath` (`scripts/spell/air_cast_math.gd`, hàm tĩnh, có test `tests/air_cast_test.gd`): `ring_count(level)`, `ring_for_beat(beat, count)`, `appear_for_time`, `radius/height(i, State)`, `spin_speed`, `intensity`, `ring_visible`. Hằng: `RING_COUNT 4`, `WAND_TIP 0.48`, `APPEAR_TIME 0.3`.
- `AirCastRig` (`scripts/spell/air_cast_rig.gd`, node `AirCastRig`, export `model`, `caster`): 3 vòng (4 vòng từ cấp 2) xoay quanh gậy, gắn `Socket_HandRight`. Nghe `phase_changed`, `charge_updated`, `beat`, `released`, `interrupted`, `fizzled`. RELEASE thì các vòng dồn thành phễu về đầu gậy; sau `released` giữ 0,25 s rồi tắt. Bỏ qua phép BARRAGE.
- `FlightFeel.ground_dust_rate(height, speed) -> float` (0..1, bụi sát đất) và `FlightFeel.heat_blend(stacks) -> float` (0..1).
- `FlightGroundFx` (`scripts/fx/flight_ground_fx.gd`, export `player`): tia thẳng xuống (mask 1), bụi `GPUParticles3D` đứng yên trong thế giới. Chỉ chạy khi `flight_changed(true)`.
- `FlightFx`: màu vệt chuyển sang cam theo `FlightController.heat_changed` (`TRAIL_HEAT_COLOR`).
- `player.tscn`: thêm nodes `AirCastRig`, `FlightGroundFx`.

## Chế độ RUNE toàn Z

- `RuneSequence.effective(text, all_z)` (hàm thuần): bật thì mọi phím của chuỗi hợp lệ thành Z, độ dài giữ nguyên (`ZXV` -> `ZZZ`); chuỗi lỗi giữ nguyên để `error_for` còn báo.
- `SpellCaster.all_z` (mặc định `true`), đổi bằng `set_all_z(bool)`. Chỉ `SpellCaster.begin` dùng: truyền chuỗi đã đổi cho `CastChallenge.start`. Đổi giữa chừng áp từ lượt niệm sau.
- Bật/tắt trong menu Tab: `PauseMenu.all_z_changed(enabled)` nối tới `Spell.set_all_z` (trong `player.tscn`).
- Không đổi: `data/skills/*.tres`, `catalog_errors` (kiểm trùng trên chuỗi gốc), chuỗi gia hạn bay `VBG`, ô phòng thủ F (`WardCaster`), `glyph_lifetime`.
- Gõ `ZZZ`: `CastChallenge` đã bắt buộc nhả phím rồi bấm lại (`_held`), giữ phím không tính hai lần.

## Chiều sâu khi bay (nhánh feature/flight-camera-depth, gói A)

- `FlightFeel` thêm hàm thuần (có test `tests/flight_depth_test.gd`): `roll_for(side_speed_local, full_speed)` (độ, dương = rẽ phải, trần `ROLL_MAX_DEG` 12), `shadow_params(height) -> Vector2(độ đậm, bán kính)` (`Vector2.ZERO` = không bóng), `dent_wanted(height)`, `dent_alpha(age)`. Hằng: `ROLL_*`, `SHADOW_*`, `DENT_*`.
- `CameraRig.fly_roll_deg` (độ, dương = rẽ phải): `FlightFx` đặt mỗi khung; tách khỏi `tilt_deg` của `CinematicCamera`. Camera xoay z = `tilt_deg - fly_roll_deg`.
- `FlightFx` đo vận tốc ngang **theo camera** (`camera_rig.global_basis`), chia `FlightPose.SIDE_FULL_SPEED`. Không đo theo `Body` vì `Body` tự xoay theo hướng bay nên vận tốc ngang so với nó luôn ~0.
- `FlightGroundFx` thêm `signal ground_sampled(height, point, normal, speed)` mỗi khung vật lý khi bay (height < 0 = không có đất; phát một lần với height -1 khi hết bay). Tia dài `FlightFeel.SHADOW_MAX_HEIGHT`; bụi vẫn chỉ hiện dưới `GROUND_DUST_HEIGHT`.
- `FlightShadowFx` (`scripts/fx/flight_shadow_fx.gd`, export `ground_fx`): quad bóng tròn dưới chân.
- `FlightRubbleFx` (`scripts/fx/flight_rubble_fx.gd`, exports `player/ground_fx/flight/flight_fx`): dải đá vụn (`GPUParticles3D`, trần 64 hạt) và vòng lõm khi `FlightController.dashed` (sát đất) và `FlightFx.hard_landing`, tối đa `DENT_MAX` vòng.
- `player.tscn`: thêm nodes `FlightShadowFx`, `FlightRubbleFx`.

## Bộ Phép Nguyên Tố — Milestone 2B (nhánh `feature/m2-arsenal`)

- `SpellSkill`: mở rộng cuối `EffectKind`: `NOVA = 3`, `STRIKE = 4`, `SLASH = 5`, `PRISON = 6`, `SIPHON = 7`, `BLACK_HOLE = 8` (Hư Không Hố Đen, `data/skills/void_singularity.tres`); thêm `@export var effect_duration_levels: PackedFloat32Array` và `duration_for(level: int) -> float`.
- `SpellCaster`: thêm `@export var elemental: ElementalArsenal`. Trong `_fire(skill)`, phép `effect_kind >= NOVA` cập nhật aim/xoay `body`, gọi `elemental.execute(skill, level, yaw, aim_pitch)` và phát `shake_requested` (không bật `beam_hitbox` và không phát `released`). `SpellRig` bỏ qua `effect_kind >= BARRAGE`.
- `ElementalArsenal` (`scripts/spell/elemental_arsenal.gd`, con của `Player`):
  - Signal: `elemental_triggered(kind, level, origin, target_pos, skill)`, `secondary_strike(origin, target_pos, radius, skill)`, `slash_wave_spawned(origin, velocity, width, roll_rad, max_range, skill)`, `zone_ticked(kind, origin, radius, skill)`, `cleared`.
  - API: `execute(skill, level, aim_yaw, aim_pitch)`, `tick(delta)`, `clear_active()`, `active_count()`. `BLACK_HOLE` hút nhẹ `Boss`, nuốt `BossProjectile`, kéo mảnh vỡ `RigidBody3D` vào tâm và phát nổ khi hết giờ.
  - `ArenaDirector.reset_encounter()` gọi `elemental.clear_active()` để dọn sạch vùng cháy/tia phụ/kiếm khí/trận pháp/hố đen còn sót.
- `ElementalSpellFx` (`scripts/spell/elemental_spell_fx.gd`): chỉ nghe signal từ `ElementalArsenal` và `SpellCaster` (hiện vòng định vị khi `STRIKE`/`BLACK_HOLE` ở `READY` và vòng tụ lửa khi `NOVA` ở `CHALLENGE`/`CAST`/`CHARGE`; nghe `zone_ticked` để tạo xung `pulse` ở hiệu ứng `BLACK_HOLE`/`SIPHON` gần `origin` nhất; thời gian sống FX `PRISON` = `max(skill.duration_for(level), PRISON_MIN_DURATION)`). Không đổi chữ ký/signal.
- `Boss`: thêm `signal chill_changed(active: bool)` và `apply_chill(multiplier: float, duration: float) -> void` (làm chậm tốc chạy & `_time_scale`, tự hết sau `duration` hoặc khi `apply_profile` / `_on_died`).
- `Stamina`: thêm `restore(amount: float) -> void` (cộng tối đa `max_stamina`, phát `changed`).
- `SoundSynth`: thêm `make_elemental_sound(kind: int) -> AudioStreamWAV`; `CombatAudio` thêm `@export var elemental: ElementalArsenal` phát qua bus `SFX`.

## Đại tu 3 Boss, AI Chiến thuật, 3 Map Hoành tráng & Perfect Parry (`feature/boss-arena-overhaul`)

- `ArenaTheme`: thêm `enum Layout { TWILIGHT_RUINS, FROST_SANCTUM, EMBER_CITADEL }`, `arena_radius` (`44–48 m`), `secondary_glow_color`.
- `DestructibleProp` (`scripts/world/destructible_prop.gd`, `StaticBody3D` layer 1 + `Hurtbox` layer 4 không vào `lock_target`): `signal shattered(prop, impact_origin)`, `is_intact()`, `apply_impact(damage, impact_origin, force)`, `shatter(impact_origin, force)` sinh mảnh vỡ `RigidBody3D` (Jolt). `ArenaDirector.reset_encounter()` khôi phục công trình đã vỡ.
- `BossAttack`: thêm `enum SkillKind { ATTACK, GUARD, BUFF, SUMMON_HAZARD, REPOSITION }`, `anti_air`, `guard_bypass`, `follow_up`, `support_duration`, `reposition_velocity`, `hazard_kind`, `hazard_count`, `shockwave_speed`. Giữ nguyên chữ ký `BossAttack.choose(...)`.
- `BossProfile`: thêm `enum TraitKind { NONE, IRON_COLOSSUS, FROST_DOMAIN, SKY_SERAPH }`, `poise_max`, `core_height`, `aerial_phase2`.
- `Boss`: giữ toàn bộ signal/hàm cũ; thêm `signal guard_changed(active: bool)`, `staggered(active: bool)`, `tactical_cue(cue: StringName)`, `trigger_stagger(duration)`, `add_poise_damage(amount)`, `filter_incoming_damage(amount, source, from_hurtbox)`. Tách logic chọn chiêu & né cột sang `BossAI` (`scripts/enemy/boss_ai.gd`) và thực thể hỗ trợ sang `BossHazard` (`scripts/enemy/boss_hazard.gd`).
- `BossAI` (2026-12-22, chỉ thêm): `can_chain(next, attacks, ctx)`, `choose_interrupt(attacks, ctx, last, repeat_count, roll)`. `follow_up` chỉ chạy khi chiêu đó nằm trong `attacks` của Boss và chỉ nối 1 đòn.
- `BossAI` (đợt 2, chỉ thêm): `lead_yaw(from, target_pos, target_vel, projectile_speed, strength, max_yaw)`, `gap_closers(attacks)`.
- `BossTactics` (`scripts/enemy/boss_tactics.gd`, `RefCounted`, đợt 3): giữ trạng thái và hằng số chiến thuật (nối đòn, cắt ngang khi niệm, đòn trễ, đón đầu, chống thả diều). `Boss.tactics` là thể hiện của nó. Các hằng `CHAIN_*`, `CAST_PUNISH_*`, `LEAD_*`, `DELAY_*`, `KITE_*` chuyển từ `Boss` sang `BossTactics`; signal và hàm công khai của `Boss` không đổi.
- `BossTactics` (đợt 3 mục 2, chỉ thêm): `watch_cover(boss, delta, target)`, `hunt_cover(boss, delta, target) -> bool`, `resolve_smash(boss)`, hằng `HIDE_*`, `SMASH_*`. Sóng xung kích và cột vỡ dùng lại `BossHazard` SHOCKWAVE_RING và `DestructibleProp.shatter`; không thêm signal, không đổi va chạm.
- `BossTactics` (đợt 3 mục 3, chỉ thêm): `pulse_crystals(boss, target)`, `hazard_count(boss)`, hằng `CRYSTAL_MATURE`, `PULSE_*`. Vùng băng dùng lại `BossHazard` CHILL_FIELD và `tactical_cue(&"summon")`.
- `BossTactics` (đợt 4A, chỉ thêm): `is_sky(boss)`, `dodge(boss, delta, ctx, flat) -> bool`, `orbit(boss, delta, seed_val)`, `air_kiting(delta, dist)`, hằng `DODGE_*`, `ORBIT_*`, `AIR_KITE_*`. Chỉ Thiên Khôi (`SKY_SERAPH`) đổi hành vi.
- `BossTactics` (đợt 4B, chỉ thêm): `jump_aim(a, target, flat)`, hằng `DIVE_*`, `LATE_CHAIN_ID`. `sky_barrage.follow_up = sky_dive` (chỉ nối từ giai đoạn 2). Điểm nhảy `_jump_point.y` là độ cao mặt sàn; thời gian bay tính theo độ cao xuất phát.
- `BossSquad` (`scripts/enemy/boss_squad.gd`, `RefCounted`, Hỗn Chiến, chỉ thêm): `join(boss)`, `has_turn(boss)`, `living()`, `separation(boss) -> Vector3`; hằng `MAX_ATTACKERS = 2`, `SEPARATION_DIST = 7`, `SEPARATION_SPEED = 4`. `Boss.squad` (null khi đấu đơn) và `Boss.has_turn() -> bool`. Lượt ra đòn chỉ chặn đòn do suy nghĩ/nối/cắt ngang/áp sát/đập trụ; bước lùi giữ khoảng cách không bị chặn.
- `BossSquad.flank_velocity(boss, target, speed) -> Vector3` (con chờ lượt vòng ra phía đối diện, `FLANK_*`), `present()`. `Boss.enrage()`: vào giai đoạn 2 ở lần đuổi kế tiếp, giữ nguyên máu (khác `force_phase_2`). Xác Boss tự giải phóng nên không giữ tham chiếu mà không `is_instance_valid`.
- Cú lướt (chỉ thêm): `signal Boss.dashed(direction, duration)` phát mỗi nhịp lướt; `BossDash` (`scripts/enemy/boss_dash.gd`, `BossTactics.dash`) có `update`, `cancel`, `reset`, `tick`, `winding()`. `BossTactics.dodge(...)` giữ chữ ký, nay áp cho cả 3 Boss; `DODGE_SPEED` 12 -> 18, `DODGE_TIME` 0.3 -> 0.25. BossFX/BossAudio nghe `dashed`.
- `ArenaDirector.Mode.RAID` (thêm cuối enum): cả 3 Boss trên Map 1, máu x `RAID_HEALTH_SCALE` (0.6), thắng khi cả ba chết; nhạc/ánh sáng theo một Boss chính. `active_bosses()` trả Boss chính và Boss phụ. `select_boss(1|2)` thoát RAID về BOSS_RUSH. Không đổi va chạm, không thêm signal.
- `Hurtbox`: thêm `@export var damage_scale: float = 1.0` và gọi `filter_incoming_damage` trên node chủ sở hữu `health` nếu có.
- `Hurtbox.hit_tick(damage, impulse := ZERO, source := null)` (CỘNG THÊM, `hit` giữ nguyên chữ ký): như `hit` nhưng đánh dấu đòn là nhịp sát thương lặp bằng `Health.last_damage_is_tick` (đúng trong lúc `Health.damaged` của đòn đó đang phát, tự về `false` sau đòn). `ElementalArsenal` dùng cho nhịp NOVA (lửa đất), SIPHON và BLACK_HOLE; cú nổ/chạm đầu vẫn là `hit`. `CinematicCamera._on_boss_hurt` và `MotionFx.on_boss_damaged` bỏ qua đòn tick (không hit-stop, không tia lửa, không rung, không ăn cửa sổ `FeedbackGate`); sát thương và số sát thương không đổi.
- `WardModel` & `Barrier`: thêm `PARRY_WINDOW := 0.28`, `raise(level = 1, allow_parry = false)`, `in_parry_window()`, `was_parried()`, `signal parried(source, damage)`. `WardCaster._unhandled_input` (phím `F`) gọi `try_use(true)` để bật Perfect Parry phản `BossProjectile` về Boss (`x1.6` tốc độ, `x2.0` sát thương) hoặc cộng `+60` Poise khi parry cận chiến.

## Impact Frame, Vật lý Địa hình/Cột đá & Chiến đấu Phức hợp (`feature/boss-arena-overhaul`)

- `PhysicsDebris` (`scripts/world/physics_debris.gd`, `RigidBody3D` layer 7 = `64`, nhóm `physics_debris`): va chạm với `World (1) | RagdollBones (2) | PlayerBody (8) | GroundFloor (16) | EnemyBody (32) | PhysicsDebris (64)`, không thuộc mask mặc định của `PlayerBody`.
  - API: `configure_shape(size, mat, mass, heavy_section)`, `set_visual_mesh(mesh)` (chỉ thay mô hình nhìn thấy, giữ va chạm; gỡ `material_override` nên mesh tự mang vật liệu), `arm_projectile(dmg, poise, attacker, duration)`, `set_slam_payload(dmg, poise)`, `set_kinetic_held(held)`, `is_kinetic_held()`, `fade_and_free(delay, fade_time)`.
  - Signal: `slammed(world_pos, strength, is_heavy)`, `hit_enemy(hurtbox, pos, damage)`.
- `DestructibleProp` (`scripts/world/destructible_prop.gd`): `enum VisualKind { RUNE_PILLAR, FROST_CRYSTAL, RUIN_WALL }` (mở rộng thêm tường đá vỡ `RUIN_WALL` trên Map 1 `TWILIGHT_RUINS`), trần `MAX_ACTIVE_DEBRIS = 48`; giữ nguyên 3 tầng vỡ — nứt/mẻ (`signal chipped(prop, impact_pos, color)`), chẻ đôi giữ gốc + khối trên nặng đổ đè (`signal cleaved(prop, cut_pos, cut_normal, top_chunk)`, `signal debris_slammed(impact_pos, strength)`, `cleave(cut_origin, cut_normal, impulse, cut_color) -> PhysicsDebris`), vỡ vụn `shatter()` gồm 4 `PhysicsDebris` tương tác + gạch vụn (giữ `_debris.size() == shard_count`), và `extract_chunk(from_pos) -> PhysicsDebris`.
- `GroundPhysicsFx` (`scripts/fx/ground_physics_fx.gd`, nhóm `ground_physics_fx`): pool cứng `MAX_CHUNKS = 48`, `MAX_SCARS = 24`. API: `spawn_gouge_trail(start, end, width, glow_color, seed)`, `spawn_crater(center, radius, strength, glow_color, seed)`, `blast_nearby_debris(origin, radius, impulse)`, `clear_active()`.
- `ImpactFrameOverlay` (`scripts/fx/impact_frame_overlay.gd` + `shaders/impact_frame.gdshader`): `trigger(world_pos, duration = 0.048, invert = true) -> bool` (giãn cách tối thiểu `MIN_COOLDOWN = 0.42 s`), `set_reduced_flashes(bool)` (nối từ `PauseMenu.reduce_flashes_changed`), `clear_active()`.
- `ImpactBurstFx` (`scripts/fx/impact_burst_fx.gd`, nhóm `impact_burst_fx`): `spawn_starburst(...)`, `spawn_shock_disc(...)`, `spawn_ground_smoke(...)`, `clear_active()`.
- `WardRig`: bổ sung chùm 7 ô lục giác phát sáng khi `hit_absorbed` / `parried`.
- `Player` (`scripts/player.gd`): thêm `signal plunge_started`, `signal plunge_landed(world_pos, fall_speed)`, `signal flight_wall_impacted(world_pos, normal, impact_speed)`, `can_air_plunge() -> bool`, `start_air_plunge() -> bool`, `is_plunging() -> bool`. `SpringArm3D` (`scenes/player/player.tscn`) dùng `SphereShape3D` (`radius = 0.26`) với `collision_mask = 1 | 16` (`17`).
- `PlayerCombat` (`scripts/combat/player_combat.gd`): combo 3 nhịp (`COMBO_WINDOW = 0.78 s`, `combo_step`, `try_attack()` vẫn trả `false` khi đang bay/chọn phép), `CHARGE_HOLD_TIME = 0.28 s` (`try_heavy_smash()`), `try_air_plunge()`, `try_riposte()` (hoặc `try_attack()` khi `barrier.consume_riposte()` true). Signal mới: `combo_attacked(step, is_heavy, is_riposte)`, `heavy_smashed(origin, dir, power)`, `riposte_landed(origin, dir)`.
- `KineticGrasp` (`scripts/combat/kinetic_grasp.gd`, phím `E`, action `kinetic`): nhấc tối đa `3` `PhysicsDebris` (hoặc `extract_chunk` từ `DestructibleProp`, hoặc Force Pulse phản `BossProjectile`), phím `E` lần 2 / `LMB` phóng về tâm ngắm/`LockOn`. Signal: `grasped(count)`, `launched(count, target_pos)`, `force_pulsed(origin, deflected_count)`. API: `try_grasp_or_launch()`, `launch_all()`, `clear_held()`, `has_held_debris()`, `held_count()`.
- `Barrier` (`scripts/spell/ward/barrier.gd`): thêm `RIPOSTE_WINDOW = 0.85`, `has_riposte_window()`, `consume_riposte()`, `clear()`.
- `SpellCaster`, `ElementalArsenal`, `BarrageRig`, `BossProjectile`:
  - `SpellCaster`: phím `R` (`spell_rotate`) / cuộn chuột khi ngắm hoặc giữ phép gọi `rotate_spell_mode()` (`SLASH_ROTATIONS = [0, 35, 90, -35]`, đảo `spread_mode`); tiêu thụ `Barrier.consume_riposte()` để tung phép tức thì >= cấp 2 (`riposte_cast`); tia `BEAM` cắt đạn `BossProjectile` giữa không (`clash_triggered`, hoàn `+5` mana mỗi đạn).
  - `ElementalArsenal.execute(..., slash_roll_deg := 0.0, spread_mode := false)`: giữ tương thích gọi 4 đối số; `SLASH` xoay mặt phẳng chém, chẻ đôi `DestructibleProp` (`cleave`), cắt `BossProjectile` và cày rãnh `GroundPhysicsFx`; `STRIKE` Focus/Spread; `BLACK_HOLE` hút & bắn `PhysicsDebris` nhóm `physics_debris`.
  - `BarrageRig.set_spread_mode(enabled)`, `BossProjectile.shatter_by_clash(burst_color)` & `deflect_toward(new_dir, attacker, speed_mult)`.

## Bay đâm tường theo bậc tốc độ (`feature/map1-scale-impact`, việc B)

- `WallImpactTier` (`scripts/fx/wall_impact_tier.gd`, `RefCounted`, hàm tĩnh): `enum Level { LIGHT, MEDIUM, HEAVY, CRASH }`, `MIN_SPEED = 8.0`, `level_for(impact_speed) -> int` (`-1` nếu dưới `MIN_SPEED`), `for_speed(impact_speed) -> Dictionary` (khóa `level`, `hit_stop`, `shake`, `chips`, `dust`, `dust_scale`, `sparks`, `power`). Chỉ thêm bậc ở **cuối** enum.
- `Player.flight_wall_impacted(world_pos, normal, impact_speed)`: chữ ký giữ nguyên; nay phát từ `impact_speed >= 8.0` (trước đây `10.5`). Phản ứng vật lý giữ nguyên: `>= 10.5` trượt bám tường, `>= 13.0` bật nảy + gây sát thương công trình; `8.0–10.5` chỉ có hiệu ứng.
- Khựng cục bộ: `Player` giữ `velocity = 0` trong `hit_stop` giây thực (`0.0 / 0.04 / 0.07 / 0.10`) rồi trả vận tốc nảy; gọi `Animator.apply_hit_stop(duration, 0.05)`. Không chạm `Engine.time_scale`. `PlayerAnimation.apply_hit_stop`: khi đang khựng, cú có `scale` thấp hơn thắng (cú nhẹ không nâng `scale` lên).
- `WallChipSpawner` (`scripts/fx/wall_chip_spawner.gd`, hàm tĩnh): `spawn(parent, at, normal, count, power, tint, seed_value) -> int`. Mảnh vào nhóm `prop_debris` (chung trần `MAX_ACTIVE_DEBRIS = 48`) và nhóm `wall_chip` (trần `MAX_WALL_CHIPS = 16`); hết ngân sách thì bỏ bớt mảnh mới, không đẩy mảnh vỡ công trình ra. Layer `0`, mask `1 | 8 | 16` (giống mảnh vỡ `DestructibleProp`).
- `MotionFx`: chùm bụi/tia lửa dựng ở mức tối đa (`IMPACT_DUST_MAX = 40`, `IMPACT_SPARK_MAX = 16`), chỉnh `amount_ratio` mỗi lần phát. `CombatAudio` nghe `flight_wall_impacted` (tái dùng stream có sẵn, bus `SFX`).
- `Boss.lose_radius`: `75.0 -> 130.0` (lớn hơn đường kính sân Map 1 `120 m`).


## Vòm sập được trên Map 1 (`feature/map1-arch`, CỘNG THÊM)

- `CollapsibleArch` (`scripts/world/collapsible_arch.gd`, `Node3D`): `signal collapsed(lintel: PhysicsDebris)`, `setup(supports: Array[DestructibleProp], material: Material)` (gọi trước khi vào cây), `has_collapsed() -> bool`. Cú chạm đất hoặc trúng Boss của xà được chuyển tiếp qua `debris_slammed` của trụ đỡ thứ nhất.
- `PhysicsDebris.GROUP_NO_GRASP` (`&"no_grasp"`): khối trong nhóm này `KineticGrasp` không nhấc.
- `ArenaBuilder._add_destructible_prop` nay trả về `DestructibleProp`.
- `PhysicsDebris.fade_and_free(delay, fade_time)` (`fix/debris-fade`): chữ ký giữ nguyên. Đây là hẹn giờ; mảnh còn va chạm, sát thương và nhấc được cho tới khi hết `delay`. Gọi nhiều lần thì hạn sớm hơn thắng; `set_kinetic_held(true)` huỷ hạn, thả ra hẹn lại `RELEASED_LIFE`.

## Phản hồi khi bị đánh (`feature/hit-feedback`)
- `HurtOverlay` (CanvasLayer 0, `scripts/fx/hurt_overlay.gd`, node trong `world.tscn`): `@export player`, `set_reduced_flashes(enabled: bool)`, `screen_angle(at: Vector3) -> float`. Chỉ nghe `Health.damaged`/`changed`.
- **Bỏ** `DamageFlash` (`scripts/ui/damage_flash.gd` và node `Player/UI/DamageFlash`), `HurtOverlay` thay vai trò.
- `Boss.tactical_cue` thêm giá trị `&"charge"` (Thiết Khôi bắt đầu nạp xung phong).

## Sân Hỗn Chiến (`feature/raid-map`)
- `ArenaTheme.outer_cover_radius: float` (0 = không có; chỉ bố cục TWILIGHT_RUINS). `arena_radius` tối đa 75.
- `ArenaDirector.RAID_THEME`, `RAID_LOSE_RADIUS`: vào `Mode.RAID` đổi sang map Hỗn Chiến, thoát thì trả lại theme trước đó.
- Capsule thân và hurtbox trong `boss.tscn` là `resource_local_to_scene` (mỗi Boss một bản).
- `Boss` bước lên bậc cao tối đa `STEP_UP_HEIGHT` khi ở `State.CHASE`.

## Khoảnh khắc kết trận (`feature/finisher`, CỘNG THÊM)
- `CinematicCamera.watch_defeat(member: Boss)`: Boss phụ Hỗn Chiến gục thì slow-mo + zoom.
- `CameraRig.fov_punch`, `punch_fov(amount, time)`: kênh giật FOV của impact frame, không ghi đè `fov_zoom`.
- `MatchOverlay.VICTORY_DELAY`, `DEFEAT_DELAY`: `is_open()` chỉ đúng sau độ trễ.

## Chuỗi hợp thể Hỗn Chiến (`feature/fusion-sequence`, CỘNG THÊM)
- `FusionSequence` (con của `ArenaDirector`, `director.fusion`): `signal finished`; `start(corpses, center, shift)`, `skip()`, `cancel()`, `running`.
- `VoidShift` (`RefCounted`): `capture(rig, built_root)`, `apply(weight)`, `restore()`.
- `Boss.keep_corpse`: true thì xác không tự tan (Hỗn Chiến).
- Hỗn Chiến: hạ cả 3 thì `state` giữ `FIGHTING` cho tới khi chuỗi xong mới thành `VICTORY`.

## Hư Không Khôi (`feature/void-boss`, CỘNG THÊM)
- `BossProfile.telegraph_color`: màu vùng báo/sóng/vùng để lại; alpha 0 = theo `glow_color`. `Boss.danger_color()`.
- `Boss.base_overlay: Material`: lớp phủ khi thân không lóe/không báo đòn.
- `VoidTraits` (con của Boss): `pulling`, `PULL_ID`, `PULL_SPEED`, `PULL_RADIUS`, `PULL_STOP`. Kéo Player bằng `move_and_collide`, không đổi `Player` hay mask/layer.
- `ArenaDirector`: `VOID_PROFILE`, `void_phase`, `retry()` (nút "Đấu lại" gọi thay `reset_encounter()`; `reset_encounter()` vẫn làm lại từ đầu).
- `FusionSequence.remove_core()`, `tint_now(shift)`.
- **Đổi hành vi** so với `feature/fusion-sequence`: chuỗi xong không còn thành `VICTORY`; `state` giữ `FIGHTING` tới khi Boss hợp thể gục.

## Chiêu riêng Hư Không Khôi và log trận (đã gộp `main`, CỘNG THÊM)
- `Boss`: thêm `signal attack_struck(attack: BossAttack)`, phát đúng lúc đòn đánh ra.
- `VoidZone` (`Node3D`, group `boss_hazard`): `signal erupted`, `enum Kind { RIFT, ECHO }`, `contains(point) -> bool`.
- `VoidSkills` (con của `VoidTraits`): `signal zone_opened(zone: VoidZone)`, `setup(boss)`, `pending(kind) -> int`, `clear()`.
- `VoidFx`: `setup(boss, traits, skills)`. `VoidTraits.skills`, `VoidTraits.fx`.
- `BossFX.snapshot_ghost(skeleton, color, alpha) -> Skeleton3D` (static; vật liệu ở meta `material`).
- `MatchLog` (node trong `world.tscn`): chỉ nghe `ArenaDirector.state_changed`, `Health.damaged`, `Mana.changed`.
- Sụp Đổ: `VoidSkills.COLLAPSE` (`data/boss/void_collapse.tres`, không nằm trong `BossProfile.attacks`), `VoidSkills.collapse_due`; `VoidTraits.PULL_IDS`.
- `Boss` để lại vùng băng theo `danger_color()` (Băng Vệ không đổi màu).

## Đại kiếm (2026-12-26, chỉ thêm)
- `ItemData.two_handed_heavy: bool` (mặc định false): mặc ở `hand_right` thì đổi bộ dáng.
- `Player.on_equipment_changed(slot, item)` và `PlayerAnimation.on_equipment_changed(slot, item)`: nối từ `Inventory.equipment_changed`.
- `PlayerAnimation.greatsword_library: AnimationLibrary` (clip `idle`, `run`, `dash`, `backstep`, thêm vào AnimationPlayer dưới tên `gs`). Trống thì bỏ qua.
- (bước 2, chỉ thêm) `PlayerCombat`: signal `greatsword_swung(step)`, `swing_cancelled`; hàm `is_swinging()`, `cancel_swing()`, `on_ragdoll_started()`, `on_equipment_changed()`. Với đại kiếm, `attacked`/`combo_attacked` phát lúc lưỡi kiếm quét tới, không phải lúc bấm.
- `Player`: `can_melee()`, `begin_melee_swing(lock_time, step_time, step_speed)`, `cancel_melee_swing()`.
- `PlayerAnimation`: `on_greatsword_swung(step)`, `on_swing_cancelled()`.
- (bước 3, chỉ thêm) `GreatswordFX`: signal `whoosh(step)`, `trail_point_count()`. `PlayerAnimation.is_hit_stopped()`. `CombatAudio.greatsword_fx`, `SoundSynth.make_heavy_swing(step)`.
- (tăng tốc, chỉ thêm) `Player`: signal `rush_changed(is_rushing)`, `rush_braked`; `is_rushing()`, `is_heavy_weapon()`. `PlayerAnimation.on_rush_changed(is_rushing)`. `CameraRig.height_drop`, `set_shake_scale(value)`. `PauseMenu` signal `shake_scale_changed(value)`.
- Với đại kiếm, `heavy_smashed` của đòn kết phát lúc lưỡi kiếm chạm đất (`GS_SLAM_TIME`), sau `combo_attacked`.
- (Đợt A, `feature/greatsword-air-guard`, chỉ thêm):
  - `SkyGrounding` (`scripts/enemy/sky_grounding.gd`, `RefCounted`): `register_hit(is_sky_aerial) -> float`, `tick(delta)`, `reset()`. `Boss.sky_grounding`, `Boss.register_jump_slash_hit() -> bool`.
  - `SwordGuard` (`scripts/combat/sword_guard.gd`, `Node`): signals `guard_changed(active)`, `blocked(damage_taken, direction)`, `parried(source, damage)`, `guard_broken`; `is_guarding()`, `in_parry_window()`, `was_parried()`, `knockback_blocked()`, `has_riposte_window()`, `consume_riposte()`, `try_start_guard()`, `stop_guard()`, `intercept(...)`, `notify_parried_projectile(...)`.
  - `Hurtbox`: thêm `@export var sword_guard: SwordGuard`. `WardCaster`, `KineticGrasp`, `WardSlotHud`: thêm `@export var loadout: Loadout`.
  - `Player`: signal `jump_slash_started(target)`; `set_guarding(active)`, `is_guarding()`, `is_jump_slashing()`. `PlayerCombat`: `@export var sword_guard: SwordGuard`, `trigger_jump_slash(target)`. `PlayerAnimation`: `set_guarding(active)`.
- (Đợt B, `feature/greatsword-charge-dash`, chỉ thêm):
  - `Player`: `begin_melee_swing` thêm tham số tùy chọn `drag: float = -1.0`; thêm `set_gs_charging(active)`, `is_gs_charging()`.
  - `PlayerCombat`: signal `greatsword_charge_changed(active)`; thêm `is_gs_charging()`, `gs_contact_time()`.
  - `PlayerAnimation`: `set_gs_charging(active)`. `greatsword.tres` thêm clip `charge_hold`.
- (Đợt C, `feature/greatsword-rush-fx`, chỉ thêm):
  - `SoundSynth.make_heavy_dash() -> AudioStreamWAV`. `greatsword.tres` thêm clip `rush`.
  - `PlayerAnimation`: thêm state `HeavyRush` (nghe `on_rush_changed`).
- (Đợt D, `feature/greatsword-rage-skills`, chỉ thêm):
  - `Rage` (`scripts/combat/rage.gd`, `Node`): `signal changed(current, maximum)`, `add(amount)`, `try_use(cost) -> bool`, `reset()`, `tick(delta)`.
  - `GreatswordSkills` (`scripts/combat/greatsword_skills.gd`, `Node`): `enum SkillId { WHIRLWIND, THRUST }`, `signal skill_used(skill_id)`, `signal skill_cancelled`, `try_use(skill_id) -> bool`, `cancel()`, `cooldown_left(skill_id) -> float`.
  - `GreatswordHud` (`scripts/ui/greatsword_hud.gd`, `Control`): thanh Nộ và 2 ô phím `1–2` khi cầm đại kiếm.
  - `PlayerAnimation`: `on_greatsword_skill_used(skill_id)`, `on_greatsword_skill_cancelled()`. `greatsword.tres` thêm clip `spin`, `thrust`.
- (Hoàn thiện, `feature/greatsword-polish`, chỉ thêm):
  - `PlayerCombat`: thêm `last_heavy_hit_enemy() -> bool` (`ArenaDirector` chỉ kích hoạt Impact Frame khi đòn bổ nặng trúng Hurtbox). Cân bằng stamina: combo `16 / 16 / 22`, tụ lực `28`, chém đà `20`, nhảy chém `25` (`Player.JUMP_SLASH_STAMINA`); `player.tscn` trả `max_stamina = 100.0`.
  - `GreatswordFX`: thêm `LIGHT_STOP_TIME := 0.045`, `LIGHT_STOP_SCALE := 0.12` (khựng nhẹ theo bậc cho đòn thường/chém đà); vệt chém dùng `shaders/greatsword_trail.gdshader` 2 kênh (`edge_color`/`body_color`/`core_color` + alpha theo tuổi đoạn vệt); `ChargeAura` (`MeshInstance3D`, `mesh = null`) gắn theo `Socket_HandRight` với `OmniLight3D` + `GPUParticles3D` (`ChargeEmbers`) khi tụ lực.
  - `MotionFx`: thêm `FOV_CHARGE_COMPRESS := -4.0`, `FOV_CHARGE_RELEASE := 6.0` (nén/nhả FOV khi tụ lực đại kiếm).
- (Nâng cấp Pose & Cân bằng, `feature/greatsword-pose-upgrade`, chỉ thêm):
  - `Player`: `JUMP_SLASH_MAX_HORIZ := 14.0`, `JUMP_SLASH_MAX_HEIGHT := 9.0`, `JUMP_SLASH_MIN_HEIGHT := 1.2`; `_process_jump_slash` lái hướng và xoay `_body` theo `CameraRig.lock_point_of(_jump_slash_target)`.
  - `PlayerCombat`: thêm signals `greatsword_charge_progress(ratio: float, tier: int)` và `greatsword_wave_launched(origin: Vector3, dir: Vector3)`; hằng 3 bậc `GS_CHARGE_TIER_TIMES`, `GS_CHARGE_MULTS`, `GS_CHARGE_POISES`, `GS_CHARGE_SCALES`; hỗ trợ giữ `&"aim"` (RMB) tụ lực tức thì (giữ nguyên LMB `>= 0.22 s`); phát `greatsword_swung(3)` (JumpSlash) và `greatsword_swung(4)` (DashSlash); tụ lực Lv3 tung sóng kiếm 14 m (`1.0x` sát thương, `15.0` Poise).
  - `PlayerAnimation`: thêm OneShot `JumpSlashShot` (`gs/jump_slash`) và `DashSlashShot` (`gs/dash_slash`), xử lý `step = 3, 4` trong `on_greatsword_swung` và hủy ở `on_swing_cancelled`.
  - `GreatswordHud`: thêm `@export var combat: PlayerCombat` (nối `UI/GreatswordHud` trong `player.tscn`), thanh tụ lực 3 khúc hiện khi `tier > 0`.
  - `GreatswordFX`: hỗ trợ `step = 0..4` (`TRAIL_END`/`TRAIL_LIFE`, clamp `whoosh` `0..2`), nghe `greatsword_wave_launched` dựng sóng kiếm khí 14 m.
  - `SwordGuard` & `BossProjectile`: `in_parry_window()` (`0.20 s` đầu) parry **360°** (kiểm tra trước `WardModel.arc_blocks`), đỡ thường sau `0.20 s` giữ cung ±70° phía trước; `BLOCK_STAMINA_COST := 13.0`.
- (Đợt 1 Chiều sâu Hành động, `feature/action-depth-w1`, chỉ thêm):
  - `Player` (`scripts/player.gd`):
    - Signals: `chain_dashed(dir: Vector3, step_index: int)`, `slide_braked(pos: Vector3, dir: Vector3)`.
    - Constants: `CHAIN_DASH_WINDOW := 0.25`, `CHAIN_DASH_STAMINA := 20.0`, `CHAIN_DASH_MAX_STEPS := 1`, `DOUBLE_DASH_DURATION := 0.34`, `SLIDE_BRAKE_DURATION := 0.22`, `ROLL_ATTACK_WINDOW := 0.28`.
    - Methods: `has_move_input() -> bool`, `is_chain_dashing() -> bool`, `is_slide_braking() -> bool`, `in_roll_attack_window() -> bool`, `roll_attack_kind() -> int` (`0` = none, `1` = roll/dash/double_dash, `2` = backstep), `consume_roll_attack() -> int`.
  - `PlayerCombat` (`scripts/combat/player_combat.gd`):
    - Signal: `greatsword_combo_ended` (chỉ phát khi `_gs_time` hết tự nhiên tại `chain_t + GS_WINDOW`, không phát khi `cancel_swing()`).
    - Constants Roll-Attack (`step = 5`): `GS_ROLL_ATK_MULT := 1.35`, `GS_ROLL_ATK_CONTACT := 0.20`, `GS_ROLL_ATK_ACTIVE := 0.14`, `GS_ROLL_ATK_CHAIN := 0.42`, `GS_ROLL_ATK_LOCK := 0.54`, `GS_ROLL_ATK_STEP_TIME := 0.24`, `GS_ROLL_ATK_STEP_SPEED := 8.0`, `GS_ROLL_ATK_DRAG := 28.0`, `GS_ROLL_ATK_KB := 8.0`, `GS_ROLL_ATK_KB_UP := 3.5`, `GS_ROLL_ATK_POISE := 22.0`, `GS_ROLL_ATK_STAMINA := 18.0`.
    - Constants Backstep-Lunge (`step = 6`): `GS_BACKSTEP_LUNGE_MULT := 1.5`, `GS_BACKSTEP_LUNGE_CONTACT := 0.18`, `GS_BACKSTEP_LUNGE_ACTIVE := 0.15`, `GS_BACKSTEP_LUNGE_CHAIN := 0.42`, `GS_BACKSTEP_LUNGE_LOCK := 0.54`, `GS_BACKSTEP_LUNGE_STEP_TIME := 0.28`, `GS_BACKSTEP_LUNGE_STEP_SPEED := 15.0`, `GS_BACKSTEP_LUNGE_DRAG := 36.0`, `GS_BACKSTEP_LUNGE_KB := 10.0`, `GS_BACKSTEP_LUNGE_KB_UP := 0.5`, `GS_BACKSTEP_LUNGE_POISE := 26.0`, `GS_BACKSTEP_LUNGE_STAMINA := 20.0`.
    - Baton: `BATON_ROLL_ATK_MULT := 1.35` (kèm `knockback_up = 1.8` trong `try_attack()` khi đang ở cửa sổ roll-attack).
    - `greatsword_swung(5)` / `greatsword_swung(6)` nối tiếp được sang `attack2` (`step = 1`) sau `0.42 s` và cộng `+18.0` Nộ khi trúng.
  - `PlayerAnimation` & `data/anim/greatsword.tres`:
    - `greatsword.tres` thêm 5 clip không lặp: `slide_brake` (`0.38 s`), `double_dash` (`0.42 s`), `roll_attack` (`0.55 s`), `backstep_lunge` (`0.55 s`), `settle` (`0.75 s`).
    - `PlayerAnimation`: mở rộng `HEAVY_SWING_SHOTS` (thêm `"RollAttackShot"`, `"BackstepLungeShot"`); thêm `HEAVY_DASH_SHOTS` (`["DashShot", "BackstepShot", "DoubleDashShot", "SlideBrakeShot"]`), `HEAVY_SKILL_SHOTS` (`["SpinShot", "ThrustShot"]`), `SETTLE_IDLE_DELAY := 0.12`, `SETTLE_COOLDOWN := 1.2`; thêm OneShots `SettleShot` (`gs/settle`, `0.08`/`0.14`), `DoubleDashShot` (`gs/double_dash`, `0.05`/`0.16`), `SlideBrakeShot` (`gs/slide_brake`, `0.05`/`0.16`), `RollAttackShot` (`gs/roll_attack`, `0.05`/`0.16`), `BackstepLungeShot` (`gs/backstep_lunge`, `0.05`/`0.16`); thêm `on_chain_dashed(dir, step_index)`, `on_slide_braked(pos, dir)`, `on_greatsword_combo_ended()`.
  - `GreatswordFX` (`scripts/fx/greatsword_fx.gd`) & `MotionFx` (`scripts/fx/motion_fx.gd`):
    - `GreatswordFX`: mở rộng `TRAIL_END` (`[0.46, 0.46, 0.60, 0.55, 0.48, 0.46, 0.45]`) & `TRAIL_LIFE` (`[0.12, 0.12, 0.18, 0.18, 0.16, 0.16, 0.15]`) cho `step = 0..6`; nối `player.slide_braked` sinh `GPUParticles3D` tia lửa (`BRAKE_SPARK_COUNT := 20`, `BRAKE_SPARK_LIFE := 0.30`) + bụi (`BRAKE_DUST_COUNT := 10`, `BRAKE_DUST_LIFE := 0.38`) tại điểm kéo kiếm (`BRAKE_DRAG_SIDE := 0.45`, `BRAKE_DRAG_BACK := 0.35`, `BRAKE_DRAG_HEIGHT := 0.06`), tự hủy sau `BRAKE_CLEANUP_TIME := 0.6`.
    - `MotionFx`: hằng `CHAIN_AFTERIMAGES := 3`, `CHAIN_AFTERIMAGE_INTERVAL := 0.045`, `CHAIN_SHAKE_SCALE := 0.85`, `CHAIN_FOV_BONUS := 2.0`, `CHAIN_FOV_HOLD := 0.42`, `CHAIN_TRAIL_HOLD := 0.55`; nối `chain_dashed` (vệt gió, bụi, `3` dư ảnh, rung `BOOST_SHAKE.x * 0.85`, FOV `BOOST_FOV + 2.0`) và `slide_braked` (bụi + `BRAKE_SHAKE`, khử trùng lặp trong cùng physics frame với `rush_braked`).
  - `SoundSynth` (`scripts/audio/sound_synth.gd`) & `CombatAudio` (`scripts/audio/combat_audio.gd`):
    - `SoundSynth`: `static func make_chain_dash() -> AudioStreamWAV` (`0.24 s`, seed `BASE_SEED + 25`) và `static func make_slide_brake() -> AudioStreamWAV` (`0.32 s`, seed `BASE_SEED + 26`).
    - `CombatAudio`: nạp sẵn `_chain_dash` & `_slide_brake` trong `_ready()`, nối `player.chain_dashed` (`_play(..., -3.0)` bus `&"SFX"`) và `player.slide_braked` (`_play(..., -2.5)` bus `&"SFX"`).
- (Đợt 2 Chiều sâu Hành động, `feature/action-depth-w2`, chỉ thêm):
  - `Player` (`scripts/player.gd`):
    - Signals: `run_started(dir: Vector3)`, `hard_stopped(pos: Vector3, dir: Vector3, speed: float)`, `pivoted_180(new_dir: Vector3)`, `heavy_landed(world_pos: Vector3, fall_speed: float)`, `exhausted_changed(is_exhausted: bool)`.
    - Constants: `RUN_START_MIN_SPEED := 3.5`, `RUN_START_COOLDOWN := 0.55`, `HARD_STOP_MIN_SPEED := 4.5`, `HARD_STOP_COOLDOWN := 0.45`, `PIVOT_MIN_SPEED := 4.5`, `PIVOT_MIN_ANGLE_DEG := 135.0`, `PIVOT_COOLDOWN := 0.45`, `HEAVY_LAND_SPEED := 8.0`, `HEAVY_LAND_LOCK := 0.22`, `EXHAUSTED_ENTER_RATIO := 0.20`, `EXHAUSTED_EXIT_RATIO := 0.30`.
    - Method: `is_exhausted() -> bool` (nối `_stamina.changed` với hysteresis `< 20%` vào / `>= 30%` thoát).
  - `PlayerAnimation`, `assets/characters/player.glb` & `data/anim/greatsword.tres`:
    - `player.glb` (`tools/build_player.py` -> `tools/build_player_xbot.py`): giữ `52` xương (+ 6 socket), `49,112` tam giác, tăng lên `29` clip (thêm `run_start`, `hard_stop`, `pivot_180`, `land_heavy`, `exhausted_idle` lặp).
    - `greatsword.tres` (`tools/bake_greatsword.gd`): thêm 5 clip `gs/run_start` (`0.25 s`), `gs/hard_stop` (`0.38 s`), `gs/pivot_180` (`0.28 s`), `gs/land_heavy` (`0.42 s`), `gs/exhausted_idle` (`1.60 s`, lặp).
    - `PlayerAnimation`: mở rộng `REQUIRED_CLIPS`, `LOOPING_CLIPS` (`&"exhausted_idle"`), `GROUND_STATES` (`&"ExhaustedIdle"`), `HEAVY_STATES` (`&"HeavyExhaustedIdle"`); thêm `TRANSITION_SHOTS` (`["RunStartShot", "Pivot180Shot", "HardStopShot", "LandHeavyShot"]`), `HEAVY_TRANSITION_SHOTS` (`["HeavyRunStartShot", "HeavyPivot180Shot", "HeavyHardStopShot", "HeavyLandHeavyShot"]`); thêm state `ExhaustedIdle` / `HeavyExhaustedIdle` và 8 OneShot chuyển pha (`RunStartShot`/`HeavyRunStartShot` `0.05`/`0.12`, `Pivot180Shot`/`HeavyPivot180Shot` `0.04`/`0.10`, `HardStopShot`/`HeavyHardStopShot` `0.05`/`0.12`, `LandHeavyShot`/`HeavyLandHeavyShot` `0.04`/`0.14`); thêm `on_run_started(dir)`, `on_hard_stopped(pos, dir, speed)`, `on_pivoted_180(new_dir)`, `on_heavy_landed(world_pos, fall_speed)`, `on_exhausted_changed(is_exhausted)`.
  - `MotionFx` (`scripts/fx/motion_fx.gd`):
    - Constants: `HARD_STOP_SHAKE_SCALE := 0.8`, `HEAVY_LAND_DUST_RATIO := 0.55`, `HEAVY_LAND_DUST_SCALE := 1.15`, `HEAVY_LAND_SHAKE := Vector2(0.045, 0.25)`.
    - Nối `hard_stopped` (bụi chân + `BRAKE_SHAKE * 0.8`), `pivoted_180` (bụi chân tại `player.global_position`), `heavy_landed` (`_fire_burst(world_pos + Vector3.UP * 0.1, 0.55, 0.0, 1.15)` + `HEAVY_LAND_SHAKE`).
  - `SoundSynth` (`scripts/audio/sound_synth.gd`) & `CombatAudio` (`scripts/audio/combat_audio.gd`):
    - `SoundSynth`: `static func make_hard_stop() -> AudioStreamWAV` (`0.28 s`, seed `BASE_SEED + 27`) và `static func make_heavy_land() -> AudioStreamWAV` (`0.34 s`, seed `BASE_SEED + 31`).
    - `CombatAudio`: nạp sẵn `_hard_stop` & `_heavy_land` trong `_ready()`, nối `player.hard_stopped` (`_play(..., -3.5)` bus `&"SFX"`) và `player.heavy_landed` (`_play(..., -1.5)` bus `&"SFX"`).

### Chiều sâu Hành động — Đợt 3 (`feature/action-depth-w3`)
- `LookAtModifier` (`scripts/anim/look_at_modifier.gd`, kế thừa `SkeletonModifier3D`) & `LookAtRig` (`scripts/anim/look_at_rig.gd`, gắn trong `scenes/player/player.tscn` sau `FlightPoseRig`):
  - Tự gắn `LookAtModifier` vào `Skeleton3D` sau `AnimationTree` để xoay `Head` (`±28°` yaw / `±20°` pitch), `Neck` (`±14°` / `±10°`), `Chest` (`±10°` / `±6°`) hướng về `LockOn.target`; hạ weight về `0` khi lăn, knockdown/ragdoll, bay, đỡ, lao công kích hoặc đang chém/gồng.
  - Bổ sung nghiêng thân khi ôm cua (`BANK_MAX_DEG := 8.0` trên `Spine`/`Chest`) và trễ cổ tay `Hand_L` khi phanh gấp (`WRIST_LAG_MAX_DEG := 10.0`).
  - Helper public phục vụ test/inspect: `get_look_weight()`, `get_head_yaw_deg()`, `get_bank_deg()`, `get_wrist_lag_deg()`.
- `PlayerAnimation` (`scripts/player_animation.gd`):
  - Signal mới: `foot_planted(foot_side: StringName, intensity: float)`, `weapon_scraped(pos: Vector3)`.
  - Gắn Call Method track (`TYPE_METHOD`) lên `hard_stop`, `gs/hard_stop`, `gs/slide_brake` (qua `_attach_motion_event_tracks()` có guard `_ensure_method_keys`), và phát nhịp bước chân theo pha mô phỏng (`LOCO_CYCLE_SEC := 0.80`, `RUSH_CYCLE_SEC := 0.48`) với debounce mô phỏng `_foot_cd` (`0.14 s`) / `_scrape_cd` (`0.10 s`).
- `MotionFx` (`scripts/fx/motion_fx.gd`), `SoundSynth` (`scripts/audio/sound_synth.gd`) & `CombatAudio` (`scripts/audio/combat_audio.gd`):
  - `MotionFx`: thêm `_step_dust: GPUParticles3D` (`amount = 8`, `lifetime = 0.35`), nối `Animator.foot_planted` (`_on_foot_planted`) và `Animator.weapon_scraped` (`_on_weapon_scraped`).
  - `SoundSynth`: `static func make_footstep(heavy: bool = false) -> AudioStreamWAV` (`BASE_SEED + 32` / `+ 33`).
  - `CombatAudio`: nạp sẵn `_footstep_light` & `_footstep_heavy`, nối `Animator.foot_planted` phát trên bus `&"SFX"`.

### Hoàn thiện Đại kiếm Asta & Trọng lượng Kiếm (`feature/sword-weight-prototype`, bổ sung)
- `Player` (`scripts/player.gd`): thêm `is_rolling() -> bool`, `const ROLL_BUFFER_TIME := 0.15`; thu `ROLL_ATTACK_WINDOW` từ `0.28` còn `0.15`.
- `PlayerCombat` (`scripts/combat/player_combat.gd`): thêm `const ATTACK_BUFFER_TIME := 0.15` cho đòn nối/chém; `trigger_jump_slash` xóa đạn phép trong `2.8 m`; đòn tụ lực nới scale hitbox `+0.20`.
- `GreatswordSkills` (`scripts/combat/greatsword_skills.gd`): thêm `signal black_hurricane_deflected(origin: Vector3, count: int)` — `WHIRLWIND` chém vỡ `BossProjectile` trong bán kính `3.4 m` (+`4.0` Nộ/đạn).
- `LookAtModifier` (`scripts/anim/look_at_modifier.gd`): thêm `const MAX_TARGET_YAW_DEG := 100.0` (nhả look-at khi lệch `> 100°`), dùng `wrapf` và `is_rolling()` (bỏ fallback `_state == 4`).
- `SwordWeightModifier` & `SwordWeightRig` (`scripts/anim/sword_weight_modifier.gd`, `scripts/anim/sword_weight_rig.gd`, gắn trong `player.tscn`): mô phỏng trọng lượng mũi kiếm (`enabled` toggle bằng `F8`), phát `blade_scraped(hit_pos, prev_pos, normal)` và `toggled(is_enabled)`.
- `FootstepEvents` (`scripts/anim/footstep_events.gd`): tách gắn Call Method track & tọa độ quẹt kiếm khỏi `PlayerAnimation` (giữ nguyên signal `foot_planted` & `weapon_scraped` trên `PlayerAnimation`).
- `GreatswordVisual` (`scripts/items/greatsword_visual.gd`, gắn trong `greatsword.tscn`) & `BlackAstaAura` (`scripts/fx/black_asta_aura.gd`, gắn trong `player.tscn`): thuần hiển thị theo Nộ/Tụ lực/Kỹ năng; V2 thêm 6 chùm lửa lỏng (`black_wing.gdshader`), mạch/lớp phủ cánh tay phải (`anti_magic_arm.gdshader`), sét 3D `AntiMagicLightning` (`scripts/fx/anti_magic_lightning.gd`).
- `SoundSynth` & `CombatAudio`: `make_footstep(heavy, variant = 0)` hỗ trợ `4` biến thể (`_footsteps_light` / `_footsteps_heavy`), `make_heavy_parry()`, `make_black_hurricane()`, `make_black_asta_burst()`.
- **Bổ sung Plan V2 (`feature/sword-weight-prototype`)**:
  - `Inventory.worn_items` mặc định `[pack, greatsword]` (`baton` trong `starting_items`); `Inventory.quick_transfer()` ưu tiên đổi chỗ `hand_right` khi đang cầm món `two_handed_heavy`.
  - `Player`: `set_black_asta_boost(active: bool)` (`+15%` tốc độ di chuyển/bứt), `can_melee()` bao gồm `_coyote_left > 0.0`.
  - `PlayerCombat`: `is_gs_recovery() -> bool` kích hoạt `~0.45` trọng số quán tính `SwordWeightModifier` ở pha hậu kỳ; `SpellCaster._on_loadout_changed()` tự xóa `selected_slot = -1` khi rời vũ khí niệm phép.
  - `GreatswordSkills` & `Rage`: thêm `Rage.drain(amount)`, `signal black_asta_changed(active)`, `signal black_asta_activated(origin)`, `is_black_asta()`, `try_toggle_black_asta()` (phím `E`, `Rage >= 40`, đốt `8/s`, `+25%` sát thương, cắt `BossProjectile`); `GreatswordHud` thêm ô `[E] Black Asta`.
  - `ImpactFrameOverlay`: `trigger(world_pos, duration = 0.048, invert_flash = true, crimson_tint = 0.0)` hỗ trợ 3 tông Đen-Trắng-Đỏ; `set_ambient_vignette(strength, color)`.
  - `GroundPhysicsFx`: chuyển decal sang `PlaneMesh` với `SCAR_LIFT := 0.055`, nổi rãnh rạch lửa đỏ-đen khi chém Đại kiếm.

## Cảm giác đại kiếm, Phán Quyết, né hoàn hảo (`feature/black-verdict`, CỘNG THÊM)
- `PlayerCombat`: signal `greatsword_lunged`, `swing_rate_changed`, `greatsword_hit(hurtbox: Hurtbox, heavy: bool)`; hàm `gs_is_charged_hit()`; `@export lock_on`.
- `BlackCuts`: signal `mark_added(target, count)`, `detonation_started(target, count, delay)`, `detonated(target, count, damage)`, `marks_cleared(target)`.
- `Hurtbox`: thêm signal `evaded(damage, source)` (phát khi đòn đi xuyên khung bất tử; không trừ máu như cũ).
- `PerfectDodge`: signal `perfect_dodged(slow_time: float)`.
- `Boss.apply_slow(duration, scale)`; `LocalHitStop.slow()/active()/current_scale()`: kênh làm chậm chạy song song với hit-stop.
- FX/âm thanh (`SlashArcFx`, `BlackCutsFx`, `PerfectDodgeFx`, `CombatAudio`) chỉ nghe signal.


## Di chuyển mượt & đất cát (`feature/movement-sand-lighting`, CỘNG THÊM)
- `GroundMotion` (hàm tĩnh): `run_factor`, `response_rate`, `steer`, `damp`, `ground_velocity`. `Player`: `@export run_turn_speed`, `ground_response` (khởi hành, giữ đà, phanh, đổi hướng). `acceleration`/`deceleration` chỉ còn dùng cho đòn đánh và ngã.
- `CameraRig`: thêm `@export pos_lag`, `pos_lag_vertical`, `look_ahead_time`, `look_ahead_max`, `look_ahead_smoothing`; API cũ giữ nguyên.
- `PlayerAnimation.on_black_asta_changed(active)` (nối từ `GreatswordSkills.black_asta_changed`); `@export heavy_lean_max`.
- `GroundPhysicsFx.add_drag_mark(from, to, normal)`, `drag_mark_count()`, `MAX_DRAG_MARKS = 48`. `GreatswordFX.is_dragging()`.
- `DustFx` (hàm tĩnh): `soft_mesh(size, color)`, `gravel(amount, lifetime, speed_min, speed_max)`.
