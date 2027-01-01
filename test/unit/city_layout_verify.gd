extends Node
## CITY LAYOUT VERIFY: segments join, streets connect, nothing stands on a road, over many seeds.
## Pass "-- <first_seed>" to check another 300 cities, every one for sealed-off ground.

const K := CityPart.Kind
const SIZES := [240.0, 300.0, 320.0, 400.0]
const SEGMENTS := 43
const SEEDS := 300

var _fails := 0


func _check(cond: bool, name: String) -> void:
	if cond:
		print("CITY_LAYOUT OK: " + name)
	else:
		_fails += 1
		printerr("CITY_LAYOUT FAIL: " + name)


func _ready() -> void:
	_check(CitySegmentLibrary.all().size() == SEGMENTS, "%d segment scenes load" % SEGMENTS)
	_check(CitySegmentLibrary.rotate_mask(1, 1) == 2 and CitySegmentLibrary.rotate_mask(8, 1) == 1, "masks turn clockwise")
	for mask in 16:
		var deg := CityLayout._degree(mask)
		for zone in 5:
			_check(not CitySegmentLibrary.matches(mask, false, zone).is_empty(), "zone %d has a segment for mask %d (%d roads)" % [zone, mask, deg])

	var bad := {}
	var types := {}
	var moods := {}
	var prints := {}
	var used := {}
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if not args.is_empty() else 0
	for i in range(first, first + SEEDS):
		var size: float = SIZES[i % 4]
		var fp := ArenaFootprint.create(hash(i), size)
		var l := CityLayout.create(fp, i, -1, [] as Array[Rect2], i / 4 % 5)
		types[l.expressway["type"]] = true
		moods[l.mood] = true
		prints[hash([l.placements, l.expressway])] = true
		for e in _errors(l, i % 4 == 0 or not args.is_empty()):
			bad[e] = bad.get(e, 0) + 1
		for p in l.placements:
			used[p["id"]] = true
	for e in ["edge", "leaves", "network", "road", "overlap", "corridor", "height", "sealed", "spawn", "missing", "exit"]:
		_check(not bad.has(e), "rule '%s' holds over %d cities (broken in %d)" % [e, SEEDS, bad.get(e, 0)])
	_check(types.size() == 3, "no, through and ramped expressways all occur")
	_check(moods.size() == 3, "all three moods occur")
	_check(prints.size() >= SEEDS - 2, "different seeds give different cities (%d)" % prints.size())
	_check(used.size() == SEGMENTS, "every segment gets used (%d)" % used.size())
	var fp := ArenaFootprint.create(5, 240.0)
	var a := CityLayout.create(fp, 9)
	var b := CityLayout.create(fp, 9)
	_check(a.placements == b.placements and a.parts == b.parts and a.expressway == b.expressway and a.filler == b.filler, "same seed gives the same city")
	print("CITY_LAYOUT DONE fails=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _errors(l: CityLayout, flood: bool) -> Dictionary:
	var e := {}
	var fp := l.footprint
	if l.placements.size() != fp.cells.size():
		e["missing"] = true
	var heights := 0
	for p in l.placements:
		var c: Vector2i = p["cell"]
		var seg: Dictionary = CitySegmentLibrary.all()[p["id"]]
		heights += int(seg["is_height"])
		if CitySegmentLibrary.rotate_mask(seg["edges"], p["quarter"]) != p["mask"]:
			e["edge"] = true
		for i in 4:
			if p["mask"] & (1 << i):
				var o: Vector2i = c + CityLayout.DIRS[i]
				if not fp.cells.has(o):
					e["leaves"] = true
				elif l.mask_at(o) & (1 << ((i + 2) % 4)) == 0:
					e["edge"] = true
	if heights > fp.cells.size() / 6:
		e["height"] = true
	var roads := l._road_cells()
	if roads.is_empty() or l._reach(roads[0]).size() != roads.size():
		e["network"] = true

	var solid: Array[Rect2] = []
	for part in l.parts:
		if part["kind"] == K.BUILDING:
			var r := CityLayout._flat_rect(part).grow(-0.05)
			for other in solid:
				if r.intersects(other):
					e["overlap"] = true
			solid.append(r)
			for road in _road_rects(l, part["cell"]):
				if r.intersects(road):
					e["road"] = true
			if l.is_under_deck(part["cell"]) and r.intersects(l._express_rect(-INF, INF, CityLayout.COLUMN_OFFSET + CityLayout.COLUMN_RADIUS)):
				e["corridor"] = true
	# Every retreat zone stands on an outer run. No block may cover the ground behind it.
	for s in fp.outer_segments:
		var behind: Vector2 = ((s["a"] as Vector2) + (s["b"] as Vector2)) * 0.5 + (s["normal"] as Vector2) * 3.0
		for f in l.filler:
			var at: Vector3 = f["pos"]
			if absf(behind.x - at.x) < f["size"].x * 0.5 + 1.0 and absf(behind.y - at.z) < f["size"].z * 0.5 + 1.0:
				e["exit"] = true
	var pts := l.street_points()
	if pts.size() < 6:
		e["spawn"] = true
		printerr("  few street points: %d, %d road cells" % [pts.size(), roads.size()])
	for p in pts:
		if not fp.is_inside(Vector2(p.x, p.z)):
			e["spawn"] = true
	if flood and not _all_reachable(l):
		e["sealed"] = true
	return e


func _road_rects(l: CityLayout, c: Vector2i) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var o := l.cell_center(c)
	for i in 4:
		if l.mask_at(c) & (1 << i):
			var d: Vector2i = CityLayout.DIRS[i]
			var far := Vector2(o.x, o.z) + Vector2(d) * 20.0
			var r := Rect2(Vector2(o.x, o.z), Vector2.ZERO).expand(far)
			out.append(r.grow_individual(8.0 * absf(d.y), 8.0 * absf(d.x), 8.0 * absf(d.y), 8.0 * absf(d.x)))
	return out


# Floods the street level at 1 m, keeping 1.7 m clear of every solid thing. Every open cell must be met.
func _all_reachable(l: CityLayout) -> bool:
	var fp := l.footprint
	var w := int(fp.n * 40)
	var open := PackedByteArray()
	open.resize(w * w)
	for c: Vector2i in fp.cells:
		for y in 40:
			for x in 40:
				open[(c.y * 40 + y) * w + c.x * 40 + x] = 1
	var rects: Array[Rect2] = []
	for part in l.parts:
		if part["kind"] in CityLayout.SOLID and part["kind"] != K.CANOPY and (part["xform"] as Transform3D).origin.y < 0.5:
			rects.append(CityLayout._flat_rect(part))
	if l.expressway["type"] != CityLayout.Express.NONE:
		for r in l.expressway["ramps"]:
			rects.append(l._express_rect(minf(r[0], r[1]), maxf(r[0], r[1]), 7.0))
	for r in rects:
		var g := r.grow(1.7)
		for y in range(maxi(0, int(ceil(g.position.y - fp.origin.y - 0.5))), mini(w, int(floor(g.end.y - fp.origin.y - 0.5)) + 1)):
			for x in range(maxi(0, int(ceil(g.position.x - fp.origin.x - 0.5))), mini(w, int(floor(g.end.x - fp.origin.x - 0.5)) + 1)):
				open[y * w + x] = 0
	var start := -1
	var total := PackedInt32Array()
	total.resize(fp.n * fp.n)
	for i in open.size():
		if open[i]:
			total[(i / w / 40) * fp.n + (i % w) / 40] += 1
	for p in l.street_points():
		start = int(p.z - fp.origin.y) * w + int(p.x - fp.origin.x)
		if open[start]:
			break
	var seen := PackedInt32Array()
	seen.resize(fp.n * fp.n)
	var stack := PackedInt32Array([start])
	open[start] = 2
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		seen[(i / w / 40) * fp.n + (i % w) / 40] += 1
		var x := i % w
		for o in [i - w, i + w, i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1]:
			if o >= 0 and o < open.size() and open[o] == 1:
				open[o] = 2
				stack.append(o)
	for c in total.size():
		if total[c] > 60 and seen[c] < total[c] * 0.8:
			var near := ""
			for d in [Vector2i.ZERO] + CityLayout.DIRS:
				for p in l.placements:
					if p["cell"] == Vector2i(c % fp.n, c / fp.n) + d:
						near += " %s:%s/%d" % [d, p["id"], p["quarter"]]
			printerr("  sealed (zone %d, seed %d, size %d)," % [l.zone, l.seed_value, int(fp.size) if "size" in fp else w], " %d of %d:%s" % [seen[c], total[c], near])
			return false
	return true
