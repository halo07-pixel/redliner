class_name CombatAudio
extends Node
## Âm thanh chiến đấu của người chơi (cận chiến, né, tiếp đất, phép, kết giới), phát qua bus SFX.
## Chỉ nghe signal, không can thiệp logic gameplay.

const POOL_SIZE := 8
const PITCH_MIN := 0.93
const PITCH_MAX := 1.07
const SFX_DB := -4.0
const FOOTSTEP_VARIANTS := 4

@export var player: CharacterBody3D
@export var combat: PlayerCombat
@export var melee_hitbox: Hitbox
@export var spell_hitbox: Hitbox
@export var spell_caster: SpellCaster
@export var barrage_rig: BarrageRig
@export var elemental: ElementalArsenal
@export var barrier: Barrier
@export var sword_guard: SwordGuard
@export var greatsword_skills: GreatswordSkills
@export var kinetic: KineticGrasp
@export var greatsword_fx: GreatswordFX
@export var black_cuts: BlackCuts
@export var perfect_dodge: PerfectDodge

var _pool: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _swing: AudioStreamWAV
var _heavy_swings: Array[AudioStreamWAV] = []
var _impacts: Array[AudioStreamWAV] = []
var _roll: AudioStreamWAV
var _heavy_dash: AudioStreamWAV
var _chain_dash: AudioStreamWAV
var _slide_brake: AudioStreamWAV
var _hard_stop: AudioStreamWAV
var _land: AudioStreamWAV
var _heavy_land: AudioStreamWAV
var _footsteps_light: Array[AudioStreamWAV] = []
var _footsteps_heavy: Array[AudioStreamWAV] = []
var _last_footstep_idx: int = -1
var _charge: AudioStreamWAV
var _beam: AudioStreamWAV
var _bolt: AudioStreamWAV
var _parry: AudioStreamWAV
var _heavy_parry: AudioStreamWAV
var _black_hurricane: AudioStreamWAV
var _black_asta_burst: AudioStreamWAV
var _impact_drop: AudioStreamWAV
var _stone_cleave: AudioStreamWAV
var _stone_collapse: AudioStreamWAV
var _kinetic_hum: AudioStreamWAV
var _plunge_slam: AudioStreamWAV
var _ward: Dictionary = {}
var _elemental: Dictionary = {}


func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		p.volume_db = SFX_DB
		add_child(p)
		_pool.append(p)
	_swing = SoundSynth.make_swing_whoosh()
	for step in 3:
		_heavy_swings.append(SoundSynth.make_heavy_swing(step))
	for tier in [ImpactTier.Level.LIGHT, ImpactTier.Level.MEDIUM, ImpactTier.Level.HEAVY]:
		_impacts.append(SoundSynth.make_impact(tier))
	_roll = SoundSynth.make_roll_whoosh()
	_heavy_dash = SoundSynth.make_heavy_dash()
	_chain_dash = SoundSynth.make_chain_dash()
	_slide_brake = SoundSynth.make_slide_brake()
	_hard_stop = SoundSynth.make_hard_stop()
	_land = SoundSynth.make_land_thud()
	_heavy_land = SoundSynth.make_heavy_land()
	for v in FOOTSTEP_VARIANTS:
		_footsteps_light.append(SoundSynth.make_footstep(false, v))
		_footsteps_heavy.append(SoundSynth.make_footstep(true, v))
	_charge = SoundSynth.make_spell_charge()
	_beam = SoundSynth.make_spell_beam()
	_bolt = SoundSynth.make_barrage_bolt()
	_parry = SoundSynth.make_parry_ring()
	_heavy_parry = SoundSynth.make_heavy_parry()
	_black_hurricane = SoundSynth.make_black_hurricane()
	_black_asta_burst = SoundSynth.make_black_asta_burst()
	if perfect_dodge:
		var dodge_sound := SoundSynth.make_perfect_dodge()
		perfect_dodge.perfect_dodged.connect(func(_slow: float) -> void: _play(dodge_sound, 0.0, 1.0))
	_impact_drop = SoundSynth.make_impact_frame_drop()
	_stone_cleave = SoundSynth.make_stone_cleave()
	_stone_collapse = SoundSynth.make_stone_collapse()
	_kinetic_hum = SoundSynth.make_kinetic_hum()
	_plunge_slam = SoundSynth.make_plunge_slam()
	for kind: StringName in [&"raise", &"upgrade", &"absorb", &"break"]:
		_ward[kind] = SoundSynth.make_ward_sound(kind)
	for ekind: int in [
		SpellSkill.EffectKind.NOVA,
		SpellSkill.EffectKind.STRIKE,
		SpellSkill.EffectKind.SLASH,
		SpellSkill.EffectKind.PRISON,
		SpellSkill.EffectKind.SIPHON,
		SpellSkill.EffectKind.BLACK_HOLE,
	]:
		_elemental[ekind] = SoundSynth.make_elemental_sound(ekind)
	_connect_signals()


