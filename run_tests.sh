#!/bin/sh
set -e

# Several suites save the player's run (user://savegame.json). Keep the player's file as it was:
# copy it before the run, and put it back when the run ends (C5-20). If there was no file, remove
# the one the suites created.
if [ -n "${APPDATA:-}" ]; then
	SAVE_DIR="$(cygpath -u "$APPDATA" 2>/dev/null || echo "$APPDATA")/Godot/app_userdata"
else
	SAVE_DIR="${HOME:-/tmp}/.local/share/godot/app_userdata"
fi
PROJECT_NAME="$(sed -n 's/^config\/name="\(.*\)"$/\1/p' project.godot | head -1)"
SAVE_FILE="$SAVE_DIR/$PROJECT_NAME/savegame.json"
if [ -f "$SAVE_FILE" ]; then
	SAVE_COPY="$(mktemp)"
	cp -p "$SAVE_FILE" "$SAVE_COPY"
	trap 'cp -p "$SAVE_COPY" "$SAVE_FILE"; rm -f "$SAVE_COPY"' EXIT
else
	trap 'rm -f "$SAVE_FILE"' EXIT
fi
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
"$GODOT_EXE" --headless "res://test/unit/unified_ai_obstacle_jump_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/dynamic_encounter_director_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_cap_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_capsule_fits_mesh_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_release_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_salvo_execution_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_lock_cone_sweep_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/missile_dual_trigger_contention_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/weapon_drop_side_effects_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/weapon_equip_badge_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/ally_loadout_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/weapon_drop_and_fist_select_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/arm_destruction_weapon_drop_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/phase_2e_25_runtime_combat_execution_boundary_verify.tscn"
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
"$GODOT_EXE" --headless "res://test/unit/campaign_map_readability_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_pilot_points_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_hiring_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_squad_phase_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_pilot_pool_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_pilot_crew_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_pilot_round_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_research_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_research_panel_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_model_choice_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_model_stats_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_hangar_base_rule_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_templates_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/template_design_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/template_preset_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/template_armour_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_template_choice_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_template_combat_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_auto_resolve_pilots_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_pilot_award_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_model_lines_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_data_core_points_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_squad_pilots_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_dealer_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_ai_routes_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_module_transplant_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/module_single_store_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/campaign_mech_stats_verify.tscn"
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
"$GODOT_EXE" --headless "res://test/unit/aim_authority_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/attack_clip_playback_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_facing_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_yaw_apply_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_socket_single_source_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/mech_facing_single_writer_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/legs_decoupled_gate_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/valkyrion_frame_type_verify.tscn"
"$GODOT_EXE" --headless "res://test/unit/wanzer_armor_sets_verify.tscn"
