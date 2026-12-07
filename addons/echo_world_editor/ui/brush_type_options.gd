## OptionButton helpers for choosing a brush type in the Echo World Editor dock.
##
## The brush type OptionButton stores the numeric `SemanticBrush.BrushType` as
## each item's id, so the selected id is the brush type itself and never depends
## on item order. Kept separate from `EchoWorldEditorDock` because an
## `EditorDock` can only be instantiated by the editor, while these mappings are
## plain `OptionButton` operations that are testable headless.
@tool
class_name BrushTypeOptions
extends RefCounted


## Fill `option_button` with one item per registered brush descriptor.
##
## Each item's text is the descriptor's display name and its id is the brush
## type. Custom brushes additionally store their `type_id` as item metadata, so
## the selection handler can distinguish them from built-in types. Replaces any
## existing items.
static func populate(option_button: OptionButton) -> void:
	option_button.clear()
	var registry := BrushRegistry.get_registry()
	for descriptor in registry.get_all_descriptors():
		option_button.add_item(descriptor.display_name, descriptor.brush_type)
	for descriptor in registry.get_all_custom_descriptors():
		var index := option_button.item_count
		option_button.add_item(descriptor.display_name, descriptor.brush_type)
		option_button.set_item_metadata(index, descriptor.type_id)


## Return the brush type stored on the item at `index`.
##
## Returns `UNKNOWN` for an out-of-range index so callers never read a stale or
## missing item.
static func brush_type_at(option_button: OptionButton, index: int) -> SemanticBrush.BrushType:
	if index < 0 or index >= option_button.item_count:
		return SemanticBrush.BrushType.UNKNOWN
	return option_button.get_item_id(index) as SemanticBrush.BrushType


## Return the item index for a brush type, or `-1` when it is not listed.
static func index_of(option_button: OptionButton, type: SemanticBrush.BrushType) -> int:
	return option_button.get_item_index(type)


## Return the custom `type_id` stored on the item at `index`, or `""` when the
## item is a built-in brush or the index is out of range.
static func type_id_at(option_button: OptionButton, index: int) -> String:
	if index < 0 or index >= option_button.item_count:
		return ""
	var metadata: Variant = option_button.get_item_metadata(index)
	if metadata is String:
		return metadata
	return ""


## Return the item index for a custom `type_id`, or `-1` when it is not listed.
static func index_of_type_id(option_button: OptionButton, type_id: String) -> int:
	var trimmed_id := type_id.strip_edges()
	if trimmed_id.is_empty():
		return -1
	for index in option_button.item_count:
		if type_id_at(option_button, index) == trimmed_id:
			return index
	return -1
