class_name SfxManager
extends Node
## -----------------------------------------------------------------------
## SFX MANAGER — sound-effect pool, procedural generation, playback.
##
## Extracted from AudioManager so SFX concerns live in one focused file.
## Composed as a child node of AudioManager; all play_sfx* calls route
## through this manager.
## -----------------------------------------------------------------------

const POOL_SIZE_3D := 16
const POOL_SIZE_2D := 8

## Rate-limit for the metallic armor-hit clank (seconds).
const MECH_HIT_COOLDOWN := 0.06
## Roller-dash engine: layered RPM loops, not one clip (see roller_dash_sfx_verify).
const ROLLER_IDLE_RPM := 1000.0
const ROLLER_MAX_RPM := 7000.0
## Virtual RPM each motor loop was generated at, low to high.
const ROLLER_LAYER_REF_RPM: Array[float] = [1000.0, 2500.0, 4500.0, 6500.0]
## Pitch beyond ~2x sounds like a chipmunk, so each layer is bent only within this band.
const ROLLER_LAYER_PITCH_MIN := 0.6
const ROLLER_LAYER_PITCH_MAX := 1.8
## RPM inertia: it climbs faster than it falls.
const ROLLER_RISE_RATE := 2.5
const ROLLER_FALL_RATE := 1.5
const ROLLER_FADE_IN_RATE := 14.0
const ROLLER_FADE_OUT_RATE := 5.0
const ROLLER_MOTOR_GAIN := 0.4
const ROLLER_ROLL_GAIN := 0.5
const ROLLER_ROLL_PITCH_MIN := 0.8
const ROLLER_ROLL_PITCH_MAX := 1.4
const ROLLER_SHOT_COOLDOWN_MS := 400
const ROLLER_STOP_SHOT_MIN_SPEED := 0.4

var sfx_pool: Array[AudioStreamPlayer3D] = []
var sfx_2d_pool: Array[AudioStreamPlayer] = []
var _sound_cache: Dictionary = {}
var _last_mech_hit_time := -1.0
var _roller_motor: Array[AudioStreamPlayer3D] = []
var _roller_roll: AudioStreamPlayer3D = null
var _roller_shot: AudioStreamPlayer3D = null
## Smoothed virtual engine RPM that drives every layer's pitch and crossfade.
var roller_rpm := ROLLER_IDLE_RPM
var _roller_engaged := false
var _roller_drive := 0.0
var _roller_speed := 0.0
var _roller_master := 0.0
var _roller_roll_gain := 0.0
var _roller_last_shot_ms := -100000

## Set by AudioManager — when true all SFX play calls are dropped.
var combat_muted: bool = false


# ═══════════════════════════════════════════════════════════════════════
# SETUP
# ═══════════════════════════════════════════════════════════════════════

func setup() -> void:
	_setup_pools()
	_generate_sounds()


func _setup_pools() -> void:
	for i in POOL_SIZE_3D:
		var player = AudioStreamPlayer3D.new()
		player.name = "SFX3D_%d" % i
		player.bus = "SFX"
		player.unit_size = 22.0
		player.max_db = 2.0
		player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		add_child(player)
		sfx_pool.append(player)

	for i in POOL_SIZE_2D:
		var player = AudioStreamPlayer.new()
		player.name = "SFX2D_%d" % i
		player.bus = "SFX"
		add_child(player)
		sfx_2d_pool.append(player)


# ═══════════════════════════════════════════════════════════════════════
# SOUND CACHE & GENERATION
# ═══════════════════════════════════════════════════════════════════════

