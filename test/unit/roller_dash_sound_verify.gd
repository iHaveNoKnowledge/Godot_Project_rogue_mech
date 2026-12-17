extends Node
## ROLLER DASH SOUND VERIFY — the roller dash plays the ComfyUI clip once, stretched at the start,
## and revs up through the dash like an accelerating car. It does not loop or restart mid-dash.

const ROLLER_STREAM_PATH := "res://resources/audio/sfx/roller_dash.mp3"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ROLLER_DASH OK: " + name)
	else:
		_fails += 1
		printerr("ROLLER_DASH FAIL: " + name)


func _hold_dash(seconds: float, speed_ratio: float) -> void:
	var end_ms := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end_ms:
		AudioManager.update_roller_dash(Vector3.ZERO, speed_ratio)
		await get_tree().process_frame


func _ready() -> void:
	var stream = AudioManager.sfx._sound_cache.get("roller_dash")
	_check(stream is AudioStreamMP3, "the roller dash sound is the ComfyUI mp3 clip")
	if stream is AudioStreamMP3:
		_check(not stream.loop, "the roller dash clip plays once, not looped")
	_check(ResourceLoader.exists(ROLLER_STREAM_PATH), "the clip ships as roller_dash.mp3 in resources/audio/sfx")

	# Start of a dash: stretched, low pitch.
	AudioManager.stop_roller_dash()
	AudioManager.update_roller_dash(Vector3.ZERO, 0.0)
	var player = AudioManager.sfx._roller_player
	_check(player != null and player.playing, "the dash starts the clip")
	_check(player != null and player.pitch_scale < SfxManager.ROLLER_PITCH_MIN + 0.1,
		"the clip starts stretched at low pitch (%.2f)" % (player.pitch_scale if player else -1.0))

	# Half a second into the dash the pitch has climbed partway, like a revving engine.
	await _hold_dash(0.5, 0.0)
	var mid_pitch: float = player.pitch_scale
	_check(mid_pitch > SfxManager.ROLLER_PITCH_MIN + 0.3, "pitch climbs through the dash (%.2f)" % mid_pitch)

	# Speed pushes the pitch to the top even early in the dash.
	AudioManager.update_roller_dash(Vector3.ZERO, 1.0)
	_check(player.pitch_scale > SfxManager.ROLLER_PITCH_MAX - 0.05,
		"full speed takes the pitch to the top (%.2f)" % player.pitch_scale)

	# Stop ends the clip and the next dash starts stretched again.
	AudioManager.stop_roller_dash()
	_check(not player.playing, "stopping the dash stops the clip")
	AudioManager.update_roller_dash(Vector3.ZERO, 0.0)
	_check(player.pitch_scale < SfxManager.ROLLER_PITCH_MIN + 0.1, "the next dash starts stretched again (%.2f)" % player.pitch_scale)
	AudioManager.stop_roller_dash()

	# The old procedural skid grunt used to play over the dash every few tenths of a second.
	var controller_src := FileAccess.get_file_as_string("res://scripts/mecha/mecha_controller.gd")
	_check(not controller_src.contains("play_roller_skate"), "the dash does not layer the old skid grunt over the clip")

	print("ROLLER_DASH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
