## End-to-end custom brush extension test.
##
## Registers a host-style custom brush by `type_id`, creates it through
## `BrushTool`, collects it through `BrushCollector`, and bakes it with a
## processor registered by the same id. No addon file is modified to add the
## brush type.
extends GdUnitTestSuite


class TrapBrush:
	extends SemanticBrush

	func get_brush_type() -> BrushType:
		return BrushType.CUSTOM


class TrapProcessor:
	extends BakeProcessor

	var execute_called := false
	var received_brushes: Array[SemanticBrush] = []

	func execute(brushes: Array[SemanticBrush], _semantic_room: SemanticRoomData) -> void:
		execute_called = true
		received_brushes.assign(brushes)


func before_test() -> void:
	BrushRegistry.init()


func after_test() -> void:
	BrushRegistry.reset()


func _register_trap() -> void:
	BrushRegistry.get_registry().register_custom_brush(
		"my.trap",
		BrushDescriptor.new(
			SemanticBrush.BrushType.CUSTOM,
			"Trap",
			BrushRegistry.CATEGORY_SPATIAL,
			TrapBrush,
			"my.trap"
		)
	)


func test_custom_brush_is_created_collected_and_baked_by_type_id() -> void:
	_register_trap()

	var tool := BrushTool.new()
	tool.set_custom_brush_type("my.trap")
	assert_bool(tool.can_create_current()).is_true()

	var brush: SemanticBrush = tool._create_brush_instance()
	assert_object(brush).is_not_null()
	assert_str(brush.get_custom_type_id()).is_equal("my.trap")

	var root: Node = auto_free(Node.new())
	root.add_child(brush)
	var collection := BrushCollector.new().collect(root)

	assert_int(collection.get_all_brushes().size()).is_equal(1)
	assert_int(collection.get_custom_brushes("my.trap").size()).is_equal(1)
	assert_int(collection.get_brushes(SemanticBrush.BrushType.CUSTOM).size()).is_zero()

	var registry := BakeProcessorRegistry.new()
	var processor := TrapProcessor.new()
	registry.register_by_type_id("my.trap", processor)

	var context := RoomBakeContext.new()
	context.semantic_data = SemanticRoomData.new()
	context.report = BakeReport.new()
	context.brushes = collection

	BakeSemanticLayerStep.new(registry).run(context)

	assert_bool(processor.execute_called).is_true()
	assert_int(processor.received_brushes.size()).is_equal(1)
	assert_bool(processor.received_brushes[0] == brush).is_true()
	assert_bool(context.report.is_has_issues()).is_false()
