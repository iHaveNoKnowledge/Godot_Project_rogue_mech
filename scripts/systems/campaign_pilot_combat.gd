class_name CampaignPilotCombat
extends RefCounted

## ---------------------------------------------------------------------------
## PILOT ROUND SIMULATION — ADR 0005 step 4. Pure: no state, no autoloads.
##
## attackers: Array of {"id": String, "mech": int, "hp": int} — one entry per pilot.
## defender_hp: Array of int — one entry per defender (its HP).
##
## A volley: every living attacker fires once at a random living defender; then
## every living defender fires once at a random living attacker. A shot hits the
## attacker's mech first; the overflow goes to the pilot. A defender at 0 HP is
## removed. A pilot at 0 HP dies (reported, removed).
## Returns {attackers (survivors), defenders (HP left), attacker_deaths (ids),
## defender_deaths (count)}.
## ---------------------------------------------------------------------------


static func run_round(attackers: Array, defender_hp: Array, volleys: int, shot_damage: int, rng: RandomNumberGenerator) -> Dictionary:
	var att: Array = []
	for a in attackers:
		att.append((a as Dictionary).duplicate(true))
	var dfn: Array = defender_hp.duplicate()
	var deaths: Array = []
	var defender_deaths := 0
	var dmg := maxi(shot_damage, 0)
	for _v in range(maxi(volleys, 0)):
		# Attackers fire at random living defenders.
		for a in att:
			if int((a as Dictionary).get("hp", 0)) <= 0 or dfn.is_empty():
				continue
			var t := rng.randi_range(0, dfn.size() - 1)
			dfn[t] = int(dfn[t]) - dmg
			if int(dfn[t]) <= 0:
				dfn.remove_at(t)
				defender_deaths += 1
		# Defenders fire back at random living attackers.
		for _d in range(dfn.size()):
			var alive: Array = []
			for a in att:
				if int((a as Dictionary).get("hp", 0)) > 0:
					alive.append(a)
			if alive.is_empty():
				break
			var target: Dictionary = alive[rng.randi_range(0, alive.size() - 1)]
			var left := dmg
			var absorbed := mini(int(target.get("mech", 0)), left)
			target["mech"] = int(target.get("mech", 0)) - absorbed
			left -= absorbed
			if left > 0:
				target["hp"] = maxi(0, int(target.get("hp", 0)) - left)
			if int(target.get("hp", 0)) <= 0 and not deaths.has(str(target.get("id", ""))):
				deaths.append(str(target.get("id", "")))
	var survivors: Array = []
	for a in att:
		if int((a as Dictionary).get("hp", 0)) > 0:
			survivors.append(a)
	return {"attackers": survivors, "defenders": dfn, "attacker_deaths": deaths, "defender_deaths": defender_deaths}
