extends Node

## Autoload: gives every see-through Mono Tactical panel a frosted-glass
## backdrop (FrostLayer), across the whole game, without each screen asking.
##
## Watches nodes entering the tree; for each Panel / PanelContainer it checks,
## at the end of the frame (after the screen finished styling it), whether its
## panel style is a see-through MonoPanelStyle with frost on. Panels inside an
## already frosted panel are skipped: one blur per stack is enough and keeps
## the cost down.
##
## Turn it off for one panel with `MonoPanelStyle.frost = false`, or for the
## whole game with `MonoFrost.enabled = false`.

var enabled: bool = true


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if not enabled:
		return
	if node is PanelContainer or node is Panel:
		_check.call_deferred(node)


func _check(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var p := node as Control
	if p.has_meta(FrostLayer.META) or not FrostLayer.wants_frost(p):
		return
	var a := p.get_parent()
	while a != null:
		if a.has_meta(FrostLayer.META) and is_instance_valid(a.get_meta(FrostLayer.META)) and (a.get_meta(FrostLayer.META) as FrostLayer).visible:
			return
		a = a.get_parent()
	FrostLayer.ensure(p)