func _generate_sounds() -> void:
	_sound_cache["beam_rifle"] = preload("res://resources/audio/sfx/beam_fire_01.wav")
	_sound_cache["machine_gun"] = preload("res://resources/audio/sfx/machine_gun01.wav")
	_sound_cache["machine_gun_light"] = preload("res://resources/audio/sfx/machine_gun02.wav")
	_sound_cache["missile"] = preload("res://resources/audio/sfx/missile01.wav")
	_sound_cache["shotgun"] = preload("res://resources/audio/sfx/Dense_heavy_combat_s_#1-1782744878871.wav")
	var cannon_fire_file: Variant = _load_sfx_file("cannon_fire")
	_sound_cache["cannon_fire"] = cannon_fire_file if cannon_fire_file != null else _gen_cannon_fire()
	var cannon_explosion_file: Variant = _load_sfx_file("cannon_explosion")
	_sound_cache["cannon_explosion"] = cannon_explosion_file if cannon_explosion_file != null else _gen_war_explosion(0.8, 0.95)
	var missile_explosion_file: Variant = _load_sfx_file("missile_explosion")
	_sound_cache["missile_explosion"] = missile_explosion_file if missile_explosion_file != null else _gen_war_explosion(0.7, 0.9)
	_sound_cache["armor_break"] = _gen_armor_shatter()
	_sound_cache["explosion"] = _gen_war_explosion(0.65, 0.9)
	var ui_click := _load_ui_sound("click")
	_sound_cache["ui_click"] = ui_click if ui_click != null else _gen_tactical_ui_click()
	var ui_confirm := _load_ui_sound("confirm")
	_sound_cache["ui_confirm"] = ui_confirm if ui_confirm != null else _gen_tactical_ui_confirm()
	_sound_cache["mech_register"] = _gen_mech_register()
	var footstep_file: Variant = _load_sfx_file("footstep")
	_sound_cache["footstep"] = footstep_file if footstep_file != null else _gen_mech_footstep()
	var step_lift_file: Variant = _load_sfx_file("step_lift")
	_sound_cache["step_lift"] = step_lift_file if step_lift_file != null else _gen_mech_step_lift()
	var dash_file: Variant = _load_sfx_file("dash")
	var dash_sound: Variant = dash_file if dash_file != null else _gen_actuator()
	_sound_cache["dash"] = dash_sound
	_sound_cache["mecha_actuator"] = dash_sound
	var jump_file: Variant = _load_sfx_file("jump")
	_sound_cache["jump"] = jump_file if jump_file != null else _gen_mech_jump()
	var land_file: Variant = _load_sfx_file("land")
	_sound_cache["land"] = land_file if land_file != null else _gen_mech_land()
	var hatch_open_file: Variant = _load_sfx_file("hatch_open")
	_sound_cache["hatch_open"] = hatch_open_file if hatch_open_file != null else _gen_hatch_open()
	var hatch_close_file: Variant = _load_sfx_file("hatch_close")
	_sound_cache["hatch_close"] = hatch_close_file if hatch_close_file != null else _gen_hatch_close()
	_sound_cache["roller_skate"] = _gen_roller_skate_grunt()
	for i in ROLLER_LAYER_REF_RPM.size():
		_sound_cache["roller_motor_%d" % i] = _gen_roller_motor_loop(ROLLER_LAYER_REF_RPM[i])
	_sound_cache["roller_roll"] = _gen_roller_roll_loop()
	_sound_cache["roller_dash_start"] = _gen_roller_dash_start()
	_sound_cache["roller_dash_stop"] = _gen_roller_dash_stop()
	_sound_cache["reload_complete"] = _gen_heavy_reload_complete()
	var lock_on_beep_file: Variant = _load_sfx_file("lock_on_beep")
	_sound_cache["lock_on_beep"] = lock_on_beep_file if lock_on_beep_file != null else _gen_tactical_lock_beep()
	_sound_cache["impact"] = [
		preload("res://resources/audio/sfx/impact01.wav"),
		_gen_pitch_variant(preload("res://resources/audio/sfx/impact01.wav"), 0.88),
		_gen_pitch_variant(preload("res://resources/audio/sfx/impact01.wav"), 1.14),
	]
	_sound_cache["beam_hit"] = [
		_gen_sine_sweep(1200.0, 300.0, 0.1, 0.3),
		_gen_sine_sweep(1050.0, 260.0, 0.11, 0.3),
		_gen_sine_sweep(1350.0, 340.0, 0.09, 0.28),
	]
	_sound_cache["kinetic_hit"] = [
		_gen_crack(0.08, 0.6),
		_gen_crack(0.07, 0.55),
		_gen_crack(0.09, 0.65),
	]
	_sound_cache["explosive_hit"] = [
		_gen_war_explosion(0.45, 0.75),
		_gen_war_explosion(0.5, 0.8),
		_gen_war_explosion(0.42, 0.7),
	]
	_sound_cache["melee"] = [
		_gen_sine_chop(400.0, 0.08, 0.3),
		preload("res://resources/audio/sfx/melee_hit02.wav"),
		preload("res://resources/audio/sfx/melee_hit01.wav"),
	]
	_sound_cache["fist_swing"] = preload("res://resources/audio/sfx/melee_fist_swing.wav")
	_sound_cache["fist_thud"] = preload("res://resources/audio/sfx/melee_fist_hit.wav")
	_sound_cache["knife_swing"] = preload("res://resources/audio/sfx/melee_knife_swing.wav")
	_sound_cache["knife_hit"] = preload("res://resources/audio/sfx/melee_knife_hit.wav")
	_sound_cache["blade_swing"] = preload("res://resources/audio/sfx/melee_blade_swing.wav")
	_sound_cache["blade_ring"] = preload("res://resources/audio/sfx/melee_blade_ring.wav")
	_sound_cache["enemy_melee_swing"] = _gen_enemy_melee_swing()
	_sound_cache["pile_bunker_fire"] = _gen_pile_bunker_fire()
	_sound_cache["pile_bunker_hit"] = _gen_pile_bunker_hit()
	_sound_cache["shield_block"] = [
		_gen_shield_block(1520.0),
		_gen_shield_block(1180.0),
		_gen_shield_block(1860.0),
	]
	_sound_cache["shield_break"] = _gen_shield_break()
	_sound_cache["enemy_retreat"] = _gen_retreat_alert()
	_sound_cache["enemy_warning"] = [
		_gen_sine_sweep(600.0, 1100.0, 0.28, 0.35),
		_gen_sine_sweep(640.0, 1180.0, 0.26, 0.32),
		_gen_sine_sweep(580.0, 1050.0, 0.3, 0.38),
	]
	_sound_cache["player_hit"] = [
		_gen_crack(0.07, 0.5),
		_gen_crack(0.06, 0.45),
		_gen_crack(0.08, 0.55),
	]
	var mech_hit := _gen_mech_armor_hit()
	_sound_cache["mech_armor_hit"] = [
		mech_hit,
		_gen_pitch_variant(mech_hit, 0.82),
		_gen_pitch_variant(mech_hit, 1.2),
	]
	# Frame binding cloth tear — high-frequency rip + fiber snap
	_sound_cache["cloth_tear"] = [
		_gen_cloth_tear(1.0),
		_gen_cloth_tear(0.85),
		_gen_cloth_tear(1.15),
	]
	# Weather ambience loops (seamless looping ambient textures)
	_sound_cache["rain_ambience"] = _gen_rain_ambience()
	_sound_cache["wind_ambience"] = _gen_wind_ambience()
	_sound_cache["sandstorm_ambience"] = _gen_sandstorm_ambience()
	_sound_cache["fog_ambience"] = _gen_fog_ambience()
	# Thunder crack variations (3 pitch variants for natural variety)
	_sound_cache["thunder_crack"] = [
		_gen_thunder_crack(1.0),
		_gen_thunder_crack(0.88),
		_gen_thunder_crack(1.12),
	]
	# Distant thunder rumble (continuous low-frequency atmosphere)
	_sound_cache["distant_thunder_rumble"] = _gen_distant_thunder_rumble()
# FILE LOADING HELPERS
# ═══════════════════════════════════════════════════════════════════════

func _load_ui_sound(base_name: String) -> AudioStream:
	var dir_path := "res://resources/audio/ui"
	if not DirAccess.dir_exists_absolute(dir_path):
		return null
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return null
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var base := file_name.get_basename()
			if base.to_lower() == base_name.to_lower():
				var ext := file_name.get_extension().to_lower()
				if ext in ["wav", "ogg", "mp3"]:
					var stream := load(dir_path.path_join(file_name)) as AudioStream
					if stream != null:
						return stream
		file_name = dir.get_next()
	return null


## Loads a sound (or all its numbered variants) from resources/audio/sfx.
## Variants follow the pattern "<name>.<ext>" plus optional numbered copies
## like "footstep_2.wav", "footstep03.ogg" — when several exist they are
## returned as an Array so playback randomly rotates through them.
func _load_sfx_file(base_name: String) -> Variant:
	var variants := _load_sfx_variants(base_name)
	if variants.is_empty():
		return null
	return variants[0] if variants.size() == 1 else variants


func _load_sfx_variants(base_name: String) -> Array:
	var dir_path := "res://resources/audio/sfx"
	var found: Dictionary = {}
	if not DirAccess.dir_exists_absolute(dir_path):
		return []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var ext := file_name.get_extension().to_lower()
			var index := _variant_index(file_name.get_basename(), base_name)
			if index >= 0 and ext in ["wav", "ogg", "mp3"] and not found.has(index):
				var stream := load(dir_path.path_join(file_name)) as AudioStream
				if stream != null:
					found[index] = stream
		file_name = dir.get_next()
	var streams: Array = []
	var indexes := found.keys()
	indexes.sort()
	for index in indexes:
		streams.append(found[index])
	return streams


