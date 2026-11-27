## OptionButton helpers for choosing a connection side in the Echo World Editor dock.
##
## The connection side OptionButton stores the numeric `ConnectionSide.Value` as
## each item's id, so the selected id is the side itself and never depends on item
## order. Kept separate from `EchoWorldEditorDock` because an `EditorDock` can only
## be instantiated by the editor, while these mappings are plain `OptionButton`
## operations that are testable headless.
@tool
class_name ConnectionSideOptions
extends RefCounted


## Fill `option_button` with one item per connection side.
##
## Each item's text is `ConnectionSide.name_of(value)` and its id is the enum
## value. Replaces any existing items.
static func populate(option_button: OptionButton) -> void:
	option_button.clear()
	for value in ConnectionSide.Value.values():
		var index := option_button.item_count
		option_button.add_item(ConnectionSide.name_of(value))
		option_button.set_item_id(index, value)


## Return the connection side stored on the item at `index`.
##
## Returns `TOP` for an out-of-range index so callers never read a stale or
## missing item.
static func side_at(option_button: OptionButton, index: int) -> ConnectionSide.Value:
	if index < 0 or index >= option_button.item_count:
		return ConnectionSide.Value.TOP
	return option_button.get_item_id(index) as ConnectionSide.Value


## Return the item index for a connection side, or `-1` when it is not listed.
static func index_of(option_button: OptionButton, side: ConnectionSide.Value) -> int:
	return option_button.get_item_index(side)
