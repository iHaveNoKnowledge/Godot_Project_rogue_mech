class_name CitySegment
extends Node3D

## Root of one 40 x 40 m city segment scene. To add a segment, copy a scene in scenes/arena/city,
## move its CityPart children about, and give it a new segment_id. The library finds it by folder.

enum Surface { PAVING, PARKING, GRASS, DIRT }

@export var segment_id: StringName
## Which parts of the city use this segment.
@export_flags("Downtown:1", "Industrial:2", "Park:4", "Village:8", "Meadow:16") var zones := 1
## Which edges carry a road before rotation.
@export_flags("North (-Z):1", "East (+X):2", "South (+Z):4", "West (-X):8") var edges := 0
@export var surface: Surface = Surface.PAVING
## Raised ground. These are limited to one cell in six.
@export var is_height := false