static func _variant_index(file_base: String, base_name: String) -> int:
	var f := file_base.to_lower()
	var b := base_name.to_lower()
	if f == b:
		return 0
	if not f.begins_with(b):
		return -1
	var suffix := f.substr(b.length())
	if not suffix.is_empty() and suffix[0] in ["_", "-"]:
		suffix = suffix.substr(1)
	if suffix.is_valid_int():
		return maxi(1, int(suffix))
	return -1


# ═══════════════════════════════════════════════════════════════════════
# PLAYER POOL
# ═══════════════════════════════════════════════════════════════════════

func _get_free_3d_player() -> AudioStreamPlayer3D:
	for player in sfx_pool:
		if not player.playing:
			return player
	var oldest = sfx_pool[0]
	for player in sfx_pool:
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	oldest.stop()
	return oldest


func _get_free_2d_player() -> AudioStreamPlayer:
	for player in sfx_2d_pool:
		if not player.playing:
			return player
	var oldest = sfx_2d_pool[0]
	for player in sfx_2d_pool:
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	oldest.stop()
	return oldest


# ═══════════════════════════════════════════════════════════════════════
# PLAYBACK
# ═══════════════════════════════════════════════════════════════════════

func _pick_stream(sound_name: String) -> AudioStream:
	if not _sound_cache.has(sound_name):
		return null
	var entry = _sound_cache[sound_name]
	if entry is Array and not entry.is_empty():
		return entry[randi() % entry.size()]
	return entry


func play_sfx(sound_name: String, pos: Vector3 = Vector3.ZERO, volume_db: float = 0.0, bus: String = "SFX", pitch_jitter: float = 0.0) -> void:
	if combat_muted:
		return
	var stream = _pick_stream(sound_name)
	if stream == null:
		return
	var player = _get_free_3d_player()
	if player == null:
		return
	player.stream = stream
	player.global_position = pos
	player.volume_db = volume_db
	player.bus = bus
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(maxf(1.0 - pitch_jitter, 0.5), 1.0 + pitch_jitter)
	else:
		player.pitch_scale = 1.0
	player.play()


func play_sfx_2d(sound_name: String, volume_db: float = 0.0, bus: String = "SFX") -> void:
	if combat_muted:
		return
	var stream = _pick_stream(sound_name)
	if stream == null:
		return
	var player = _get_free_2d_player()
	if player == null:
		return
	player.stream = stream
	player.volume_db = volume_db
	player.bus = bus
	player.play()


func play_lock_on_beep(stack: int = 1) -> void:
	if combat_muted:
		return
	var stream = _pick_stream("lock_on_beep")
	if stream == null:
		return
	var player = _get_free_2d_player()
	if player == null:
		return
	player.stream = stream
	player.volume_db = -2.0
	player.bus = "SFX"
	player.pitch_scale = clampf(1.0 + float(stack - 1) * 0.08, 0.9, 2.0)
	player.play()


func play_weapon_sfx(weapon_type: int, pos: Vector3) -> void:
	match weapon_type:
		0: play_sfx("beam_rifle", pos, -2.0)
		1: play_sfx("machine_gun", pos, -2.5)
		2: play_sfx("missile", pos, -1.0)
		3: play_sfx("shotgun", pos, -0.5)
		4: play_sfx("melee", pos, 0.0)


func play_weapon_sfx_with_override(weapon: WeaponPart, pos: Vector3) -> void:
	if combat_muted:
		return
	if weapon != null and weapon.fire_sfx != null:
		var player = _get_free_3d_player()
		if player == null:
			return
		player.stream = weapon.fire_sfx
		player.global_position = pos
		player.volume_db = -1.5
		player.bus = "SFX"
		player.play()
	elif weapon != null and weapon.weapon_name.to_lower().contains("cannon"):
		play_sfx("cannon_fire", pos, -1.0)
	elif weapon != null and weapon.weapon_type == WeaponPart.WeaponType.MACHINE_GUN:
		var wname := weapon.weapon_name.to_lower()
		if weapon.damage <= 4.5 or wname.contains("light") or wname.contains("gatling"):
			play_sfx("machine_gun_light", pos, -2.0)
		else:
			play_sfx("machine_gun", pos, -2.5)
	elif weapon != null:
		play_weapon_sfx(weapon.weapon_type, pos)


func play_impact(pos: Vector3) -> void:
	play_sfx("impact", pos, -1.0)


func play_mech_hit(pos: Vector3, volume_db: float = 0.0) -> void:
	if combat_muted:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_mech_hit_time < MECH_HIT_COOLDOWN:
		return
	_last_mech_hit_time = now
	play_sfx("mech_armor_hit", pos, volume_db, "SFX", 0.06)


func play_pile_bunker_fire(pos: Vector3) -> void:
	play_sfx("pile_bunker_fire", pos, 0.5)


func play_pile_bunker_hit(pos: Vector3) -> void:
	play_sfx("pile_bunker_hit", pos, 0.5)


const MELEE_SWING_PITCH_JITTER: float = 0.06
const MELEE_HIT_PITCH_JITTER: float = 0.05


func play_melee_swing(weapon: WeaponPart, pos: Vector3) -> void:
	play_sfx(_melee_sfx_name(weapon, false), pos, 1.0, "SFX", MELEE_SWING_PITCH_JITTER)


func play_melee_hit(weapon: WeaponPart, pos: Vector3) -> void:
	play_sfx(_melee_sfx_name(weapon, true), pos, 1.0, "SFX", MELEE_HIT_PITCH_JITTER)


func play_enemy_melee_swing(pos: Vector3) -> void:
	play_sfx("enemy_melee_swing", pos, 0.0, "SFX", 0.05)


func play_ally_melee_swing(pos: Vector3) -> void:
	play_sfx("blade_swing", pos, 0.0)


func play_npc_melee_hit(pos: Vector3) -> void:
	play_sfx("melee", pos, 0.0)


func _melee_sfx_name(weapon: WeaponPart, is_hit: bool) -> String:
	var name := weapon.weapon_name.to_lower() if weapon else ""
	if name.contains("fist"):
		return "fist_thud" if is_hit else "fist_swing"
	if name.contains("knife"):
		return "knife_hit" if is_hit else "knife_swing"
	if name.contains("blade"):
		return "blade_ring" if is_hit else "blade_swing"
	return "melee"


