## OptionButton helpers for choosing a marker type in the Echo World Editor dock.
##
## The marker type OptionButton stores the numeric `MarkerType.Value` as each
## item's id, so the selected id is the marker type itself and never depends
## on item order. Kept separate from `EchoWorldEditorDock` because an
## `EditorDock` can only be instantiated by the editor, while these mappings
## are plain `OptionButton` operations that are testable headless.
@tool
class_name MarkerTypeOptions
extends RefCounted


## Fill `option_button` with one item per marker type.
##
## Each item's text is `MarkerType.name_of(value)` and its id is the enum
## value. Replaces any existing items.
static func populate(option_button: OptionButton) -> void:
	option_button.clear()
	for value in MarkerType.Value.values():
		option_button.add_item(MarkerType.name_of(value), value)


## Return the marker type stored on the item at `index`.
##
## Returns `ENEMY_SPAWN` for an out-of-range index so callers never read a
## stale or missing item.
static func marker_type_at(option_button: OptionButton, index: int) -> MarkerType.Value:
	if index < 0 or index >= option_button.item_count:
		return MarkerType.Value.ENEMY_SPAWN
	return option_button.get_item_id(index) as MarkerType.Value


## Return the item index for a marker type, or `-1` when it is not listed.
static func index_of(option_button: OptionButton, type: MarkerType.Value) -> int:
	return option_button.get_item_index(type)
