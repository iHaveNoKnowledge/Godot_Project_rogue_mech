class_name CampaignDealer
extends RefCounted

## ---------------------------------------------------------------------------
## ARMS DEALER (ADR 0006: parts can be bought from a dealer that appears on the map).
##
## A dealer appears at random on a block (balance: dealer_appear_chance per campaign
## day, while none is out) and stays for dealer_stay_turns days. The convoy must go to
## the block to trade. One part per visit: a purchase ends the visit, and the dealer
## leaves, so the player has to find it again for more.
##
## A bought part is carried by the convoy to a held base, where it is delivered:
##   - install: the part is ready at once; at most dealer_install_per_turn of these per
##     campaign turn (the rest must be researched).
##   - research: the part is in production for dealer_research_turns days, nobody can use
##     it meanwhile, and it costs data cores equal to its tier (the line step it equals).
##
## Stock: armour (the armour catalog) and weapons (resources/mech/stock). Frames, backpacks
## and modules are not sold yet: the hangar has no frame inventory or module fitting for them.
##
## Single owner of the dealer and its cargo. Credits and data cores are spent here through
## the currency manager; action points through CampaignPilotPoints.run_order.
## ---------------------------------------------------------------------------

const WEAPON_STOCK_DIR := "res://resources/mech/stock"

static var _dealer: Dictionary = {}
static var _cargo: Array = []
static var _installed_this_turn := {}
static var _rng := RandomNumberGenerator.new()
static var _rng_seeded := false


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


static func clear() -> void:
	_dealer = {}
	_cargo = []
	_installed_this_turn = {}
	_rng_seeded = false


## Seeds the appearance roll (tests). Without it the RNG is randomised once per run.
static func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value
	_rng_seeded = true


static func _roll() -> float:
	if not _rng_seeded:
		_rng.randomize()
		_rng_seeded = true
	return _rng.randf()


static func get_dealer() -> Dictionary:
	return _dealer.duplicate(true)


static func get_cargo() -> Array:
	return _cargo.duplicate(true)


## The dealer's node, or "" when none is out.
static func dealer_node() -> String:
	return str(_dealer.get("node_id", ""))


## The offer at a node, or {} when there is no dealer there.
static func offer_at(node_id: String) -> Dictionary:
	if _dealer.is_empty() or str(_dealer.get("node_id", "")) != node_id:
		return {}
	return (_dealer.get("offer", {}) as Dictionary).duplicate(true)


## One day of the dealer's life. A dealer that has stayed its days leaves; with none out, a
## dealer may appear on a block that is not the player's home base.
static func process_turn(turn: int) -> Dictionary:
	var left := {}
	var appeared := {}
	advance_research()
	if not _dealer.is_empty():
		_dealer["turns_left"] = int(_dealer.get("turns_left", 0)) - 1
		if int(_dealer["turns_left"]) <= 0:
			left = {"node_id": str(_dealer.get("node_id", ""))}
			_dealer = {}
	# A dealer that leaves today is not replaced until the next day.
	if _dealer.is_empty() and left.is_empty() and _roll() < clampf(_balance().dealer_appear_chance, 0.0, 1.0):
		var node := _pick_node()
		if node != "":
			_dealer = {"node_id": node, "turns_left": maxi(_balance().dealer_stay_turns, 1), "offer": _make_offer(), "visit_turn": turn}
			appeared = {"node_id": node, "offer": offer_at(node)}
	_installed_this_turn = {}
	return {"appeared": appeared, "left": left}


## A player's convoy arrives: delivers what it carries if the node is a held base.
static func on_convoy_arrival(node_id: String) -> Dictionary:
	return deliver_at(node_id)


## Delivers the cargo at a held base node: install parts go to the inventory, research parts
## go on once their production is finished. Returns the parts delivered.
static func deliver_at(node_id: String) -> Dictionary:
	if not _is_player_base_node(node_id):
		return {"delivered": []}
	var delivered: Array = []
	var keep: Array = []
	for c in _cargo:
		var item: Dictionary = c
		if str(item.get("mode", "")) == "research" and int(item.get("turns_left", 0)) > 0:
			keep.append(item)
			continue
		_add_to_inventory(item)
		delivered.append({"kind": str(item.get("kind", "")), "name": str(item.get("name", ""))})
	_cargo = keep
	return {"delivered": delivered}


## Advances research in cargo by one day (called on each day boundary by process_turn).
static func advance_research() -> void:
	for c in _cargo:
		var item: Dictionary = c
		if str(item.get("mode", "")) == "research" and int(item.get("turns_left", 0)) > 0:
			item["turns_left"] = int(item["turns_left"]) - 1


## Buys the offer at the convoy's node. `mode` is "install" or "research". One part per visit:
## the dealer leaves once the part is bought. Atomic: nothing changes unless the buy succeeds.
static func buy(node_id: String, mode: String) -> Dictionary:
	var offer := offer_at(node_id)
	if offer.is_empty():
		return {"ok": false, "reason": "no_dealer_here"}
	if str(CampaignPlayerMovement.get_current_node_id()) != node_id:
		return {"ok": false, "reason": "convoy_not_here"}
	if mode != "install" and mode != "research":
		return {"ok": false, "reason": "unknown_mode"}
	if mode == "install" and int(_installed_this_turn.get("count", 0)) >= maxi(_balance().dealer_install_per_turn, 0):
		return {"ok": false, "reason": "install_limit"}
	var price := int(offer.get("price", 0))
	var cores := int(offer.get("cores", 0)) if mode == "research" else 0
	if GlobalData.currency.credits < price:
		return {"ok": false, "reason": "insufficient_credits", "cost": price}
	if cores > 0 and GlobalData.currency.data_cores < cores:
		return {"ok": false, "reason": "insufficient_data_cores", "cost": cores}
	var receipt := CampaignPilotPoints.run_order("buy_part", Callable(CampaignDealer, "_pay_and_stock").bind(offer, mode, price, cores))
	if bool(receipt.get("ok", false)):
		_dealer = {}
	return receipt


