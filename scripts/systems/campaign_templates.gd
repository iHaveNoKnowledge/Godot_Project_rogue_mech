class_name CampaignTemplates
extends RefCounted

## ---------------------------------------------------------------------------
## SQUAD TEMPLATES — ADR 0006 data layer.
##
## A template is a saved mech design: a snapshot of the frames and armour parts
## built in the hangar. It is stored for the player (shared by all squads). It
## changes no mech in the field. Its HP is the sum of the HP of the frames and
## armour it actually has installed (the same rule as models).
##
## This file owns only the template records. Catalog lookups go through
## ArmorSystem (frame and armour entries); the hangar UI is separate work.
## ---------------------------------------------------------------------------

const ArmorSystem = preload("res://scripts/systems/armor_system.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")

## Records: {id, name, hp, snapshot: {frames: {...}, parts: {...}}}
static var _templates: Array = []
static var _next_id: int = 1
## The design being worked on in the hangar (a snapshot), kept between visits.
static var _draft: Dictionary = {}


static func reset() -> void:
	_templates.clear()
	_next_id = 1
	_draft = {}


static func get_draft() -> Dictionary:
	return _draft.duplicate(true)


static func set_draft(snapshot: Dictionary) -> void:
	_draft = snapshot.duplicate(true)


## HP of one design snapshot: the frames and armour it has installed.
static func hp_of_snapshot(snapshot: Dictionary) -> int:
	var total := 0
	var frames: Variant = snapshot.get("frames", {})
	if frames is Dictionary:
		for slot in frames:
			var f: Variant = frames[slot]
			if f is Dictionary and str((f as Dictionary).get("id", "")) != "":
				total += int(ArmorSystem.get_frame_catalog_entry(str(f["id"])).get("hp", 0))
	var parts: Variant = snapshot.get("parts", {})
	if parts is Dictionary:
		for slot in parts:
			var p: Variant = parts[slot]
			if p is Dictionary and str((p as Dictionary).get("db_id", "")) != "":
				total += int(ArmorSystem.get_armor_catalog_entry(str(p["db_id"])).get("hp", 0))
	return total


## Saves a design as a template. Refuses an empty name or a snapshot with no frames.
static func create(template_name: String, snapshot: Dictionary) -> Dictionary:
	var clean := template_name.strip_edges()
	if clean == "":
		return {"ok": false, "reason": "invalid_name"}
	var frames: Variant = snapshot.get("frames", {})
	if not (frames is Dictionary) or (frames as Dictionary).is_empty():
		return {"ok": false, "reason": "empty_design"}
	var hp := hp_of_snapshot(snapshot)
	var id := "template_%d" % _next_id
	_next_id += 1
	_templates.append({"id": id, "name": clean, "hp": hp, "snapshot": snapshot.duplicate(true)})
	return {"ok": true, "reason": "", "template_id": id, "hp": hp}


## The model line a template belongs to: the model its body stands for (a Thanatos body is THANATOS).
## Standard when the body is unknown.
static func line_model(template_id: String) -> String:
	var snap: Dictionary = get_template(template_id).get("snapshot", {})
	var frames: Variant = snap.get("frames", {})
	if frames is Dictionary:
		var body: Variant = (frames as Dictionary).get("body", {})
		if body is Dictionary:
			var m := CampaignResearch.model_for_frame_type(str((body as Dictionary).get("type", "")))
			if m != "":
				return m
	return "standard"


static func get_template(template_id: String) -> Dictionary:
	for t in _templates:
		if str((t as Dictionary).get("id", "")) == template_id:
			return (t as Dictionary).duplicate(true)
	return {}


static func list() -> Array:
	return _templates.duplicate(true)


static func remove(template_id: String) -> bool:
	for i in range(_templates.size()):
		if str((_templates[i] as Dictionary).get("id", "")) == template_id:
			_templates.remove_at(i)
			return true
	return false


static func serialize() -> Dictionary:
	return {"templates": _templates.duplicate(true), "next_id": _next_id, "draft": _draft.duplicate(true)}


static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary) or not ((data as Dictionary).get("templates") is Array):
		return
	for t in (data as Dictionary)["templates"]:
		if t is Dictionary and str((t as Dictionary).get("id", "")) != "":
			_templates.append((t as Dictionary).duplicate(true))
	_next_id = maxi(int((data as Dictionary).get("next_id", 1)), _templates.size() + 1)
	var draft: Variant = (data as Dictionary).get("draft", {})
	_draft = (draft as Dictionary).duplicate(true) if draft is Dictionary else {}