func play_armor_break(pos: Vector3) -> void:
	play_sfx("armor_break", pos, 2.0)


func play_cloth_tear(pos: Vector3) -> void:
	play_sfx("cloth_tear", pos, -1.0, "SFX", 0.15)


# Weather ambience — returns the looping AudioStreamWAV for the given type.
func get_weather_stream(weather_type: String) -> AudioStream:
	var key := weather_type + "_ambience"
	if _sound_cache.has(key):
		return _sound_cache[key]
	return null


## Returns the distant thunder rumble loop stream.
func get_distant_thunder_rumble() -> AudioStream:
	return _sound_cache.get("distant_thunder_rumble", null)


## Play a thunder crack with random pitch variation.
func play_thunder_crack(pos: Vector3 = Vector3.ZERO, volume_db: float = 2.0) -> void:
	if combat_muted:
		return
	var entries = _sound_cache.get("thunder_crack", [])
	if entries is Array and entries.size() > 0:
		var player = _get_free_3d_player()
		if player == null:
			return
		player.stream = entries[randi() % entries.size()]
		player.global_position = pos
		player.volume_db = volume_db
		player.bus = "SFX"
		player.pitch_scale = randf_range(0.92, 1.08)
		player.play()


func play_shield_block(pos: Vector3) -> void:
	play_sfx("shield_block", pos, 0.0)


func play_shield_break(pos: Vector3) -> void:
	play_sfx("shield_break", pos, 1.0)


func play_explosion(pos: Vector3) -> void:
	play_sfx("cannon_explosion", pos, 2.0)


func play_missile_explosion(pos: Vector3) -> void:
	play_sfx("missile_explosion", pos, 2.0)


func play_footstep(pos: Vector3) -> void:
	play_sfx("footstep", pos, -14.0, "Movement")


func play_step_lift(pos: Vector3) -> void:
	play_sfx("step_lift", pos, -16.0, "Movement")


func play_dash(pos: Vector3) -> void:
	play_sfx("dash", pos, -6.0, "Movement")


func play_mecha_actuator(pos: Vector3) -> void:
	play_sfx("mecha_actuator", pos, -6.0, "Movement")


func play_jump(pos: Vector3) -> void:
	play_sfx("jump", pos, -4.0, "Movement")


func play_land(pos: Vector3) -> void:
	play_sfx("land", pos, -4.0, "Movement")


## Cockpit hatch slide (0.75s tween): 3D positional, Movement bus.
func play_hatch_open(pos: Vector3) -> void:
	play_sfx("hatch_open", pos, -4.0, "Movement")


func play_hatch_close(pos: Vector3) -> void:
	play_sfx("hatch_close", pos, -4.0, "Movement")


func play_roller_skate(pos: Vector3) -> void:
	play_sfx("roller_skate", pos, -10.0, "Movement")


func play_impact_by_type(damage_type: String, pos: Vector3) -> void:
	match damage_type.to_lower():
		"beam", "energy":
			play_sfx("beam_hit", pos, 1.0)
		"explosive":
			play_sfx("explosive_hit", pos, 3.0)
		"melee":
			play_sfx("melee", pos, 1.5)
		_:
			play_sfx("kinetic_hit", pos, 1.0)


func play_ui_click() -> void:
	play_sfx_2d("ui_click", -5.0, "UI")


func play_enemy_warning(pos: Vector3) -> void:
	play_sfx("enemy_warning", pos, -2.0)


func play_enemy_retreat(pos: Vector3) -> void:
	play_sfx("enemy_retreat", pos, -1.0)


func play_player_hit() -> void:
	play_sfx_2d("player_hit", 0.0, "SFX")


func play_ui_confirm() -> void:
	play_sfx_2d("ui_confirm", 0.0, "UI")


func play_mech_register() -> void:
	play_sfx_2d("mech_register", 0.0, "UI")


func play_reload_start(pos: Vector3 = Vector3.ZERO) -> void:
	play_sfx_2d("ui_click", -3.0, "UI")


func play_reload_complete() -> void:
	play_sfx_2d("reload_complete", 2.0, "UI")


func play_sfx_by_name(sound_name: String, pos: Vector3 = Vector3.ZERO, volume_db: float = 0.0) -> void:
	play_sfx(sound_name, pos, volume_db)


# ═══════════════════════════════════════════════════════════════════════
# ROLLER-DASH ENGINE
# Four seamless motor loops (idle / mid / high / top) play forever and are
# only crossfaded by volume. A smoothed virtual RPM drives each loop's pitch
# and its equal-power weight, so the sound revs up and winds down like an
# engine. A separate ground/wheel loop follows the real speed.
# ═══════════════════════════════════════════════════════════════════════

