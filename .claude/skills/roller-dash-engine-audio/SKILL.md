---
name: "roller-dash-engine-audio"
description: "Use when making or fixing engine, motor, boost or roller-dash sounds in the Valkren / rogue mech Godot project, or any sound that should rev up and down with speed or throttle."
---

# Roller dash / engine audio: the required method

The owner wants mech movement sounds, roller dash first, to rev up and down like a car engine.
An engine sound is NOT one audio file played on loop. That is the current bug: one loop, started and stopped, sounds flat and fake. Never ship it that way.

The required method is **layered RPM loops**: several seamless loops, each recorded at a different constant RPM, all playing at once. A smoothed RPM value drives the **pitch** and the **crossfade** of every layer every frame. One-shot sounds are added on top for the start and stop of the dash.

## 1. Gameplay signals (read every frame)

- `drive` 0..1: how hard the dash is being pushed (dash or boost held, input strength). This is the "throttle".
- `speed`: the mech's real ground speed (m/s).
- `grounded`: whether the rollers touch the ground.

Keep `drive` and `speed` separate. The motor follows `drive` (fast). The wheel and ground noise follows `speed` (physical). This is why a real engine screams the moment you floor it even though the car is still slow.

## 2. Virtual RPM with inertia

```
target_rpm = lerp(IDLE_RPM, MAX_RPM, drive)
rate = RISE_RATE if target_rpm > rpm else FALL_RATE   # rise faster than fall, e.g. 2.5 vs 1.5
rpm = lerp(rpm, target_rpm, 1 - exp(-rate * delta))   # frame-rate independent
```

Never set pitch straight from input. Without the smoothing it snaps and sounds like a toy.

## 3. Motor layers: pitch + equal-power crossfade

- Use 2 layers at minimum (low, high), 3 to 4 is better (e.g. idle 1000, mid 2500, high 4500, top 6500 virtual RPM).
- Each layer has a `ref_rpm`: the RPM it was recorded at.
- `pitch_scale = rpm / ref_rpm`, clamped to about 0.6..1.8. Pitch beyond ~2x sounds like a chipmunk: that is what extra layers are for.
- Weights: between the two layers whose ref_rpm surround the current rpm, `t` = position 0..1 between them, then `w_lower = cos(t*PI/2)`, `w_upper = sin(t*PI/2)`, all other layers 0. Equal power: plain linear crossfade makes the middle dip.
- Apply with `volume_db = linear_to_db(max(weight * gain, 0.0001))`.
- **Load**: `gain = 0.6 + 0.4 * drive`. Pushing is louder than coasting. Optional: an `AudioEffectLowPassFilter` on the mech's bus whose cutoff rises with `drive` (pushing sounds brighter, releasing sounds muffled). Optional extra: separate on-load and off-load loop sets.

## 4. Roller / ground layer

One loop of wheel, ground and friction noise, separate from the motor:
- volume from `speed / MAX_SPEED`, 0 when not `grounded` (fade over ~0.05 s, never cut).
- `pitch_scale = lerp(0.8, 1.4, speed_norm)`.

## 5. One-shots on edges only

- `dash_start` (kick, boost burst) on the rising edge of the dash.
- `dash_stop` (skid, brake) on the falling edge, only if speed is above a threshold.
- Add a short cooldown so spamming dash does not stack shots. Use a separate player so loops are never interrupted.

## 6. Hard rules

- All loops `play()` once in `_ready()` and run forever. Silence = volume, never `stop()` / `play()` per dash (restarting causes clicks and resets the loop).
- Loops must be seamless, with Loop enabled in the import settings (WAV: loop mode Forward; OGG: loop on).
- All layers of a mech go to the same bus and the same 3D position (`AudioStreamPlayer3D` children of the mech).
- Update every frame in `_process`, never only on input events.
- Enemies and grunts: same component but 2 layers max and no one-shots beyond start, to save voices. The player mech gets the full version.

## 7. Reference component (Godot 4)

