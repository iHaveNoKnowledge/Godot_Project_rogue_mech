extends Node

## Headless verification of the roller-dash engine sound (layered RPM loops):
##   1. Four seamless motor loops, one ground loop and two one-shots are cached,
##      and the loops have no click at the loop point.
##   2. The crossfade weights are equal-power: two layers at most, constant power,
##      a full-weight layer exactly at its reference RPM.
##   3. The virtual RPM has inertia (rises faster than it falls) and drives pitch.
##   4. stop_roller_dash() fades the loops to silence and never stop()s them.
##   5. combat_muted silences the loops, and the one-shots fire only on the edges.
##   6. A real mecha_controller freed by a scene swap releases the throttle via
##      _exit_tree() so no ghost engine keeps running on the autoload.
## Run: godot --headless --path . res://test/unit/roller_dash_sfx_verify.tscn

var _fails := 0
var _checks := 0
var sfx: SfxManager


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ROLLER_OK: " + name)
	else:
		_fails += 1
		printerr("ROLLER_FAIL: " + name)


## Largest sample step inside the loop vs the step across the loop point.
func _loop_click_ratio(stream: AudioStreamWAV) -> float:
	var data := stream.data
	var n := data.size() / 2
	var max_step := 1.0
	var prev := _sample_at(data, 0)
	for i in range(1, n):
		var cur := _sample_at(data, i)
		max_step = maxf(max_step, absf(cur - prev))
		prev = cur
	var wrap_step := absf(_sample_at(data, 0) - _sample_at(data, n - 1))
	return wrap_step / max_step


func _sample_at(data: PackedByteArray, i: int) -> float:
	var v: int = data[i * 2] | (data[i * 2 + 1] << 8)
	if v >= 32768:
		v -= 65536
	return float(v)


func _settle_idle() -> void:
	sfx.stop_roller_dash()
	sfx.tick_roller(10.0)


