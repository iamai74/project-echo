## BakeProcessorRegistry unit tests.
## Covers: register, get_processor, get_types, missing processor returns null.
extends GdUnitTestSuite


func test_register_and_get_processor() -> void:
	var registry = BakeProcessorRegistry.new()
	var mock_processor = BakeProcessor.new()
	registry.register(SemanticBrush.BrushType.PLATFORM, mock_processor)

	var retrieved = registry.get_processor(SemanticBrush.BrushType.PLATFORM)
	assert_object(retrieved).is_not_null()
	assert_bool(retrieved == mock_processor).is_true()


func test_get_processor_returns_null_for_unknown_type() -> void:
	var registry = BakeProcessorRegistry.new()

	var retrieved = registry.get_processor(SemanticBrush.BrushType.UNKNOWN)
	assert_object(retrieved).is_null()


func test_get_types_returns_registered_types() -> void:
	var registry = BakeProcessorRegistry.new()
	registry.register(SemanticBrush.BrushType.PLATFORM, BakeProcessor.new())
	registry.register(SemanticBrush.BrushType.WALL, BakeProcessor.new())

	var types = registry.get_types()
	assert_int(types.size()).is_equal(2)
	assert_bool(types.has(SemanticBrush.BrushType.PLATFORM)).is_true()
	assert_bool(types.has(SemanticBrush.BrushType.WALL)).is_true()


func test_get_types_returns_empty_when_nothing_registered() -> void:
	var registry = BakeProcessorRegistry.new()

	var types = registry.get_types()
	assert_int(types.size()).is_zero()


func test_register_overwrites_existing() -> void:
	var registry = BakeProcessorRegistry.new()
	var first = BakeProcessor.new()
	var second = BakeProcessor.new()

	registry.register(SemanticBrush.BrushType.PLATFORM, first)
	registry.register(SemanticBrush.BrushType.PLATFORM, second)

	var retrieved = registry.get_processor(SemanticBrush.BrushType.PLATFORM)
	assert_bool(retrieved == second).is_true()


func test_register_by_type_id_and_get_processor_for_brush() -> void:
	var registry = BakeProcessorRegistry.new()
	var mock_processor = BakeProcessor.new()
	registry.register_by_type_id("my.trap", mock_processor)

	var brush = auto_free(MockCustomBrush.new("my.trap"))

	var retrieved = registry.get_processor_for_brush(brush)
	assert_bool(retrieved == mock_processor).is_true()


func test_get_processor_for_brush_falls_back_to_enum_type() -> void:
	var registry = BakeProcessorRegistry.new()
	var mock_platform = BakeProcessor.new()
	registry.register(SemanticBrush.BrushType.PLATFORM, mock_platform)

	var brush = auto_free(MockBuiltInBrush.new(SemanticBrush.BrushType.PLATFORM))

	var retrieved = registry.get_processor_for_brush(brush)
	assert_bool(retrieved == mock_platform).is_true()


func test_get_processor_for_brush_prefers_custom_type_id_over_enum() -> void:
	var registry = BakeProcessorRegistry.new()
	var mock_enum = BakeProcessor.new()
	var mock_custom = BakeProcessor.new()
	registry.register(SemanticBrush.BrushType.PLATFORM, mock_enum)
	registry.register_by_type_id("my.trap", mock_custom)

	var brush = auto_free(MockBuiltInBrushWithCustomId.new(SemanticBrush.BrushType.PLATFORM, "my.trap"))

	var retrieved = registry.get_processor_for_brush(brush)
	assert_bool(retrieved == mock_custom).is_true()


func test_get_processor_for_brush_returns_null_for_unknown_custom_type_id() -> void:
	var registry = BakeProcessorRegistry.new()
	var brush = auto_free(MockCustomBrush.new("my.missing"))

	var retrieved = registry.get_processor_for_brush(brush)
	assert_object(retrieved).is_null()


