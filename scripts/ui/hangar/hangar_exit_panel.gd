class_name HangarExitPanel
extends RefCounted
const TemplateDesign = preload("res://scripts/systems/template_design.gd")
# Owns the hangar's exit flow:
#   * close() — persist any edits, pass through the combat-readiness check,
#               then hide the hangar, unpause, save the run and return to the
#               board (or fall back to the intermission state).
#
# The engine-level pause-key handler stays on the controller (`_input`), which
# simply delegates here. All nodes are reached through `controller.`.

var controller  # hangar_controller.gd


# Persist any edits made on the customize page to the berth being edited,
# then restore the ACTIVE mech (the one the player actually pilots) back into
# the working set so combat loads the right machine.
func close() -> void:
	# ADR 0006: leaving the hangar must first return the live working set to the fielded mech.
	if TemplateDesign.is_open():
		TemplateDesign.close_design()
	if controller.get("is_realtime_war_mode"):
		controller.persist_panel.persist_edits()
		controller.readiness_panel.check(func():
			if controller.has_method("close_realtime_hangar"):
				controller.close_realtime_hangar()
		)
		return

	# Drop any in-progress frame assembly first (reverts loadout leaks back onto
	# the pre-flow berths) so its edits never persist as normal customize edits.
	if controller.roster_panel_ui:
		controller.roster_panel_ui.close_pending_register()
	controller.persist_panel.persist_edits()
	controller.readiness_panel.check(func():
		controller.visible = false
		controller.get_tree().paused = false
		# Return to board: use VISIBLE so the player can click board tiles.
		# (Combat entry sets CAPTURED through its own path; don't set it here.)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GlobalData.save_run()
		if GameManager and GameManager.has_method("return_to_board"):
			GameManager.return_to_board()
		else:
			EventBus.game_state_changed.emit("HANGAR", "INTERMISSION")
	)
