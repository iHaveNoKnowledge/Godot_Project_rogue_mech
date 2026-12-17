extends Node
## ARMOR DETAIL CONTRAST VERIFY — the armor detail overlay carries visible surface relief.
## A flat overlay (near-constant mid-gray) multiplies the mech to nothing, so the look reads as plain.

const DETAIL_PATH := "res://resources/textures/mech/comfy_armor_detail.png"
const MIN_STD := 0.10
const SAMPLE_STEP := 8

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("ARMOR_DETAIL OK: " + name)
	else:
		_fails += 1
		printerr("ARMOR_DETAIL FAIL: " + name)


func _ready() -> void:
	var tex := load(DETAIL_PATH) as Texture2D
	_check(tex != null, "the armor detail overlay loads")
	if tex != null:
		var img := tex.get_image()
		_check(img != null, "the overlay exposes pixel data")
		if img != null:
			var sum := 0.0
			var sum_sq := 0.0
			var n := 0
			for y in range(0, img.get_height(), SAMPLE_STEP):
				for x in range(0, img.get_width(), SAMPLE_STEP):
					var v := img.get_pixel(x, y).get_luminance()
					sum += v
					sum_sq += v * v
					n += 1
			var mean := sum / float(n)
			var std := sqrt(maxf(sum_sq / float(n) - mean * mean, 0.0))
			_check(absf(mean - 0.5) < 0.05, "the overlay averages mid-gray so it does not darken the armor (mean %.3f)" % mean)
			_check(std >= MIN_STD, "the overlay has visible relief (std %.3f, need %.2f)" % [std, MIN_STD])

	print("ARMOR_DETAIL_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