func _ready() -> void:
	await get_tree().process_frame
	sfx = AudioManager.sfx

	# 1. Cached assets.
	for i in SfxManager.ROLLER_LAYER_REF_RPM.size():
		var motor: Variant = sfx._sound_cache.get("roller_motor_%d" % i)
		_check(motor is AudioStreamWAV and motor.loop_mode == AudioStreamWAV.LOOP_FORWARD, "motor layer %d is a looping WAV" % i)
		if motor is AudioStreamWAV:
			var click: float = _loop_click_ratio(motor)
			_check(click <= 1.0, "motor layer %d has no click at the loop point (wrap/max step %.2f)" % [i, click])
	var roll: Variant = sfx._sound_cache.get("roller_roll")
	_check(roll is AudioStreamWAV and roll.loop_mode == AudioStreamWAV.LOOP_FORWARD, "ground loop is a looping WAV")
	if roll is AudioStreamWAV:
		var roll_click: float = _loop_click_ratio(roll)
		_check(roll_click <= 1.0, "ground loop has no click at the loop point (wrap/max step %.2f)" % roll_click)
	for shot_name in ["roller_dash_start", "roller_dash_stop"]:
		var shot: Variant = sfx._sound_cache.get(shot_name)
		_check(shot is AudioStreamWAV and shot.data.size() > 2000 and shot.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s is a non-looping one-shot" % shot_name)
	_check(AudioManager.has_method("update_roller_dash") and AudioManager.has_method("stop_roller_dash"), "AudioManager keeps its roller API")

	# 2. Equal-power crossfade.
	var refs := SfxManager.ROLLER_LAYER_REF_RPM
	var worst_power_error := 0.0
	var max_audible := 0
	var rpm := SfxManager.ROLLER_IDLE_RPM
	while rpm <= SfxManager.ROLLER_MAX_RPM:
		var power := 0.0
		var audible := 0
		for i in refs.size():
			var w := SfxManager.roller_layer_weight(i, rpm)
			power += w * w
			if w > 0.0001:
				audible += 1
		worst_power_error = maxf(worst_power_error, absf(power - 1.0))
		max_audible = maxi(max_audible, audible)
		rpm += 25.0
	_check(worst_power_error < 0.001, "crossfade keeps constant power across the whole range (error %.5f)" % worst_power_error)
	_check(max_audible <= 2, "at most two layers are audible at once (%d)" % max_audible)
	for i in refs.size():
		_check(is_equal_approx(SfxManager.roller_layer_weight(i, refs[i]), 1.0), "layer %d is full weight at its reference RPM" % i)

	# 3. Inertia and pitch.
	_settle_idle()
	sfx.update_roller_dash(Vector3.ZERO, 1.0, 1.0)
	_check(sfx._roller_motor.size() == refs.size(), "one player per motor layer is created")
	for player in sfx._roller_motor:
		_check(player.playing, "%s loops from the first frame" % player.name)
	var start_rpm := sfx.roller_rpm
	var start_pitch: float = sfx._roller_motor[0].pitch_scale
	sfx.tick_roller(0.3)
	var rise_fraction := (sfx.roller_rpm - start_rpm) / (SfxManager.ROLLER_MAX_RPM - start_rpm)
	_check(sfx.roller_rpm > start_rpm, "rpm climbs when the dash is floored (%.0f -> %.0f)" % [start_rpm, sfx.roller_rpm])
	_check(sfx._roller_motor[0].pitch_scale > start_pitch, "the idle layer's pitch rises with rpm (%.2f -> %.2f)" % [start_pitch, sfx._roller_motor[0].pitch_scale])
	for _i in range(120):
		sfx.tick_roller(1.0 / 60.0)
	_check(sfx.roller_rpm > SfxManager.ROLLER_MAX_RPM * 0.9, "rpm reaches the top while the dash is held (%.0f)" % sfx.roller_rpm)
	var pitches_in_band := true
	for player in sfx._roller_motor:
		if player.pitch_scale < SfxManager.ROLLER_LAYER_PITCH_MIN - 0.001 or player.pitch_scale > SfxManager.ROLLER_LAYER_PITCH_MAX + 0.001:
			pitches_in_band = false
	_check(pitches_in_band, "every layer's pitch stays inside the chipmunk-safe band")
	var top_rpm := sfx.roller_rpm
	sfx.stop_roller_dash()
	sfx.tick_roller(0.3)
	var fall_fraction := (top_rpm - sfx.roller_rpm) / (top_rpm - SfxManager.ROLLER_IDLE_RPM)
	_check(rise_fraction > fall_fraction, "rpm rises faster than it falls (rise %.2f vs fall %.2f)" % [rise_fraction, fall_fraction])

	# 4. Stop fades, never stop()s.
	sfx.tick_roller(4.0)
	var all_silent := true
	var all_playing := true
	for player in sfx._roller_motor:
		if player.volume_db > -60.0:
			all_silent = false
		if not player.playing:
			all_playing = false
	_check(all_silent, "stop_roller_dash fades every motor layer to silence")
	_check(all_playing, "the loops keep running while silent (no stop/restart click)")
	_check(sfx._roller_roll.playing and sfx._roller_roll.volume_db <= -60.0, "the ground loop is silent but still running after the stop")
	_check(sfx.roller_rpm < SfxManager.ROLLER_IDLE_RPM + 100.0, "rpm winds back down to idle after the stop (%.0f)" % sfx.roller_rpm)

	# 5. One-shots on edges only, and combat_muted.
	_settle_idle()
	sfx._roller_last_shot_ms = -100000
	sfx.update_roller_dash(Vector3.ZERO, 0.8, 1.0)
	_check(sfx._roller_shot.playing and sfx._roller_shot.stream == sfx._sound_cache["roller_dash_start"], "starting the dash plays the kick one-shot")
	sfx._roller_shot.stop()
	sfx.update_roller_dash(Vector3.ZERO, 0.8, 1.0)
	_check(not sfx._roller_shot.playing, "holding the dash does not retrigger the kick")
	sfx._roller_last_shot_ms = -100000
	sfx.stop_roller_dash()
	_check(sfx._roller_shot.playing and sfx._roller_shot.stream == sfx._sound_cache["roller_dash_stop"], "releasing a fast dash plays the skid one-shot")
	_settle_idle()
	sfx._roller_last_shot_ms = -100000
	sfx.update_roller_dash(Vector3.ZERO, 0.1, 1.0)
	sfx._roller_shot.stop()
	sfx._roller_last_shot_ms = -100000
	sfx.stop_roller_dash()
	_check(not sfx._roller_shot.playing, "releasing a slow dash does not skid")

	_settle_idle()
	AudioManager.combat_muted = true
	AudioManager.update_roller_dash(Vector3.ZERO, 0.9, 1.0)
	sfx.tick_roller(0.5)
	var muted := true
	for player in sfx._roller_motor:
		if player.volume_db > -60.0:
			muted = false
	_check(muted, "combat_muted silences the engine")
	AudioManager.combat_muted = false

	await _verify_mech_exit_releases_throttle()

	print("ROLLER_DASH_SFX_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	await get_tree().process_frame
	get_tree().quit(1 if _fails > 0 else 0)


func _verify_mech_exit_releases_throttle() -> void:
	_settle_idle()
	var mech = load("res://scenes/mecha/mecha_base.tscn").instantiate()
	add_child(mech)
	await get_tree().process_frame
	AudioManager.update_roller_dash(mech.global_position, 0.5, 1.0)
	_check(sfx._roller_engaged, "the engine is engaged while the mech rolls")
	mech.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not sfx._roller_engaged, "freeing the mech releases the throttle (_exit_tree)")
	sfx.tick_roller(4.0)
	var silent := true
	for player in sfx._roller_motor:
		if player.volume_db > -60.0:
			silent = false
	_check(silent, "the engine fades out after the mech is freed")
