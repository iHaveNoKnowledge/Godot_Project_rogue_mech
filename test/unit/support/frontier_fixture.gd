class_name FrontierFixture
extends RefCounted

## Test-only fixture. The canonical catalog now holds block_frontier, so tests
## that verify frontier_skirmish content pass a private catalog holding only
## that fixture. Production code never uses this; it reaches the start path
## through the existing catalog parameter of RunStartSystem.start_campaign_scenario.

const SCENARIO_ID := "frontier_skirmish"
const SCENARIO_PATH := "res://resources/data/scenarios/frontier_skirmish.tres"
const CATALOG_SCRIPT := "res://resources/data/scenario_catalog_data.gd"


static func catalog() -> Resource:
	var cat: Resource = load(CATALOG_SCRIPT).new()
	cat.set("scenarios", [load(SCENARIO_PATH)])
	return cat
