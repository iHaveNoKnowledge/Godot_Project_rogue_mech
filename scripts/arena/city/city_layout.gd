class_name CityLayout
extends RefCounted

## Decides what a downtown battlefield looks like: which segment fills each footprint cell, where
## the expressway runs, and every part's final place. Seeded and free of nodes, so the same battle
## always gets the same city and the rules can be tested over many seeds.

enum Express { NONE, THROUGH, RAMPED }
## Parts of the city. Each has its own segments; the order matches CitySegment.zones.
enum Zone { DOWNTOWN, INDUSTRIAL, PARK, VILLAGE, MEADOW }
enum Mood { EVACUATED, RUINED, NIGHT }

const CELL := 40.0
const ROAD_HALF := 8.0
const LOT_START := 11.0
const DECK_TOP := 10.0
const DECK_THICK := 1.0
const DECK_HALF := 7.0
const RAMP_INSET := 10.0
const RAMP_LENGTH := 40.0
const COLUMN_OFFSET := 9.5
const COLUMN_RADIUS := 0.8
## How far a through deck runs past the grid as scenery, in cells.
const SCENERY_CELLS := 5
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const SOLID := [CityPart.Kind.BUILDING, CityPart.Kind.PLATFORM, CityPart.Kind.RAMP,
	CityPart.Kind.CAR, CityPart.Kind.CONTAINER, CityPart.Kind.BARRIER, CityPart.Kind.CANOPY]

var footprint: ArenaFootprint
var seed_value := 0
var mood := Mood.EVACUATED
## {cell, id, quarter, mask, seed}
var placements: Array[Dictionary] = []
## {kind, xform, size, seed, cell}
var parts: Array[Dictionary] = []
## {type, axis, line, center, spans: [[from, to]], scenery: [[from, to]], ramps: [[foot, top]], from, to}
## Along-axis values are world metres. axis 0 runs along X, axis 1 along Z.
var expressway: Dictionary = {"type": Express.NONE}
## Solid blocks that close the holes in the footprint: {pos, size, seed}
var filler: Array[Dictionary] = []

var zone: Zone = Zone.DOWNTOWN

## Areas kept free of anything solid, for battles that bring their own structures.
var keep_clear: Array[Rect2] = []

var _roads: Dictionary = {}
var _rng := RandomNumberGenerator.new()


static func create(fp: ArenaFootprint, seed: int, forced_mood := -1, clear: Array[Rect2] = [], in_zone := Zone.DOWNTOWN) -> CityLayout:
	var l := CityLayout.new()
	l.footprint = fp
	l.seed_value = seed
	l.keep_clear = clear
	l.zone = in_zone
	l._rng.seed = hash([seed, "city"])
	l._choose_mood(forced_mood)
	l._choose_expressway()
	l._build_roads()
	l._choose_segments()
	l._resolve_parts()
	l._fill_holes()
	return l


func cell_center(c: Vector2i) -> Vector3:
	var p := footprint.origin + (Vector2(c) + Vector2(0.5, 0.5)) * CELL
	return Vector3(p.x, 0.0, p.y)


func mask_at(c: Vector2i) -> int:
	return int(_roads.get(c, 0))


func is_under_deck(c: Vector2i) -> bool:
	if expressway["type"] == Express.NONE:
		return false
	return (c.y if expressway["axis"] == 0 else c.x) == expressway["line"]


## World position of a point given along and across the expressway.
func express_point(along: float, across: float, y := 0.0) -> Vector3:
	var c: float = expressway["center"] + across
	return Vector3(along, y, c) if expressway["axis"] == 0 else Vector3(c, y, along)


## Open places on the street where a mech can stand, never under a deck.
func street_points() -> PackedVector3Array:
	var out := _street_points([7.0, 15.0], 3.0)
	# A small, crowded street net: accept tighter places rather than having too few.
	if out.size() < 12:
		out = _street_points([5.0, 8.0, 11.0, 14.0, 17.0], 1.8)
	# Hardly any road at all: use open ground between the blocks too.
	if out.size() < 12:
		for pl in placements:
			if is_under_deck(pl["cell"]) or CitySegmentLibrary.all()[pl["id"]]["is_height"]:
				continue
			for x in [-17.0, 0.0, 17.0]:
				for z in [-17.0, 0.0, 17.0]:
					var p := cell_center(pl["cell"]) + Vector3(x, 0, z)
					if not out.has(p) and is_clear(p, 1.8):
						out.append(p)
	return out