func _make_roller_player(player_name: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = player_name
	player.bus = "Movement"
	player.stream = stream
	player.volume_db = -80.0
	add_child(player)
	if stream != null:
		player.play()
	return player


func _ensure_roller_layers() -> void:
	if not _roller_motor.is_empty():
		return
	for i in ROLLER_LAYER_REF_RPM.size():
		_roller_motor.append(_make_roller_player("RollerMotor%d" % i, _sound_cache.get("roller_motor_%d" % i)))
	_roller_roll = _make_roller_player("RollerRoll", _sound_cache.get("roller_roll"))
	_roller_shot = AudioStreamPlayer3D.new()
	_roller_shot.name = "RollerShot"
	_roller_shot.bus = "Movement"
	add_child(_roller_shot)


## Equal-power crossfade weight of motor layer `index` at `rpm`. Only the two
## layers whose reference RPM surround `rpm` are audible, and their weights sum
## to constant power so the middle of the fade never dips.
static func roller_layer_weight(index: int, rpm: float) -> float:
	var refs := ROLLER_LAYER_REF_RPM
	var n := refs.size()
	if rpm <= refs[0]:
		return 1.0 if index == 0 else 0.0
	if rpm >= refs[n - 1]:
		return 1.0 if index == n - 1 else 0.0
	for k in range(n - 1):
		if rpm >= refs[k] and rpm <= refs[k + 1]:
			var t := (rpm - refs[k]) / (refs[k + 1] - refs[k])
			if index == k:
				return cos(t * PI * 0.5)
			if index == k + 1:
				return sin(t * PI * 0.5)
			return 0.0
	return 0.0


## `speed_ratio` is the real ground speed (0..1). `drive` is the throttle (0..1);
## when omitted it is derived from the speed so a faster dash screams higher.
func update_roller_dash(pos: Vector3, speed_ratio: float, drive: float = -1.0) -> void:
	if combat_muted:
		stop_roller_dash()
		return
	_ensure_roller_layers()
	var speed_n := clampf(speed_ratio, 0.0, 1.0)
	if not _roller_engaged:
		_roller_engaged = true
		_play_roller_shot("roller_dash_start")
	_roller_speed = speed_n
	_roller_drive = clampf(drive, 0.0, 1.0) if drive >= 0.0 else clampf(0.45 + 0.55 * speed_n, 0.0, 1.0)
	if is_inside_tree():
		for player in _roller_motor:
			player.global_position = pos
		_roller_roll.global_position = pos
		_roller_shot.global_position = pos


## Lets go of the throttle. The loops keep playing and fade to silence while the
## RPM winds down; they are never stop()ped, so there is no click or restart.
func stop_roller_dash() -> void:
	if _roller_engaged and _roller_speed > ROLLER_STOP_SHOT_MIN_SPEED:
		_play_roller_shot("roller_dash_stop")
	_roller_engaged = false
	_roller_drive = 0.0
	_roller_speed = 0.0


func _play_roller_shot(sound_name: String) -> void:
	var now := Time.get_ticks_msec()
	if _roller_shot == null or now - _roller_last_shot_ms < ROLLER_SHOT_COOLDOWN_MS:
		return
	var stream: AudioStream = _sound_cache.get(sound_name)
	if stream == null:
		return
	_roller_last_shot_ms = now
	_roller_shot.stream = stream
	_roller_shot.volume_db = -4.0
	_roller_shot.play()


func _process(delta: float) -> void:
	tick_roller(delta)


## Advances the virtual RPM and applies it to every layer. Runs every frame.
func tick_roller(delta: float) -> void:
	if _roller_motor.is_empty():
		return
	var target_rpm := lerpf(ROLLER_IDLE_RPM, ROLLER_MAX_RPM, _roller_drive)
	var rate := ROLLER_RISE_RATE if target_rpm > roller_rpm else ROLLER_FALL_RATE
	roller_rpm = lerpf(roller_rpm, target_rpm, 1.0 - exp(-rate * delta))

	var master_target := 1.0 if _roller_engaged else 0.0
	var fade_rate := ROLLER_FADE_IN_RATE if master_target > _roller_master else ROLLER_FADE_OUT_RATE
	_roller_master = lerpf(_roller_master, master_target, 1.0 - exp(-fade_rate * delta))
	if combat_muted:
		_roller_master = 0.0

	var load_gain := (0.6 + 0.4 * _roller_drive) * _roller_master * ROLLER_MOTOR_GAIN
	for i in _roller_motor.size():
		var player := _roller_motor[i]
		player.pitch_scale = clampf(roller_rpm / ROLLER_LAYER_REF_RPM[i], ROLLER_LAYER_PITCH_MIN, ROLLER_LAYER_PITCH_MAX)
		player.volume_db = linear_to_db(maxf(roller_layer_weight(i, roller_rpm) * load_gain, 0.0001))

	var roll_target := _roller_speed if _roller_engaged else 0.0
	_roller_roll_gain = lerpf(_roller_roll_gain, roll_target, 1.0 - exp(-20.0 * delta))
	if combat_muted:
		_roller_roll_gain = 0.0
	_roller_roll.pitch_scale = lerpf(ROLLER_ROLL_PITCH_MIN, ROLLER_ROLL_PITCH_MAX, _roller_roll_gain)
	_roller_roll.volume_db = linear_to_db(maxf(_roller_roll_gain * ROLLER_ROLL_GAIN, 0.0001))


# ═══════════════════════════════════════════════════════════════════════
# PROCEDURAL SOUND GENERATION
# ═══════════════════════════════════════════════════════════════════════

func _gen_sine_sweep(freq_start: float, freq_end: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate = 22050
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var progress = float(i) / num_samples
		var freq = lerp(freq_start, freq_end, progress)
		var sample = sin(TAU * freq * t) * volume * 32767
		var val = int(clamp(sample, -32767, 32767))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


## Converts float samples (-1..1) into a 16-bit mono stream, optionally looping.
func _pcm16_stream(samples: PackedFloat32Array, sample_rate: int, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var val := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


## Scales samples so the loudest one hits `peak`.
func _normalize_peak(samples: PackedFloat32Array, peak: float) -> void:
	var loudest := 0.0
	for v in samples:
		loudest = maxf(loudest, absf(v))
	if loudest <= 0.0:
		return
	var k := peak / loudest
	for i in range(samples.size()):
		samples[i] *= k


## Runs two one-pole low-pass stages over the loop twice and keeps the second
## pass, so the filter state at the loop point matches and there is no click.
func _lowpass_loop(samples: PackedFloat32Array, cutoff_hz: float, sample_rate: int) -> void:
	var a := 1.0 - exp(-TAU * cutoff_hz / float(sample_rate))
	var s1 := 0.0
	var s2 := 0.0
	for pass_index in range(2):
		for i in range(samples.size()):
			s1 += a * (samples[i] - s1)
			s2 += a * (s1 - s2)
			if pass_index == 1:
				samples[i] = s2


## One seamless motor loop at a constant virtual RPM: engine firing pulses, a
## half-order rumble and an electric whine, each a whole number of cycles per loop.
func _gen_roller_motor_loop(rpm: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var fire_hz := rpm / 30.0
	var half_cycles := maxi(int(round(fire_hz)), 1)
	var num_samples := int(round(2.0 * float(half_cycles) * sample_rate / fire_hz))
	var samples := PackedFloat32Array()
	samples.resize(num_samples)
	for i in range(num_samples):
		var phase := float(i) / float(num_samples)
		var pulse := exp(-fposmod(phase * 2.0 * half_cycles, 1.0) * 9.0)
		var sig := (pulse - 0.111) * 0.9
		sig += sin(TAU * phase * half_cycles) * 0.35
		sig += sin(TAU * phase * 2.0 * half_cycles) * 0.25
		sig += sin(TAU * phase * 16.0 * half_cycles) * 0.06
		sig += sin(TAU * phase * 24.0 * half_cycles) * 0.03
		sig += (randf() * 2.0 - 1.0) * pulse * 0.3
		samples[i] = sig
	_lowpass_loop(samples, 1200.0 + rpm * 0.55, sample_rate)
	_normalize_peak(samples, 0.85)
	return _pcm16_stream(samples, sample_rate, true)


## Seamless wheel / ground friction loop (band-passed noise with a slow wobble).
func _gen_roller_roll_loop() -> AudioStreamWAV:
	var sample_rate := 22050
	var num_samples := 2 * sample_rate
	var samples := PackedFloat32Array()
	samples.resize(num_samples)
	for i in range(num_samples):
		samples[i] = randf() * 2.0 - 1.0
	var low := samples.duplicate()
	_lowpass_loop(samples, 3000.0, sample_rate)
	_lowpass_loop(low, 300.0, sample_rate)
	for i in range(num_samples):
		var phase := float(i) / float(num_samples)
		var wobble := 1.0 + 0.2 * sin(TAU * phase * 3.0) + 0.1 * sin(TAU * phase * 7.0)
		samples[i] = (samples[i] - low[i]) * wobble
	_normalize_peak(samples, 0.8)
	return _pcm16_stream(samples, sample_rate, true)


## Dash kick: a low thump, a rising turbine whine and a burst of air.
func _gen_roller_dash_start() -> AudioStreamWAV:
	var sample_rate := 22050
	var num_samples := int(0.7 * sample_rate)
	var samples := PackedFloat32Array()
	samples.resize(num_samples)
	var whine_phase := 0.0
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var thump := sin(TAU * lerpf(150.0, 55.0, minf(t / 0.2, 1.0)) * t) * exp(-t * 11.0)
		var whine_hz := lerpf(300.0, 1800.0, t / 0.7)
		whine_phase += TAU * whine_hz / sample_rate
		var whine := sin(whine_phase) * sin(PI * t / 0.7) * 0.5
		var air := (randf() * 2.0 - 1.0) * exp(-t * 6.0) * 0.35
		samples[i] = thump * 0.9 + whine + air
	_normalize_peak(samples, 0.9)
	return _pcm16_stream(samples, sample_rate, false)


## Brake skid: a falling wheel screech over grinding noise and a clunk.
func _gen_roller_dash_stop() -> AudioStreamWAV:
	var sample_rate := 22050
	var num_samples := int(0.55 * sample_rate)
	var samples := PackedFloat32Array()
	samples.resize(num_samples)
	var screech_phase := 0.0
	var grit := 0.0
	for i in range(num_samples):
		var t := float(i) / sample_rate
		screech_phase += TAU * lerpf(1600.0, 420.0, t / 0.55) / sample_rate
		var screech := sin(screech_phase) * exp(-t * 5.0) * 0.45
		grit += 0.35 * ((randf() * 2.0 - 1.0) - grit)
		var clunk := sin(TAU * 70.0 * t) * exp(-t * 18.0) * 0.8
		samples[i] = screech + grit * exp(-t * 4.0) * 0.6 + clunk
	_normalize_peak(samples, 0.9)
	return _pcm16_stream(samples, sample_rate, false)


func _gen_tactical_lock_beep() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.065
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var progress := t / duration
		var freq := lerpf(1400.0, 2150.0, progress)
		var envelope := (1.0 - progress) * minf(progress * 16.0, 1.0)
		var sample := sin(TAU * freq * t) * envelope * 0.72 * 32767.0
		var val := int(clamp(sample, -32767, 32767))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_noise_burst(duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate = 22050
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = 1.0 - (t / duration)
		var sample = (randf() * 2.0 - 1.0) * volume * envelope * 32767
		var val = int(clamp(sample, -32767, 32767))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_sine_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate = 22050
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = 1.0 - (t / duration)
		var sample = sin(TAU * freq * t) * volume * envelope * 32767
		var val = int(clamp(sample, -32767, 32767))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_sine_chop(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	return _gen_sine_tone(freq, duration, volume)


func _gen_mech_register() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.5
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var sample = 0.0
		if t < 0.12:
			var clunk_env = exp(-t * 30.0)
			sample += sin(TAU * lerp(170.0, 40.0, t / 0.12) * t) * 0.55 * clunk_env
			sample += sin(TAU * 740.0 * t) * 0.2 * clunk_env
			sample += (randf() * 2.0 - 1.0) * 0.08 * clunk_env
		elif t < 0.28:
			var p = (t - 0.12) / 0.16
			var sweep_env = sin(PI * p)
			sample += sin(TAU * lerp(200.0, 820.0, p) * t) * 0.3 * sweep_env
			sample += sin(TAU * lerp(100.0, 410.0, p) * t) * 0.12 * sweep_env
		else:
			var local = t - 0.28
			var first_note = local < 0.1
			var note := 660.0 if first_note else 990.0
			var local_t: float = local if first_note else (local - 0.1)
			var chime_env = exp(-local_t * 14.0)
			sample += sin(TAU * note * local_t) * 0.28 * chime_env
			sample += sin(TAU * note * 2.0 * local_t) * 0.08 * chime_env
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_pile_bunker_fire() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.4
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var attack = minf(t / 0.004, 1.0)
		var envelope = attack * exp(-t * 9.0)
		var thump_freq = lerp(115.0, 28.0, t / duration)
		var sample = sin(TAU * thump_freq * t) * 0.7 * envelope
		sample += sin(TAU * 340.0 * t) * 0.3 * attack * exp(-t * 26.0)
		sample += (randf() * 2.0 - 1.0) * 0.1 * envelope
		var release = maxf(0.0, (t - 0.18) / 0.22)
		if release > 0.0:
			sample += sin(TAU * 900.0 * t) * 0.2 * release * exp(-(t - 0.18) * 8.0)
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_pile_bunker_hit() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.45
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var attack = minf(t / 0.003, 1.0)
		var envelope = attack * exp(-t * 9.0)
		var boom_freq = lerp(120.0, 26.0, t / duration)
		var sample = sin(TAU * boom_freq * t) * 0.75 * envelope
		var clang_env = attack * exp(-t * 6.5)
		sample += sin(TAU * 520.0 * t) * 0.32 * clang_env
		sample += sin(TAU * 1040.0 * t) * 0.16 * clang_env
		sample += (randf() * 2.0 - 1.0) * 0.2 * attack * exp(-t * 30.0)
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_enemy_melee_swing() -> AudioStreamWAV:
	return _gen_noise_burst(0.15, 0.3)


func _gen_shield_block(ring_freq: float) -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.2
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 18.0)
		var sample = sin(TAU * ring_freq * t) * 0.35 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.1 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_shield_break() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.5
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 8.0)
		var sample = sin(TAU * lerp(2000.0, 200.0, t / duration) * t) * 0.4 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.25 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_pitch_variant(source: AudioStreamWAV, pitch_ratio: float) -> AudioStreamWAV:
	if source == null or source.data.is_empty():
		return source
	var new_rate := int(source.mix_rate * pitch_ratio)
	var new_stream := AudioStreamWAV.new()
	new_stream.data = source.data
	new_stream.format = source.format
	new_stream.mix_rate = new_rate
	new_stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return new_stream


func _gen_mech_footstep() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.2
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 18.0)
		var sample = sin(TAU * lerp(80.0, 25.0, t / duration) * t) * 0.5 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.2 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_mech_step_lift() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var duration: float = 0.15
	var num_samples: int = int(duration * sample_rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t: float = float(i) / sample_rate
		var envelope: float = exp(-t * 24.0)
		var freq: float = float(lerp(180.0, 380.0, t / duration))
		var sample: float = sin(TAU * freq * t) * 0.35 * envelope
		sample += sin(TAU * (freq * 2.0) * t) * 0.15 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.1 * envelope
		var val: int = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_mech_jump() -> AudioStreamWAV:
	return _gen_sine_sweep(80.0, 400.0, 0.15, 0.4)


func _gen_mech_land() -> AudioStreamWAV:
	return _gen_sine_sweep(400.0, 60.0, 0.2, 0.5)


## Procedural heavy-cannon fire fallback — sharp muzzle crack + deep boom + rumble tail.
## Used only when resources/audio/sfx/cannon_fire.* is missing.
func _gen_cannon_fire() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.7
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var sample := 0.0
		# Phase 1: sharp muzzle crack (0-0.06s).
		if t < 0.06:
			var crack_env := exp(-t * 55.0)
			sample += (randf() * 2.0 - 1.0) * 0.55 * crack_env
			sample += sin(TAU * 1600.0 * t) * 0.25 * crack_env
		# Phase 2: deep powder boom (0.02-0.35s).
		if t >= 0.02 and t < 0.35:
			var boom_env := exp(-(t - 0.02) * 11.0)
			sample += sin(TAU * lerp(150.0, 35.0, (t - 0.02) / 0.33) * t) * 0.65 * boom_env
		# Phase 3: rolling rumble tail (0.25-0.7s).
		if t >= 0.25:
			var rumble_env := exp(-(t - 0.25) * 7.0)
			sample += sin(TAU * 42.0 * t) * 0.3 * rumble_env
			sample += (randf() * 2.0 - 1.0) * 0.08 * rumble_env
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_war_explosion(duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate = 22050
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 6.0)
		var sample = sin(TAU * lerp(200.0, 30.0, t / duration) * t) * 0.6 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.3 * envelope
		var val = int(clamp(sample * volume * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_explosion(duration: float, volume: float) -> AudioStreamWAV:
	return _gen_war_explosion(duration, volume)


func _gen_armor_shatter() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.4
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 10.0)
		var sample = sin(TAU * lerp(1200.0, 200.0, t / duration) * t) * 0.3 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.4 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_tactical_ui_click() -> AudioStreamWAV:
	return _gen_sine_tone(880.0, 0.04, 0.15)


func _gen_tactical_ui_confirm() -> AudioStreamWAV:
	return _gen_sine_sweep(660.0, 1320.0, 0.08, 0.2)


func _gen_heavy_reload_complete() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.3
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 12.0)
		var sample = sin(TAU * lerp(400.0, 800.0, t / duration) * t) * 0.3 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.1 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_roller_skate_grunt() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.12
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 20.0)
		var sample = sin(TAU * lerp(120.0, 60.0, t / duration) * t) * 0.4 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.15 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_crack(duration: float, volume: float) -> AudioStreamWAV:
	return _gen_noise_burst(duration, volume)


func _gen_mech_armor_hit() -> AudioStreamWAV:
	var sample_rate = 22050
	var duration = 0.12
	var num_samples = int(duration * sample_rate)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t = float(i) / sample_rate
		var envelope = exp(-t * 25.0)
		var sample = sin(TAU * lerp(2000.0, 800.0, t / duration) * t) * 0.3 * envelope
		sample += (randf() * 2.0 - 1.0) * 0.15 * envelope
		var val = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_actuator() -> AudioStreamWAV:
	return _gen_sine_sweep(150.0, 50.0, 0.1, 0.35)


## Procedural cockpit hatch OPEN fallback (0.75s, matches hatch tween):
## pressure-release hiss -> low hydraulic slide -> end-stop clunk.
func _gen_hatch_open() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.75
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var progress := t / duration
		var hiss := (randf() * 2.0 - 1.0) * 0.35 * exp(-t * 14.0)
		var slide := sin(TAU * lerpf(130.0, 70.0, progress) * t) * 0.30 * sin(PI * progress)
		var clunk := 0.0
		if t > 0.62:
			var ct := (t - 0.62) / 0.13
			clunk = (sin(TAU * lerpf(900.0, 300.0, ct) * (t - 0.62)) * 0.5 + (randf() * 2.0 - 1.0) * 0.25) * exp(-ct * 6.0) * 0.5
		var sample := (hiss + slide + clunk) * 0.5
		var val := int(clampf(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


## Procedural cockpit hatch CLOSE fallback (0.75s): slide -> heavy seal clunk + low thud.
func _gen_hatch_close() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.75
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var progress := t / duration
		var slide := sin(TAU * lerpf(90.0, 140.0, progress) * t) * 0.28 * sin(PI * progress)
		var scrape := (randf() * 2.0 - 1.0) * 0.12 * sin(PI * progress)
		var seal := 0.0
		if t > 0.60:
			var ct := (t - 0.60) / 0.15
			seal = (sin(TAU * lerpf(700.0, 180.0, ct) * (t - 0.60)) * 0.55 + (randf() * 2.0 - 1.0) * 0.30) * exp(-ct * 5.0) * 0.55
			seal += sin(TAU * 55.0 * (t - 0.60)) * 0.25 * exp(-ct * 4.0)
		var sample := (slide + scrape + seal) * 0.5
		var val := int(clampf(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


func _gen_retreat_alert() -> AudioStreamWAV:
	return _gen_sine_sweep(1100.0, 400.0, 0.3, 0.3)


## Procedural cloth tear — high-frequency rip with fiber snaps.
## pitch_mult scales frequency for variation (1.0 = default).
func _gen_cloth_tear(pitch_mult: float = 1.0) -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.15
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		var progress := t / duration
		# Fast-decay envelope for ripping sound
		var envelope := exp(-t * 18.0) * (1.0 - progress * 0.3)
		# Base: filtered noise (fabric fibers tearing)
		var noise := (randf() * 2.0 - 1.0)
		# Add tonal component (high-pitch fiber snap)
		var snap := sin(TAU * 3200.0 * pitch_mult * t) * 0.15
		# Occasional crackle (fiber popping)
		var crackle := 0.0
		if randf() < 0.08:
			crackle = (randf() * 2.0 - 1.0) * 0.4
		var sample := (noise * 0.5 + snap + crackle) * envelope * 0.35
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


# ═══════════════════════════════════════════════════════════════════════
# WEATHER AMBIENCE LOOP GENERATORS (seamless looping ambient sounds)
# ═══════════════════════════════════════════════════════════════════════


func _gen_rain_ambience() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 1.5
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		# Filtered noise (rain bed)
		var noise := (randf() * 2.0 - 1.0)
		# Tonal bed — soft mid-range hum
		var tonal := sin(TAU * 400.0 * t) * 0.3 + sin(TAU * 800.0 * t) * 0.15
		# Random drip pops every ~80ms
		var drip := 0.0
		if fmod(t, 0.08) < 0.008 and randf() < 0.4:
			drip = sin(TAU * 2400.0 * t) * exp(-fmod(t, 0.08) * 500.0) * 0.5
		# Soft low rumble (distant thunder base)
		var rumble := sin(TAU * 35.0 * t) * 0.12
		var sample := (noise * 0.3 + tonal + drip + rumble) * 0.25
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = num_samples
	return stream


func _gen_wind_ambience() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 2.0
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		# Slow sine sweeps (wind gusts)
		var gust := sin(TAU * 0.3 * t) * 0.4 + sin(TAU * 0.7 * t) * 0.2
		# Filtered noise bed
		var noise := (randf() * 2.0 - 1.0) * 0.3
		# Mid-frequency whistling
		var whistle := sin(TAU * lerp(300.0, 600.0, sin(TAU * 0.15 * t) * 0.5 + 0.5) * t) * 0.15
		var sample := (gust + noise + whistle) * 0.35
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = num_samples
	return stream


func _gen_sandstorm_ambience() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 1.5
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		# Gritty noise bed (sand particles)
		var grit := (randf() * 2.0 - 1.0)
		# Mid-frequency whine (wind through dunes)
		var whine := sin(TAU * lerp(200.0, 500.0, sin(TAU * 0.4 * t) * 0.5 + 0.5) * t) * 0.2
		# Low rumble (sandstorm bass)
		var rumble := sin(TAU * 55.0 * t) * 0.25
		# Occasional grit pop
		var pop := 0.0
		if randf() < 0.03:
			pop = (randf() * 2.0 - 1.0) * 0.3
		var sample := (grit * 0.35 + whine + rumble + pop) * 0.3
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = num_samples
	return stream


func _gen_fog_ambience() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 2.5
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		# Very low-frequency hum (heavy fog)
		var hum := sin(TAU * 25.0 * t) * 0.2 + sin(TAU * 45.0 * t) * 0.1
		# Soft filtered noise
		var noise := (randf() * 2.0 - 1.0) * 0.15
		# Occasional soft whoosh
		var whoosh := 0.0
		var whoosh_t := fmod(t, 2.5)
		if whoosh_t > 1.8 and whoosh_t < 2.3:
			var wp := (whoosh_t - 1.8) / 0.5
			whoosh = sin(TAU * 180.0 * t) * 0.2 * sin(PI * wp)
		var sample := (hum + noise + whoosh) * 0.28
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = num_samples
	return stream


# ════════════════════════════════════════════════════════════════════════
# THUNDER CRACK — procedural thunder for rain weather
# ════════════════════════════════════════════════════════════════════════


## pitch_mult varies the crack tone for variety (0.85–1.15).
func _gen_thunder_crack(pitch_mult: float = 1.0) -> AudioStreamWAV:
	var sample_rate: int = 22050
	var duration: float = 1.8
	var num_samples: int = int(duration * sample_rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t: float = float(i) / sample_rate
		var sample: float = 0.0
		# Phase 1: Sharp crack (0–0.08s) — high-frequency snap
		if t < 0.08:
			var crack_env: float = exp(-t * 60.0)
			sample += sin(TAU * 1800.0 * pitch_mult * t) * 0.5 * crack_env
			sample += (randf() * 2.0 - 1.0) * 0.6 * crack_env
		# Phase 2: Low boom (0.02–0.5s) — deep impact
		elif t < 0.5:
			var boom_env: float = exp(-(t - 0.02) * 8.0)
			sample += sin(TAU * 45.0 * pitch_mult * t) * 0.55 * boom_env
			sample += sin(TAU * 70.0 * pitch_mult * t) * 0.3 * boom_env
			sample += (randf() * 2.0 - 1.0) * 0.15 * boom_env
		# Phase 3: Rumble tail (0.4–1.8s) — rolling echo
		elif t < 1.8:
			var rumble_env: float = exp(-(t - 0.4) * 3.0)
			sample += sin(TAU * 30.0 * pitch_mult * t) * 0.3 * rumble_env
			sample += sin(TAU * 55.0 * pitch_mult * t) * 0.15 * rumble_env
			sample += (randf() * 2.0 - 1.0) * 0.1 * rumble_env
		# Occasional secondary crack (at ~0.15s)
		if t > 0.12 and t < 0.20:
			var sc_env: float = exp(-(t - 0.12) * 40.0)
			sample += sin(TAU * 1200.0 * pitch_mult * t) * 0.25 * sc_env
		var val: int = int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream


# ════════════════════════════════════════════════════════════════════════
# DISTANT THUNDER RUMBLE — continuous low hum during heavy rain
# ════════════════════════════════════════════════════════════════════════


## Low-frequency rumble loop for distant thunder atmosphere.
## Seamless 4-second loop with rolling low-frequency waves.
func _gen_distant_thunder_rumble() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 4.0
	var num_samples := int(duration * sample_rate)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	for i in range(num_samples):
		var t := float(i) / sample_rate
		# Multiple low-frequency sine waves for rolling rumble
		var rumble := 0.0
		rumble += sin(TAU * 18.0 * t) * 0.35   # Very deep base
		rumble += sin(TAU * 28.0 * t) * 0.25   # Mid-low body
		rumble += sin(TAU * 42.0 * t) * 0.15   # Upper-low presence
		# Slow amplitude modulation (rolling effect)
		var roll := sin(TAU * 0.15 * t) * 0.5 + 0.5
		roll *= sin(TAU * 0.23 * t) * 0.4 + 0.6
		# Soft filtered noise bed (rain atmosphere underneath)
		var noise := (randf() * 2.0 - 1.0) * 0.08
		var sample := (rumble * roll + noise) * 0.3
		var val := int(clamp(sample * 32767.0, -32767.0, 32767.0))
		data[i * 2] = val & 0xFF
		data[i * 2 + 1] = (val >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.data = data
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = num_samples
	return stream