```gdscript
class_name RollerDashAudio
extends Node3D

@export var motor_streams: Array[AudioStream] = []   # sorted low -> high
@export var motor_ref_rpm: Array[float] = [1000.0, 4500.0]
@export var roll_stream: AudioStream
@export var dash_start_sfx: AudioStream
@export var dash_stop_sfx: AudioStream
@export var idle_rpm := 1000.0
@export var max_rpm := 7000.0
@export var max_speed := 30.0
@export var rise_rate := 2.5
@export var fall_rate := 1.5

var drive := 0.0      # set by the mech each frame, 0..1
var speed := 0.0      # set by the mech each frame, m/s
var grounded := true

var rpm := 1000.0
var _motor: Array[AudioStreamPlayer3D] = []
var _roll: AudioStreamPlayer3D
var _oneshot: AudioStreamPlayer3D
var _roll_gain := 0.0
var _was_dashing := false

func _ready() -> void:
	rpm = idle_rpm
	for s in motor_streams:
		_motor.append(_make(s))
	_roll = _make(roll_stream)
	_oneshot = AudioStreamPlayer3D.new()
	add_child(_oneshot)

func _make(s: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	if s: p.play()
	return p

func _process(delta: float) -> void:
	var target := lerpf(idle_rpm, max_rpm, drive)
	var rate := rise_rate if target > rpm else fall_rate
	rpm = lerpf(rpm, target, 1.0 - exp(-rate * delta))

	var gain := 0.6 + 0.4 * drive
	var n := _motor.size()
	for i in n:
		_motor[i].pitch_scale = clampf(rpm / motor_ref_rpm[i], 0.6, 1.8)
		_motor[i].volume_db = linear_to_db(maxf(_layer_weight(i) * gain, 0.0001))

	var speed_n := clampf(speed / max_speed, 0.0, 1.0)
	var roll_target := speed_n if grounded else 0.0
	_roll_gain = lerpf(_roll_gain, roll_target, 1.0 - exp(-20.0 * delta))
	_roll.volume_db = linear_to_db(maxf(_roll_gain, 0.0001))
	_roll.pitch_scale = lerpf(0.8, 1.4, speed_n)

	var dashing := drive > 0.5
	if dashing and not _was_dashing:
		_shot(dash_start_sfx)
	elif not dashing and _was_dashing and speed_n > 0.4:
		_shot(dash_stop_sfx)
	_was_dashing = dashing

func _layer_weight(i: int) -> float:
	var n := motor_ref_rpm.size()
	if n == 1: return 1.0
	if rpm <= motor_ref_rpm[0]: return 1.0 if i == 0 else 0.0
	if rpm >= motor_ref_rpm[n - 1]: return 1.0 if i == n - 1 else 0.0
	for k in n - 1:
		var a := motor_ref_rpm[k]
		var b := motor_ref_rpm[k + 1]
		if rpm >= a and rpm <= b:
			var t := (rpm - a) / (b - a)
			if i == k: return cos(t * PI / 2.0)
			if i == k + 1: return sin(t * PI / 2.0)
			return 0.0
	return 0.0

func _shot(s: AudioStream) -> void:
	if s == null: return
	_oneshot.stream = s
	_oneshot.play()
```

The mech controller only sets `drive`, `speed`, `grounded` each frame. All the sound logic stays in this component.

## 8. When there are no audio assets yet

Generate placeholder loops offline with Python (numpy + scipy), save as WAV into the project, and mark them as placeholders. Each loop is one constant RPM, 2 s long, seamless:

- Firing / motor frequency `f = rpm / 60 * cylinders / 2` (use 4 cylinders).
- Signal = per-cycle pulse `exp(-phase_frac * 9)` + half-order sine rumble + noise multiplied by the pulse, then a 2nd-order low-pass around 1800 Hz. For a mech motor (more electric), add a quiet whine sine at about 8x the motor frequency.
- Roll loop: band-passed noise (~300-3000 Hz) with slow random amplitude wobble.
- Make the loop seamless: choose a length that is a whole number of cycles, or crossfade the last 50 ms into the start.

## 9. Check before saying it is done

Render an offline preview WAV with the same math (layers, pitch = rpm/ref, equal-power weights, inertia) over a scripted run: idle 0.5 s, full dash 2 s, release 1 s, two quick taps. Give it to the owner to listen to. It must have:

- a continuous rise and fall in pitch, no steps or jumps;
- no clicks at loop points or when the dash starts or stops;
- no volume dip in the middle of the crossfade;
- a top speed that does not sound like a chipmunk (add a layer if it does).

If any of these fail, fix it before reporting done. A single looping file never passes.
## 10. This project (Godot_Project_rogue_mech)

- Target Godot 4.6.2.stable (see `AGENTS.md`).
- Current state, which is the bug this skill replaces: `scripts/autoload/sfx_manager.gd` has a single `_roller_player` on the `Movement` bus. `update_roller_dash(pos, speed_ratio)` bends the pitch of one `roller_dash` loop, and `stop_roller_dash()` calls `stop()`. `scripts/mecha/mecha_controller.gd` calls these from `_physics_process` (search "Roller audio").
- Audio authority is `AudioManager` (autoload) -> `SfxManager`. Do not bypass it with a new standalone node on the mech. Rebuild the roller-dash section of `SfxManager` into the layered method above (motor layers + roll layer + start/stop one-shots, all on the `Movement` bus), and keep `AudioManager.update_roller_dash` / `stop_roller_dash` as the public API. Extend the signature for `drive` and `grounded` if needed; the section 7 component is the reference for the math, not a reason to add a second authority.
- `stop_roller_dash()` must fade the layers to silence, not `stop()` the players. Keep `combat_muted` and the `_exit_tree()` cleanup working.
- Update `test/unit/roller_dash_sfx_verify.gd` to the new behaviour (layers exist and loop, pitch rises with rpm, crossfade weights are equal-power, stop fades instead of cutting, combat_muted still silences), then run `./run_tests.sh` per `AGENTS.md`.
- Audio files go through the existing `_pick_stream` / `_sound_cache` names, e.g. `roller_motor_low`, `roller_motor_high`, `roller_roll`, `roller_dash_start`, `roller_dash_stop`. If a file is missing, fall back to a generated placeholder the same way the current code does.