func _street_points(distances: Array, margin: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for pl in placements:
		var c: Vector2i = pl["cell"]
		if pl["mask"] == 0 or is_under_deck(c):
			continue
		for i in 4:
			if pl["mask"] & (1 << i) == 0:
				continue
			var d := Vector3(DIRS[i].x, 0, DIRS[i].y)
			var side := Vector3(-d.z, 0, d.x) * 4.0
			for far in distances:
				for p in [cell_center(c) + d * far + side, cell_center(c) + d * far - side]:
					if is_clear(p, margin):
						out.append(p)
	return out


func is_clear(p: Vector3, margin: float) -> bool:
	for part in parts:
		if part["kind"] in SOLID and _inside(part, p, margin):
			return false
	return true


static func _inside(part: Dictionary, p: Vector3, margin: float) -> bool:
	var local: Vector3 = (part["xform"] as Transform3D).affine_inverse() * p
	var s: Vector3 = part["size"]
	return absf(local.x) < s.x * 0.5 + margin and absf(local.z) < s.z * 0.5 + margin


func _choose_mood(forced: int) -> void:
	var roll := _rng.randf()
	mood = Mood.EVACUATED if roll < 0.4 else (Mood.RUINED if roll < 0.7 else Mood.NIGHT)
	if forced >= 0:
		mood = forced as Mood


# --- Expressway ---------------------------------------------------------------------------------

func _choose_expressway() -> void:
	var roll := _rng.randf()
	if roll > 0.85 or not keep_clear.is_empty() or zone >= Zone.VILLAGE:
		return
	var n := footprint.n
	var runs: Array = []
	var fullest: Array = []
	var best := 0
	for axis in 2:
		for line in n:
			var count := 0
			var run := 0
			for i in n + 1:
				if i < n and footprint.cells.has(_line_cell(axis, line, i)):
					run += 1
					count += 1
				else:
					if run >= 4:
						runs.append([axis, line, i - run, run])
					run = 0
			if count > best:
				best = count
				fullest = []
			if count == best:
				fullest.append([axis, line])
	# Nobody builds a slip road into a park.
	if roll < 0.42 and not runs.is_empty() and zone != Zone.PARK:
		_lay_ramped(runs[_rng.randi() % runs.size()])
	else:
		_lay_through(fullest[_rng.randi() % fullest.size()])


static func _line_cell(axis: int, line: int, i: int) -> Vector2i:
	return Vector2i(i, line) if axis == 0 else Vector2i(line, i)


func _begin_expressway(type: Express, axis: int, line: int) -> void:
	var o := footprint.origin
	expressway = {"type": type, "axis": axis, "line": line,
		"center": (o.y if axis == 0 else o.x) + (line + 0.5) * CELL,
		"spans": [], "scenery": [], "ramps": [], "from": 0.0, "to": 0.0}


func _lay_ramped(run: Array) -> void:
	_begin_expressway(Express.RAMPED, run[0], run[1])
	var start: float = (footprint.origin.x if run[0] == 0 else footprint.origin.y) + run[2] * CELL
	var end: float = start + run[3] * CELL
	var a := start + RAMP_INSET + RAMP_LENGTH
	var b := end - RAMP_INSET - RAMP_LENGTH
	expressway["ramps"] = [[start + RAMP_INSET, a], [end - RAMP_INSET, b]]
	var count := maxi(2, int(round((b - a) / CELL)))
	for i in count:
		expressway["spans"].append([lerpf(a, b, float(i) / count), lerpf(a, b, float(i + 1) / count)])
	expressway["from"] = a
	expressway["to"] = b


func _lay_through(row: Array) -> void:
	_begin_expressway(Express.THROUGH, row[0], row[1])
	var o: float = footprint.origin.x if row[0] == 0 else footprint.origin.y
	var first := footprint.n
	var last := -1
	for i in footprint.n:
		if footprint.cells.has(_line_cell(row[0], row[1], i)):
			first = mini(first, i)
			last = maxi(last, i)
	for i in range(-SCENERY_CELLS, footprint.n + SCENERY_CELLS):
		var inside := footprint.cells.has(_line_cell(row[0], row[1], i))
		expressway["spans" if inside else "scenery"].append([o + i * CELL, o + (i + 1) * CELL])
	expressway["from"] = o + first * CELL
	expressway["to"] = o + (last + 1) * CELL


# --- Roads --------------------------------------------------------------------------------------

func _has(c: Vector2i) -> bool:
	return footprint.cells.has(c)


func _link(c: Vector2i, dir: int, on := true) -> void:
	var o: Vector2i = c + DIRS[dir]
	if on:
		_roads[c] = mask_at(c) | (1 << dir)
		_roads[o] = mask_at(o) | (1 << ((dir + 2) % 4))
	else:
		_roads[c] = mask_at(c) & ~(1 << dir)
		_roads[o] = mask_at(o) & ~(1 << ((dir + 2) % 4))


static func _degree(mask: int) -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1) + ((mask >> 3) & 1)


