## Brush type picker tests for EchoWorldEditorDock.
##
## `EditorDock` can only be instantiated by the editor, so the dock's picker
## logic lives in `BrushTypeOptions` and is tested against a real `OptionButton`
## here. The remaining dock wiring (button toggles, visibility) is exercised in
## the editor by hand.
extends GdUnitTestSuite


var _option_button: OptionButton = null


func before_test() -> void:
	BrushRegistry.init()
	_option_button = auto_free(OptionButton.new())
	BrushTypeOptions.populate(_option_button)


func after_test() -> void:
	_option_button = null
	BrushRegistry.reset()


## The dock scene loads and remains a PackedScene.
func test_dock_scene_loads() -> void:
	var scene: PackedScene = load("res://addons/echo_world_editor/ui/editor_dock.tscn")

	assert_object(scene).is_not_null()
	assert_bool(scene is PackedScene).is_true()


## The picker holds one item per registered descriptor.
func test_populate_adds_every_registered_type() -> void:
	var descriptors: Array[BrushDescriptor] = BrushRegistry.get_registry().get_all_descriptors()

	assert_int(_option_button.item_count).is_equal(descriptors.size())
	for descriptor in descriptors:
		assert_str(_option_button.get_item_text(
			BrushTypeOptions.index_of(_option_button, descriptor.brush_type)
		)).is_equal(descriptor.display_name)


## Item ids are the brush types themselves, not the item indices.
##
## This is the regression guard for reading `get_selected_id()` while the items
## only carried indices, which shifted every type by one.
func test_item_ids_are_brush_types() -> void:
	for descriptor in BrushRegistry.get_registry().get_all_descriptors():
		var index: int = BrushTypeOptions.index_of(_option_button, descriptor.brush_type)
		assert_int(index).is_greater_equal(0)
		assert_int(_option_button.get_item_id(index)).is_equal(descriptor.brush_type)
		assert_int(BrushTypeOptions.brush_type_at(_option_button, index)).is_equal(
			descriptor.brush_type
		)


## Selecting an index and mapping it back yields the same brush type.
func test_selection_round_trip_preserves_type() -> void:
	for descriptor in BrushRegistry.get_registry().get_all_descriptors():
		var index: int = BrushTypeOptions.index_of(_option_button, descriptor.brush_type)
		_option_button.select(index)

		assert_int(_option_button.get_selected_id()).is_equal(descriptor.brush_type)
		assert_int(
			BrushTypeOptions.brush_type_at(_option_button, _option_button.get_selected())
		).is_equal(descriptor.brush_type)


## An out-of-range index maps to UNKNOWN instead of another brush type.
func test_brush_type_at_out_of_range_is_unknown() -> void:
	assert_int(BrushTypeOptions.brush_type_at(_option_button, -1)).is_equal(
		SemanticBrush.BrushType.UNKNOWN
	)
	assert_int(BrushTypeOptions.brush_type_at(
		_option_button, _option_button.item_count
	)).is_equal(SemanticBrush.BrushType.UNKNOWN)


## A type that is not listed has no index.
func test_index_of_unlisted_type_is_minus_one() -> void:
	assert_int(BrushTypeOptions.index_of(
		_option_button, SemanticBrush.BrushType.UNKNOWN
	)).is_equal(-1)


## The ids the dock passes to the controller match the tools' own ids.
func test_dock_tool_ids_match_tool_implementations() -> void:
	assert_str(SelectTool.new().get_id()).is_equal("select_tool")
	assert_str(BrushTool.new().get_id()).is_equal("brush_tool")
	assert_str(MarkerTool.new().get_id()).is_equal("marker_tool")