func _connect_signals() -> void:
	if combat:
		combat.attacked.connect(_on_attacked)
	if greatsword_fx:
		greatsword_fx.whoosh.connect(func(step: int) -> void: _play(_heavy_swings[step], -1.0))
	if combat:
		combat.heavy_smashed.connect(func(_o: Vector3, _d: Vector3, _p: float) -> void: _play(_plunge_slam, -1.5))
		combat.riposte_landed.connect(func(_o: Vector3, _d: Vector3) -> void: _play(_parry, -0.5))
	if melee_hitbox:
		melee_hitbox.hit_landed.connect(func(_hb: Hurtbox) -> void: _play_impact(melee_hitbox.damage))
	if spell_hitbox:
		spell_hitbox.hit_landed.connect(func(_hb: Hurtbox) -> void: _play_impact(spell_hitbox.damage))
	if player:
		if player.has_signal(&"rolled"):
			player.connect(&"rolled", func() -> void:
				var heavy: bool = player.has_method(&"is_heavy_weapon") and bool(player.call(&"is_heavy_weapon"))
				_play(_heavy_dash if heavy else _roll, -3.5 if heavy else -5.0))
		if player.has_signal(&"chain_dashed"):
			player.connect(&"chain_dashed", func(_dir: Vector3, _step: int) -> void:
				_play(_chain_dash, -3.0))
		if player.has_signal(&"slide_braked"):
			player.connect(&"slide_braked", func(_pos: Vector3, _dir: Vector3) -> void:
				_play(_slide_brake, -2.5))
		if player.has_signal(&"hard_stopped"):
			player.connect(&"hard_stopped", func(_pos: Vector3, _dir: Vector3, _speed: float) -> void:
				_play(_hard_stop, -3.5))
		if player.has_signal(&"landed"):
			player.connect(&"landed", func(_speed: float) -> void: _play(_land, -4.0))
		if player.has_signal(&"heavy_landed"):
			player.connect(&"heavy_landed", func(_pos: Vector3, _speed: float) -> void:
				_play(_heavy_land, -1.5))
		if player.has_signal(&"flight_wall_impacted"):
			player.connect(&"flight_wall_impacted", _on_flight_wall_impacted)
		var anim := player.get_node_or_null("Animator")
		if anim and anim.has_signal(&"foot_planted"):
			anim.connect(&"foot_planted", func(_foot_side: StringName, intensity: float) -> void:
				var bank := _footsteps_heavy if intensity >= 0.85 else _footsteps_light
				if bank.is_empty():
					return
				var idx := randi() % bank.size()
				if bank.size() > 1 and idx == _last_footstep_idx:
					idx = (idx + 1 + (randi() % (bank.size() - 1))) % bank.size()
				_last_footstep_idx = idx
				var db := lerpf(-13.0, -7.5, clampf(intensity, 0.0, 1.0))
				var pitch := randf_range(0.92, 1.08)
				_play(bank[idx], db, pitch))
	if spell_caster:
		spell_caster.phase_changed.connect(_on_spell_phase_changed)
		spell_caster.released.connect(func(_lvl: int, _yaw: float) -> void: _play(_beam, -2.0))
		spell_caster.clash_triggered.connect(func(_pos: Vector3, _cnt: int) -> void: _play(_parry, -1.5))
		spell_caster.riposte_cast.connect(func(_sk: SpellSkill, _lvl: int) -> void: _play(_parry, -0.5))
	if kinetic:
		kinetic.grasped.connect(func(_c: int) -> void: _play(_kinetic_hum, -3.5))
		kinetic.launched.connect(func(_c: int, _t: Vector3) -> void: _play(_beam, -4.5))
		kinetic.force_pulsed.connect(func(_o: Vector3, _c: int) -> void: _play(_parry, -2.0))
	if barrage_rig:
		barrage_rig.bolt_hit.connect(func(_i: int, _pos: Vector3, _dmg: float, _hb: Object) -> void:
			_play(_bolt, -5.0))
	if elemental:
		elemental.elemental_triggered.connect(func(kind: int, _lvl: int, _orig: Vector3, _tgt: Vector3, _sk: SpellSkill) -> void:
			_play(_elemental.get(kind) as AudioStreamWAV, -2.0))
		elemental.secondary_strike.connect(func(_orig: Vector3, _tgt: Vector3, _rad: float, _sk: SpellSkill) -> void:
			_play(_elemental.get(SpellSkill.EffectKind.STRIKE) as AudioStreamWAV, -6.0))
	if barrier:
		barrier.raised.connect(func(_lvl: int) -> void: _play(_ward[&"raise"], -3.0))
		barrier.upgraded.connect(func(_lvl: int) -> void: _play(_ward[&"upgrade"], -3.0))
		barrier.hit_absorbed.connect(func(_abs: float, _ov: float, _dir: Vector3) -> void:
			_play(_ward[&"absorb"], -3.0))
		barrier.parried.connect(func(_src: Node, _dmg: float) -> void:
			_play(_parry, -1.0))
		barrier.broken.connect(func() -> void: _play(_ward[&"break"], -2.0))
	if sword_guard:
		sword_guard.parried.connect(func(_src: Node, _dmg: float) -> void:
			_play(_heavy_parry, -0.5, randf_range(0.95, 1.05)))
		sword_guard.blocked.connect(func(_dmg: float, _dir: Vector3) -> void:
			if _impacts.size() > 1:
				_play(_impacts[1], -3.0, 1.25))
		sword_guard.guard_broken.connect(func() -> void:
			if _impacts.size() > 2:
				_play(_impacts[2], -1.0, 0.8))
	if black_cuts:  # mỗi vết một tiếng "tinh" cao dần, sắp nổ rít lên, nổ thì dội
		black_cuts.mark_added.connect(func(_t: Node3D, count: int) -> void: _play(_parry, -12.0, 1.4 + 0.15 * count))
		black_cuts.detonation_started.connect(func(_t: Node3D, _c: int, _d: float) -> void: _play(_charge, -4.0, 1.9))
		black_cuts.detonated.connect(func(_t: Node3D, _c: int, _d: float) -> void:
			_play(_heavy_parry, 0.0, 0.8)
			_play(_impacts[2], 1.0, 0.7)
			_play(_impact_drop, -3.0, 1.2))
	if greatsword_skills:
		greatsword_skills.skill_used.connect(func(skill_id: int) -> void:
			if skill_id == GreatswordSkills.SkillId.WHIRLWIND:
				_play(_black_hurricane, -0.5, 1.0)
			else:
				_play(_heavy_dash, -1.0, 1.1))
		if greatsword_skills.has_signal(&"black_asta_activated"):
			greatsword_skills.connect(&"black_asta_activated", func(_o: Vector3) -> void:
				_play(_black_asta_burst, 0.0, randf_range(0.96, 1.04)))