## The paid step of buy(): spends, makes the part, and files it in the cargo.
static func _pay_and_stock(offer: Dictionary, mode: String, price: int, cores: int) -> Dictionary:
	if not GlobalData.currency.try_spend_credits(price):
		return {"ok": false, "reason": "insufficient_credits", "cost": price}
	if cores > 0 and not GlobalData.currency.try_spend_data_cores(cores):
		GlobalData.currency.gain_credits(price)
		return {"ok": false, "reason": "insufficient_data_cores", "cost": cores}
	var item := _make_item(offer)
	if item.is_empty():
		GlobalData.currency.gain_credits(price)
		if cores > 0:
			GlobalData.currency.gain_data_cores(cores)
		return {"ok": false, "reason": "item_unavailable"}
	item["mode"] = mode
	item["turns_left"] = maxi(_balance().dealer_research_turns, 0) if mode == "research" else 0
	_cargo.append(item)
	if mode == "install":
		_installed_this_turn["count"] = int(_installed_this_turn.get("count", 0)) + 1
	return {"ok": true, "reason": "bought", "name": str(item.get("name", "")), "mode": mode, "cost": price, "cores": cores}


static func _make_offer() -> Dictionary:
	var kinds := ["armour", "weapon"]
	var kind: String = kinds[_rng.randi_range(0, kinds.size() - 1)]
	var pool := _catalog_for(kind)
	var part_id := ""
	var label := ""
	if not pool.is_empty():
		var pick: Dictionary = pool[_rng.randi_range(0, pool.size() - 1)]
		part_id = str(pick.get("id", ""))
		label = str(pick.get("name", part_id))
	return {"kind": kind, "part_id": part_id, "name": label, "price": maxi(_balance().dealer_price, 0), "cores": 1}


static func _catalog_for(kind: String) -> Array:
	var out: Array = []
	if kind == "armour":
		for slot in GlobalData.armor_catalog:
			for e in GlobalData.armor_catalog[slot]:
				out.append({"id": str((e as Dictionary).get("id", "")), "name": str((e as Dictionary).get("name", ""))})
	elif kind == "weapon":
		var dir := DirAccess.open(WEAPON_STOCK_DIR)
		if dir != null:
			dir.list_dir_begin()
			var f := dir.get_next()
			while f != "":
				if f.begins_with("weapon_") and f.ends_with(".tres"):
					out.append({"id": WEAPON_STOCK_DIR + "/" + f, "name": f.get_basename().trim_prefix("weapon_").replace("_", " ").capitalize()})
				f = dir.get_next()
			dir.list_dir_end()
	return out


## The part as an inventory item (not yet in any inventory).
static func _make_item(offer: Dictionary) -> Dictionary:
	var kind: String = str(offer.get("kind", ""))
	if kind == "armour":
		var inst := ArmorSystem.make_armor_instance_from_catalog(str(offer.get("part_id", "")))
		if inst.is_empty():
			return {}
		# make_armor_instance_from_catalog files the piece in the armour inventory; the dealer
		# holds it in its cargo until delivery instead.
		GlobalData.weapons.armor_inventory.erase(inst)
		return {"kind": "armour", "name": str(offer.get("name", "")), "item": inst}
	if kind == "weapon":
		var path := str(offer.get("part_id", ""))
		if path == "" or not ResourceLoader.exists(path):
			return {}
		return {"kind": "weapon", "name": str(offer.get("name", "")), "item": {
			"uid": GlobalData._new_uid("w"), "path": path, "name": str(offer.get("name", "")),
			"durability": 1.0, "upgrade_level": 1}}
	return {}


static func _add_to_inventory(item: Dictionary) -> void:
	var kind: String = str(item.get("kind", ""))
	var part: Dictionary = item.get("item", {})
	if kind == "armour":
		GlobalData.weapons.armor_inventory.append(part)
	elif kind == "weapon":
		GlobalData.weapons.weapon_inventory.append(part)


## A block for the dealer: not the convoy's block and not a block with a player base.
static func _pick_node() -> String:
	var candidates: Array = []
	var here := str(CampaignPlayerMovement.get_current_node_id())
	for nd in CampaignNodeRegistry.get_nodes():
		var n := str((nd as Dictionary).get("id", ""))
		if n == "" or n == here or _is_player_base_node(n):
			continue
		candidates.append(n)
	if candidates.is_empty():
		return ""
	return str(candidates[_rng.randi_range(0, candidates.size() - 1)])


static func _is_player_base_node(node_id: String) -> bool:
	var player := FactionSystem.get_player_faction()
	for b in CampaignBase.get_bases():
		var bd: Dictionary = b
		if str(bd.get("node_id", "")) == node_id and str(bd.get("controller", "")) == player \
				and int(bd.get("state", CampaignBase.BaseState.DESTROYED)) != CampaignBase.BaseState.DESTROYED:
			return true
	return false


static func serialize() -> Dictionary:
	return {"dealer": _dealer.duplicate(true), "cargo": _cargo.duplicate(true)}


static func deserialize(data: Variant) -> void:
	clear()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	if d.get("dealer") is Dictionary:
		_dealer = (d["dealer"] as Dictionary).duplicate(true)
	if d.get("cargo") is Array:
		for c in d["cargo"]:
			if c is Dictionary:
				_cargo.append((c as Dictionary).duplicate(true))
