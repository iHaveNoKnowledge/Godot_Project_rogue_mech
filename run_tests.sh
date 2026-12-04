#!/bin/sh
set -e
if [ -n "${GODOT_EXE:-}" ]; then
	if [ ! -f "$GODOT_EXE" ]; then
		echo "GODOT_EXE does not point to a file: $GODOT_EXE" >&2
		exit 127
	fi
else
	GODOT_EXE="h:/hack/project/godot/Godot_v4.6.2-stable_win64.exe"
	if [ ! -f "$GODOT_EXE" ] && [ -f "D:/godot/Godot_v4.6.2-stable_win64_console.exe" ]; then
		GODOT_EXE="D:/godot/Godot_v4.6.2-stable_win64_console.exe"
	fi
	if [ ! -f "$GODOT_EXE" ]; then
		echo "No default Godot executable found; set GODOT_EXE to Godot 4.6.2." >&2
		exit 127
	fi
fi
"$GODOT_EXE" --headless "res://test/unit/contact_sparks_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/spark_budget_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/effect_manager_autoload_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/destructible_building_explosion_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/hand_weapon_visible_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/unified_ai_obstacle_jump_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/dynamic_encounter_director_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_cap_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_release_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_salvo_execution_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_cone_sweep_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_dual_trigger_contention_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/weapon_drop_side_effects_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/salvo_recoil_routing_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/melee_combat_pacing_and_telegraph_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_territory_geometry_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/harbor_combat_map_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_supply_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_player_force_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_player_force_action_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_player_force_assault_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_auto_battle_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_c5_territory_schema_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_c5_turf_combat_bridge_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_factory_enemy_profile_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_factory_loadout_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_factory_weapon_profile_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_factory_base_stats_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_load_rules_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/repair_sell_price_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/ps2_snap_shader_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/cockpit_dark_metal_matte_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/atmosphere_grade_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/training_room_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/training_room_valkren_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/aim_authority_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/attack_clip_playback_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/sword_attack_baked_route_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/sword_left_hand_mirror_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/skinned_standard_frame_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/per_section_skinned_frame_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/armor_frame_fit_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/skinned_armor_follow_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/hangar_skinned_frame_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/af_sword_melee_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_facing_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkren_part_items_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkren_assembly_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkren_loadout_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkren_mass_production_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/hangar_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkren_spawner_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_yaw_apply_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_facing_strafe_stability_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_camera_framing_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_socket_single_source_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_facing_single_writer_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_decoupled_gate_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkyrion_frame_type_verify.tscn"