func _on_spell_phase_changed(phase: int, _level: int) -> void:
	if phase == SpellCaster.Phase.CAST:
		_play(_charge, -5.0)


func _on_attacked() -> void:
	var item: ItemData = combat.loadout.main_weapon() if combat.loadout else null
	if item == null or not item.two_handed_heavy:  # đại kiếm có tiếng vung riêng, phát sớm hơn
		_play(_swing, -3.0)


func _play_impact(damage: float) -> void:
	var tier := ImpactTier.level_for(damage)
	_play(_impacts[mini(tier, _impacts.size() - 1)], -2.0)


func play_impact_frame() -> void:
	_play(_impact_drop, -1.5)


func play_stone_cleave() -> void:
	_play(_stone_cleave, -1.5)


func play_stone_collapse() -> void:
	_play(_stone_collapse, -2.0)


func play_stone_chip() -> void:
	_play(_stone_cleave, -8.5)


## Tiếng bay đâm tường theo bậc `WallImpactTier`: tái dùng các stream có sẵn, đậm dần theo bậc.
func _on_flight_wall_impacted(_pos: Vector3, _normal: Vector3, impact_speed: float) -> void:
	match WallImpactTier.level_for(impact_speed):
		WallImpactTier.Level.LIGHT:
			_play(_land, -9.0, 0.9)
		WallImpactTier.Level.MEDIUM:
			_play(_stone_cleave, -5.0, 0.95)
		WallImpactTier.Level.HEAVY:
			_play(_plunge_slam, -3.0)
			_play(_stone_cleave, -8.5)
		WallImpactTier.Level.CRASH:
			_play(_plunge_slam, -1.0, 0.92)
			_play(_stone_collapse, -4.0)


func _play(stream: AudioStreamWAV, volume_db: float = SFX_DB, pitch_mul: float = 1.0) -> void:
	if stream == null or _pool.is_empty():
		return
	var p := _pool[_next_player]
	_next_player = (_next_player + 1) % _pool.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(PITCH_MIN, PITCH_MAX) * pitch_mul
	p.play()