func _pick_lines(fixed: int) -> Array:
	var n := footprint.n
	var first := fixed if fixed >= 0 else _rng.randi_range(0, 1) + n / 2 - 1
	var out := [first]
	for way in [-1, 1]:
		var at: int = first
		while true:
			at += way * (3 if _rng.randf() < 0.25 else 2)
			if at < 0 or at >= n:
				break
			out.append(at)
	return out


func _build_roads() -> void:
	var express: bool = expressway["type"] != Express.NONE
	var rows := _pick_lines(expressway["line"] if express and expressway["axis"] == 0 else -1)
	var cols := _pick_lines(expressway["line"] if express and expressway["axis"] == 1 else -1)
	for r in rows:
		for x in footprint.n:
			if _has(Vector2i(x, r)) and _has(Vector2i(x + 1, r)):
				_link(Vector2i(x, r), 1)
	for c in cols:
		for y in footprint.n:
			if _has(Vector2i(c, y)) and _has(Vector2i(c, y + 1)):
				_link(Vector2i(c, y), 2)
	_join_networks()
	_trim_dead_ends()
	_drop_some_links()


func _road_cells() -> Array:
	var out: Array = []
	for c in _roads:
		if mask_at(c) != 0:
			out.append(c)
	out.sort()
	return out


func _reach(start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for i in 4:
			var o: Vector2i = c + DIRS[i]
			if mask_at(c) & (1 << i) and not seen.has(o):
				seen[o] = true
				queue.append(o)
	return seen


# Joins separate pieces of road with the shortest way through the footprint.
func _join_networks() -> void:
	for guard in 64:
		var cells := _road_cells()
		if cells.is_empty():
			return
		var seen := _reach(cells[0])
		if seen.size() == cells.size():
			return
		var came := {}
		var queue: Array = []
		for c in seen:
			came[c] = -1
			queue.append(c)
		var found := Vector2i(-99, -99)
		while not queue.is_empty() and found.x == -99:
			var c: Vector2i = queue.pop_front()
			for i in 4:
				var o: Vector2i = c + DIRS[i]
				if not _has(o) or came.has(o):
					continue
				came[o] = i
				if mask_at(o) != 0:
					found = o
					break
				queue.append(o)
		if found.x == -99:
			return
		while came[found] != -1:
			var back: int = (came[found] + 2) % 4
			var prev: Vector2i = found + DIRS[back]
			_link(found, back)
			found = prev


# Short stubs read as mistakes, so most dead ends give their cell back to a city block.
func _trim_dead_ends() -> void:
	for c in _road_cells():
		if _degree(mask_at(c)) == 1 and not is_under_deck(c) and _rng.randf() < 0.65:
			for i in 4:
				if mask_at(c) & (1 << i):
					_link(c, i, false)


# Taking away a few links turns some crossroads into T-junctions and corners.
func _drop_some_links() -> void:
	for c in _road_cells():
		for i in [1, 2]:
			if mask_at(c) & (1 << i) == 0 or _rng.randf() > 0.22:
				continue
			var o: Vector2i = c + DIRS[i]
			if (is_under_deck(c) and is_under_deck(o)) or _degree(mask_at(c)) < 3 or _degree(mask_at(o)) < 3:
				continue
			_link(c, i, false)
			if not _reach(c).has(o):
				_link(c, i)


# --- Segments -----------------------------------------------------------------------------------

func _choose_segments() -> void:
	var cells := footprint.cells.keys()
	cells.sort()
	var height_left := cells.size() / 6
	var chosen := {}
	for c in cells:
		var mask := mask_at(c)
		# In a corner of the field, one row of buildings next door could wall raised ground off.
		var sides := DIRS.filter(func(d): return footprint.cells.has(c + d)).size()
		var options := CitySegmentLibrary.matches(mask, height_left > 0 and not is_under_deck(c) and sides >= 3, zone)
		var near := [chosen.get(c + DIRS[0], &""), chosen.get(c + DIRS[3], &"")]
		var fresh := options.filter(func(o): return not near.has(o[0]))
		if not fresh.is_empty():
			options = fresh
		var ids := {}
		for o in options:
			ids[o[0]] = true
		var id: StringName = ids.keys()[_rng.randi() % ids.size()]
		var turns := options.filter(func(o): return o[0] == id)
		chosen[c] = id
		if CitySegmentLibrary.all()[id]["is_height"]:
			height_left -= 1
		placements.append({"cell": c, "id": id, "quarter": turns[_rng.randi() % turns.size()][1],
			"mask": mask, "seed": _rng.randi()})


func _resolve_parts() -> void:
	for pl in placements:
		var rng := RandomNumberGenerator.new()
		rng.seed = pl["seed"]
		var base := Transform3D(Basis(Vector3.UP, -pl["quarter"] * PI / 2.0), cell_center(pl["cell"]))
		for p in CitySegmentLibrary.all()[pl["id"]]["parts"]:
			var roll := rng.randf()
			var part_seed := rng.randi()
			var size: Vector3 = p["size"]
			if p["height_max"] > size.y:
				# Whole floors, so window rows end cleanly at the roof.
				size.y = snappedf(rng.randf_range(size.y, p["height_max"]), 4.0)
			var part := {"kind": p["kind"], "xform": base * (p["xform"] as Transform3D), "size": size,
				"seed": part_seed, "cell": pl["cell"], "style": p["style"]}
			if roll <= p["chance"] and not _blocked_by_expressway(part) and not _in_clear_area(part):
				parts.append(part)


func _in_clear_area(part: Dictionary) -> bool:
	return keep_clear.any(func(r: Rect2): return r.intersects(_flat_rect(part)))


func _blocked_by_expressway(part: Dictionary) -> bool:
	if expressway["type"] == Express.NONE or not is_under_deck(part["cell"]):
		return false
	var box := _flat_rect(part)
	var tall: bool = part["kind"] in [CityPart.Kind.BUILDING, CityPart.Kind.CANOPY]
	if tall and box.intersects(_express_rect(-INF, INF, LOT_START - 0.1)):
		return true
	for r in expressway["ramps"]:
		if box.intersects(_express_rect(minf(r[0], r[1]) - 4.0, maxf(r[0], r[1]), DECK_HALF + 1.0)):
			return true
		# The whole cell where a ramp starts stays open, as streets on both sides of it.
		if tall and box.intersects(_express_rect(minf(r[0], r[1]) - RAMP_INSET, maxf(r[0], r[1]), 20.0)):
			return true
	for x in column_lines():
		for side in [-1.0, 1.0]:
			var p := express_point(x, COLUMN_OFFSET * side)
			if box.grow(COLUMN_RADIUS + 0.3).has_point(Vector2(p.x, p.z)):
				return true
	return false


## Along-axis places where a pair of columns stands: both ends of every span.
func column_lines() -> Array:
	var out := {}
	if expressway["type"] != Express.NONE:
		for s in expressway["spans"] + expressway["scenery"]:
			out[s[0]] = true
			out[s[1]] = true
	return out.keys()


func _express_rect(from: float, to: float, half: float) -> Rect2:
	from = maxf(from, -2000.0)
	to = minf(to, 2000.0)
	var c: float = expressway["center"]
	if expressway["axis"] == 0:
		return Rect2(from, c - half, to - from, half * 2.0)
	return Rect2(c - half, from, half * 2.0, to - from)


static func _flat_rect(part: Dictionary) -> Rect2:
	var x: Transform3D = part["xform"]
	var s: Vector3 = part["size"]
	var ex := x.basis.x.abs() * s.x * 0.5 + x.basis.z.abs() * s.z * 0.5
	return Rect2(x.origin.x - ex.x, x.origin.z - ex.z, ex.x * 2.0, ex.z * 2.0)


# Holes inside the battlefield's outer frame become solid city blocks, not dark empty floor.
func _fill_holes() -> void:
	var lo := Vector2i(footprint.n, footprint.n)
	var hi := Vector2i(-1, -1)
	for c: Vector2i in footprint.cells:
		lo = lo.min(c)
		hi = hi.max(c)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var c := Vector2i(x, y)
			if _has(c):
				continue
			for half in [-1.0, 1.0]:
				var h := snappedf(_rng.randf_range(16.0, 44.0), 4.0)
				if zone == Zone.INDUSTRIAL:
					h = clampf(h * 0.4, 8.0, 16.0)
				elif zone >= Zone.VILLAGE:
					h = 8.0
				if is_under_deck(c):
					h = 4.0
				var block := Rect2(cell_center(c).x + half * 9.6 - 9.4, cell_center(c).z - 19.0, 18.8, 38.0)
				if keep_clear.any(func(r: Rect2): return r.intersects(block)):
					continue
				filler.append({"pos": cell_center(c) + Vector3(half * 9.6, 0, 0),
					"size": Vector3(18.8, h, 38.0), "seed": _rng.randi()})
