class_name MassProductionModel
extends Resource
## A recipe for one Valkren model, stored as a .tres under MODEL_DIR.
## Valkren.produce_from() turns it into a Valkren through the assembly methods.

const MODEL_DIR := "res://resources/valkren_models"

@export var model_id: String = ""
@export var display_name: String = ""
## Chassis catalog id: the mech's base power.
@export var chassis_id: String = "standard"
## AI fighting style when an AI drives it (0 rusher .. 5 shield ranged).
@export var archetype: int = 1
## Share of its weapon's damage this model lands per hit (Valkren.damage_scale). The knob for enemy difficulty.
@export var damage_scale: float = 1.0
## slot -> frame catalog id
@export var frames: Dictionary = {}
## slot -> Array of module ids by socket ("" or null = empty socket)
@export var modules: Dictionary = {}
## slot -> armor catalog id
@export var armor: Dictionary = {}
## Backpack catalog id, or "" for none.
@export var backpack_id: String = ""
## mount -> weapon resource path
@export var weapons: Dictionary = {}
## Carried weapon resource paths, in order.
@export var carry: Array = []


## The model resource for `model_id`, or null when the file is missing.
static func load_model(model_id: String) -> MassProductionModel:
	var path := "%s/%s.tres" % [MODEL_DIR, model_id]
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	return res as MassProductionModel