func test_register_by_type_id_overwrites_existing() -> void:
	var registry = BakeProcessorRegistry.new()
	var first = BakeProcessor.new()
	var second = BakeProcessor.new()

	registry.register_by_type_id("my.trap", first)
	registry.register_by_type_id("my.trap", second)

	var brush = auto_free(MockCustomBrush.new("my.trap"))
	var retrieved = registry.get_processor_for_brush(brush)
	assert_bool(retrieved == second).is_true()


func test_get_processor_by_type_id_returns_registered_processor() -> void:
	var registry = BakeProcessorRegistry.new()
	var processor = BakeProcessor.new()
	registry.register_by_type_id("my.trap", processor)

	assert_bool(registry.get_processor_by_type_id("my.trap") == processor).is_true()


func test_create_default_registers_all_builtin_processors() -> void:
	var registry := BakeProcessorRegistry.create_default()

	assert_int(registry.get_types().size()).is_equal(3)
	assert_object(registry.get_processor(SemanticBrush.BrushType.PLATFORM)) \
		.is_instanceof(PlatformBakeProcessor)
	assert_object(registry.get_processor(SemanticBrush.BrushType.WALL)) \
		.is_instanceof(WallBakeProcessor)
	assert_object(registry.get_processor(SemanticBrush.BrushType.BACKGROUND)) \
		.is_instanceof(BackgroundBakeProcessor)


func test_create_default_returns_independent_registries() -> void:
	var first := BakeProcessorRegistry.create_default()
	var second := BakeProcessorRegistry.create_default()
	var custom = BakeProcessor.new()

	first.register_by_type_id("my.trap", custom)

	assert_object(second.get_processor_by_type_id("my.trap")).is_null()


func test_register_by_type_id_trims_whitespace() -> void:
	var registry = BakeProcessorRegistry.new()
	var processor = BakeProcessor.new()
	registry.register_by_type_id("  my.trap  ", processor)

	var brush = auto_free(MockCustomBrush.new("my.trap"))
	assert_bool(registry.get_processor_for_brush(brush) == processor).is_true()
	assert_bool(registry.get_processor_by_type_id("  my.trap  ") == processor).is_true()


func test_register_by_type_id_rejects_empty_id() -> void:
	var registry = BakeProcessorRegistry.new()
	var processor = BakeProcessor.new()

	assert_error(func() -> void: registry.register_by_type_id("", processor)) \
		.is_push_error("BakeProcessorRegistry: cannot register a processor with an empty type_id")
	assert_error(func() -> void: registry.register_by_type_id("   ", processor)) \
		.is_push_error("BakeProcessorRegistry: cannot register a processor with an empty type_id")

	assert_object(registry.get_processor_by_type_id("")).is_null()


func test_register_by_type_id_rejects_null_processor() -> void:
	var registry = BakeProcessorRegistry.new()

	assert_error(func() -> void: registry.register_by_type_id("my.trap", null)) \
		.is_push_error("BakeProcessorRegistry: cannot register a null processor")

	assert_object(registry.get_processor_by_type_id("my.trap")).is_null()


class MockBuiltInBrush:
	extends SemanticBrush
	var _type: SemanticBrush.BrushType

	func _init(type: SemanticBrush.BrushType) -> void:
		_type = type

	func get_brush_type() -> SemanticBrush.BrushType:
		return _type


class MockCustomBrush:
	extends SemanticBrush

	func _init(type_id: String) -> void:
		custom_type_id = type_id

	func get_brush_type() -> SemanticBrush.BrushType:
		return SemanticBrush.BrushType.UNKNOWN


class MockBuiltInBrushWithCustomId:
	extends SemanticBrush
	var _type: SemanticBrush.BrushType

	func _init(type: SemanticBrush.BrushType, type_id: String) -> void:
		_type = type
		custom_type_id = type_id

	func get_brush_type() -> SemanticBrush.BrushType:
		return _type
