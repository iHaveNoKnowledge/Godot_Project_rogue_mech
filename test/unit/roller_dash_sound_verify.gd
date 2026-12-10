extends Node
## ROLLER DASH SOUND VERIFY — the roller dash loop is the ComfyUI roller_dash clip, looping,
## and its pitch climbs with speed so the sound accelerates with the mech.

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


func _ready() -> void:
	var stream = AudioManager.sfx._sound_cache.get("roller_dash")
	_check(stream is AudioStreamMP3, "the roller dash loop is the ComfyUI mp3 clip")
	if stream is AudioStreamMP3:
		_check(stream.loop, "the roller dash clip loops while the mech is dashing")
		_check(stream.get_length() > 0.5, "the roller dash clip is long enough to loop (%.2fs)" % stream.get_length())
	_check(ResourceLoader.exists(ROLLER_STREAM_PATH), "the clip ships as roller_dash.mp3 in resources/audio/sfx")

	# Speed ramp: pitch climbs from idle to full speed, then falls back when the dash stops.
	for i in 60:
		AudioManager.update_roller_dash(Vector3.ZERO, 1.0)
	var player = AudioManager.sfx._roller_player
	_check(player != null and player.pitch_scale > SfxManager.ROLLER_PITCH_MAX - 0.05,
		"pitch rises to full speed (%.2f)" % (player.pitch_scale if player else -1.0))
	AudioManager.stop_roller_dash()
	AudioManager.update_roller_dash(Vector3.ZERO, 0.0)
	_check(player.pitch_scale < SfxManager.ROLLER_PITCH_MIN + 0.1,
		"pitch returns to idle when the speed drops (%.2f)" % player.pitch_scale)

	print("ROLLER_DASH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
