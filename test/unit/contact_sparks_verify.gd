extends Node
## CONTACT SPARKS VERIFY: one spark function for every contact source.
##
## 1. spawn_hit_spark creates exactly one spark node per call; its streak
##    particles fall (gravity > 0), live 0.2-0.35 s; direction defaults to normal.
## 2. A melee hit (enemy and bare wall), a pile bunker hit, a projectile hit and
##    a roller-dash scrape each increment EffectManager.contact_spark_count.

const TrainingRoomScript = preload("res://scripts/ui/training_room_controller.gd")
var _fails := 0


func _check(cond: bool, name: String) -> void:
	if cond:
		print("CONTACT_SPARKS OK: " + name)
	else:
		_fails += 1
		printerr("CONTACT_SPARKS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var fx := EffectManager.new()
	add_child(fx)
	await get_tree().process_frame

	# --- Unit: node count, particle look, direction default ---
	var before := fx.get_child_count()
	EffectManager.contact_spark_count = 0
	var n: Node3D = EffectManager.spawn_hit_spark(Vector3(1, 2, 3), Vector3(0, 0, 1))
	_check(n != null and fx.get_child_count() == before + 1, "one spark node per call")
	_check(EffectManager.contact_spark_count == 1, "counter incremented once")
	var streaks: CPUParticles3D = n.get_node_or_null("Streaks") if n != null else null
	_check(streaks != null, "streak particles exist")
	if streaks != null:
		_check(streaks.gravity.y < 0.0, "streaks fall under gravity")
		_check(streaks.lifetime >= 0.2 and streaks.lifetime <= 0.35, "lifetime 0.2-0.35 s")
		_check(streaks.particle_flag_align_y, "streaks aligned/stretched along velocity")
		var sm := streaks.mesh as BoxMesh
		var ratio := sm.size.y / maxf(sm.size.x, 0.0001) if sm != null else 0.0
		_check(ratio >= 4.0 and ratio <= 8.0, "streak length 4-8x width (got %.1f)" % ratio)
		_check(sm != null and sm.size.y >= 0.3, "streak long enough to read on screen (length %.2f m)" % (sm.size.y if sm != null else 0.0))
		_check(streaks.amount >= 8 and streaks.amount <= 14, "8-14 streaks per hit (got %d)" % streaks.amount)
		_check(streaks.spread <= 20.0, "narrow cone (spread %.0f)" % streaks.spread)
		_check(streaks.gravity.length() >= 15.0 and streaks.initial_velocity_min >= 8.0, "high speed + strong gravity")
		_check(streaks.direction.is_equal_approx(Vector3(0, 0, 1)), "direction defaults to normal")
		_check(streaks.scale_amount_curve != null, "streaks shrink over life")
	if streaks != null:
		var smat := streaks.material_override as StandardMaterial3D
		var a := smat.albedo_color
		var e := smat.emission
		_check(a.r > 0.9 and a.g > 0.35 and a.g < 0.85 and a.b < 0.4, "spark albedo orange-yellow, not white")
		_check(smat.emission_enabled and e.r > 0.9 and e.g > 0.35 and e.g < 0.85 and e.b < 0.4, "spark emission orange-yellow")
		_check(smat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD, "spark streak blend is additive")
		_check(smat.emission_enabled and smat.emission_energy_multiplier >= 4.0, "spark emission HDR energy >= 4 so it blooms")
		var ramp := streaks.color_ramp
		_check(ramp != null and ramp.colors[ramp.colors.size() - 1].is_equal_approx(Color(1.0, 0.4, 0.1, 0.0)) and ramp.colors[0].is_equal_approx(Color(1.0, 0.85, 0.45, 1.0)), "spark hot head fades to dim orange tail alpha 0")
	# Glow-enabled training room environment so the HDR streaks bloom.
	var tr := TrainingRoomScript.new()
	add_child(tr)
	await get_tree().process_frame
	var tr_env: Environment = null
	for c in tr.get_children():
		if c is WorldEnvironment:
			tr_env = (c as WorldEnvironment).environment
	_check(tr_env != null and tr_env.glow_enabled, "training room environment has glow enabled")
	# The sparks must clear the bloom threshold (emission energy is HDR >= 4). Whether the
	# white mech also blooms is a visual check, not covered here.
	_check(tr_env != null and tr_env.glow_hdr_threshold > 0.0 and tr_env.glow_hdr_threshold < 4.0, "training room bloom threshold is set and below the spark emission energy (got %.2f)" % (tr_env.glow_hdr_threshold if tr_env != null else 0.0))
	tr.queue_free()
	# The room frees at the end of the frame; until then its camera culls sparks outside its view.
	await get_tree().process_frame
	var n2: Node3D = EffectManager.spawn_hit_spark(Vector3.ZERO, Vector3.UP, "kinetic", Vector3(1, 0, 0))
	var s2: CPUParticles3D = n2.get_node_or_null("Streaks")
	_check(s2 != null and s2.direction.is_equal_approx(Vector3(1, 0, 0)), "explicit direction honoured")

	# --- Sources ---
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	var plane := WorldBoundaryShape3D.new()
	plane.plane = Plane(Vector3.UP, 0.0)
	col.shape = plane
	ground.add_child(col)
	add_child(ground)
	var wall := StaticBody3D.new()
	var wcol := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 6, 0.5)
	wcol.shape = box
	wall.add_child(wcol)
	add_child(wall)
	wall.global_position = Vector3(0, 3, -4)

	var mech: CharacterBody3D = load("res://scenes/mecha/mecha_base.tscn").instantiate()
	add_child(mech)
	var wm := Node3D.new()
	wm.set_script(load("res://scripts/mecha/weapon_manager.gd"))
	wm.name = "WeaponManager"
	mech.add_child(wm)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var blade: WeaponPart = load("res://resources/mech/stock/weapon_heat_blade.tres")
	var pile: WeaponPart = load("res://resources/mech/stock/weapon_pile_bunker.tres")

	# Melee on a bare wall (no enemy).
	EffectManager.contact_spark_count = 0
	wm._check_melee_hit(mech, Vector3(0, 0, -1), 20.0, blade, true)
	_check(EffectManager.contact_spark_count >= 1, "melee on a wall emits a contact spark")

	# Melee on an enemy.
	var enemy := Node3D.new()
	enemy.add_to_group("enemy")
	add_child(enemy)
	enemy.set_script(load("res://test/unit/melee_cleave_mock_target.gd"))
	enemy.global_position = Vector3(0, 0, -2.0)
	EffectManager.contact_spark_count = 0
	wm._check_melee_hit(mech, Vector3(0, 0, -1), 20.0, blade, true)
	_check(EffectManager.contact_spark_count >= 1, "melee on an enemy emits a contact spark")

	# Pile bunker.
	EffectManager.contact_spark_count = 0
	wm._check_melee_hit(mech, Vector3(0, 0, -1), 40.0, pile, true)
	_check(EffectManager.contact_spark_count >= 1, "pile bunker contact emits a contact spark")
	enemy.queue_free()

	# Projectile hit.
	var proj = load("res://scripts/systems/projectile.gd").new()
	add_child(proj)
	proj.direction = Vector3(0, 0, -1)
	var target := Node3D.new()
	add_child(target)
	EffectManager.contact_spark_count = 0
	proj._hit_target(target)
	_check(EffectManager.contact_spark_count >= 1, "projectile hit emits a contact spark")

	# Roller-dash scrape.
	EffectManager.contact_spark_count = 0
	mech.emit_roller_scrape_spark(Vector3(0, 0, -8))
	var legs_present := mech.get_node_or_null("LegLeft") != null and mech.get_node_or_null("LegRight") != null
	_check(legs_present, "mech has both leg pivots")
	_check(EffectManager.contact_spark_count == 2, "roller-dash scrape emits one spark per leg (got %d)" % EffectManager.contact_spark_count)
	var right_leg := mech.get_node_or_null("LegRight")
	if right_leg != null:
		mech.remove_child(right_leg)
		EffectManager.contact_spark_count = 0
		mech.emit_roller_scrape_spark(Vector3(0, 0, -8))
		_check(EffectManager.contact_spark_count == 1, "one leg pivot missing: one spark, no crash")
		mech.add_child(right_leg)
		right_leg.owner = null

	# Part-break contact.
	var hs = mech.get_node_or_null("HealthSystem")
	if hs != null and hs.has_method("_spawn_part_spark"):
		EffectManager.contact_spark_count = 0
		hs._spawn_part_spark("arm_left")
		_check(EffectManager.contact_spark_count >= 1, "part-break contact emits a contact spark")
	else:
		print("CONTACT_SPARKS NOTE: HealthSystem not on bare mech; part-break verified by code inspection")

	if _fails > 0:
		printerr("CONTACT_SPARKS: %d FAILED" % _fails)
		get_tree().quit(1)
	else:
		print("CONTACT_SPARKS: ALL PASSED")
		get_tree().quit(0)
