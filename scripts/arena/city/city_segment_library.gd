class_name CitySegmentLibrary
extends RefCounted

## Loads every segment scene once and keeps its contents as plain data.

const DIR := "res://scenes/arena/city"
const CELL := 40.0

static var _all: Dictionary = {}


## segment_id -> {id, edges, zones, surface, is_height, parts: [{kind, xform, size, height_max, chance, style}]}
static func all() -> Dictionary:
	if not _all.is_empty():
		return _all
	# ResourceLoader lists the original names in exported builds too.
	for file in ResourceLoader.list_directory(DIR):
		if not file.ends_with(".tscn"):
			continue
		var root := (load(DIR + "/" + file) as PackedScene).instantiate() as CitySegment
		if root == null:
			push_error("CitySegmentLibrary: %s has no CitySegment root" % file)
			continue
		var parts: Array = []
		for child in root.get_children():
			if child is CityPart:
				var p := child as CityPart
				parts.append({"kind": p.kind, "xform": p.transform, "size": p.size,
					"height_max": p.height_max, "chance": p.chance, "style": p.style})
		_all[root.segment_id] = {"id": root.segment_id, "edges": root.edges, "zones": root.zones,
			"surface": root.surface, "is_height": root.is_height, "parts": parts}
		root.free()
	return _all


## Turns an edge mask clockwise by quarter turns (north becomes east).
static func rotate_mask(mask: int, quarter: int) -> int:
	var q := posmod(quarter, 4)
	return ((mask << q) | (mask >> (4 - q))) & 15


## Every [id, quarter] of a CityLayout.Zone whose road edges equal the mask once turned.
static func matches(mask: int, allow_height: bool, zone := 0) -> Array:
	var out: Array = []
	var ids := all().keys()
	ids.sort()
	for id in ids:
		var seg: Dictionary = all()[id]
		if (seg["is_height"] and not allow_height) or seg["zones"] & (1 << zone) == 0:
			continue
		for q in 4:
			if rotate_mask(seg["edges"], q) == mask:
				out.append([id, q])
	return out
