class_name HangarSeed
extends Resource
## Seed data for a Hangar: which model ids to mass-produce into it.
## Stored as a .tres under res://resources/hangars/.

@export var hangar_id: String = ""
@export var model_ids: Array[String] = []
