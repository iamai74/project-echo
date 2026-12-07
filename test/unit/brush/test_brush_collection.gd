## BrushCollection unit tests.
## Covers: add brushes, get brushes by type, unknown brush ignored,
## get_all_brushes retains unknown and preserves order, empty collection.
extends GdUnitTestSuite


class MockSemanticBrush:
	extends SemanticBrush
	var _type: SemanticBrush.BrushType

	func _init(type: SemanticBrush.BrushType) -> void:
		_type = type

	func get_brush_type() -> SemanticBrush.BrushType:
		return _type


func test_empty_collection_returns_empty_array() -> void:
	var collection = BrushCollection.new()
	var brushes = collection.get_brushes(SemanticBrush.BrushType.PLATFORM)
	assert_int(brushes.size()).is_zero()


func test_add_brush_groups_by_type() -> void:
	var collection = BrushCollection.new()
	var brush1 = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	var brush2 = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	var brush3 = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.WALL))

	collection.add_brush(brush1)
	collection.add_brush(brush2)
	collection.add_brush(brush3)

	assert_int(collection.get_brushes(SemanticBrush.BrushType.PLATFORM).size()).is_equal(2)
	assert_int(collection.get_brushes(SemanticBrush.BrushType.WALL).size()).is_equal(1)


func test_add_unknown_brush_is_ignored() -> void:
	var collection = BrushCollection.new()
	var unknown = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.UNKNOWN))
	collection.add_brush(unknown)

	# UNKNOWN brushes should not be stored
	var all_platforms = collection.get_brushes(SemanticBrush.BrushType.PLATFORM)
	var all_walls = collection.get_brushes(SemanticBrush.BrushType.WALL)
	var all_bg = collection.get_brushes(SemanticBrush.BrushType.BACKGROUND)
	assert_int(all_platforms.size()).is_zero()
	assert_int(all_walls.size()).is_zero()
	assert_int(all_bg.size()).is_zero()


func test_get_brushes_returns_empty_for_unregistered_type() -> void:
	var collection = BrushCollection.new()
	var brush = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	collection.add_brush(brush)

	var walls = collection.get_brushes(SemanticBrush.BrushType.WALL)
	assert_int(walls.size()).is_zero()


func test_add_multiple_types_independently() -> void:
	var collection = BrushCollection.new()
	collection.add_brush(auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM)))
	collection.add_brush(auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.WALL)))
	collection.add_brush(auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.BACKGROUND)))

	assert_int(collection.get_brushes(SemanticBrush.BrushType.PLATFORM).size()).is_equal(1)
	assert_int(collection.get_brushes(SemanticBrush.BrushType.WALL).size()).is_equal(1)
	assert_int(collection.get_brushes(SemanticBrush.BrushType.BACKGROUND).size()).is_equal(1)


func test_get_all_brushes_includes_unknown_brush() -> void:
	var collection = BrushCollection.new()
	var platform = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	var unknown = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.UNKNOWN))

	collection.add_brush(platform)
	collection.add_brush(unknown)

	# get_all_brushes() retains every brush, including UNKNOWN, for authoring validation.
	var all = collection.get_all_brushes()
	assert_int(all.size()).is_equal(2)
	assert_array(all).contains_same(unknown)
	assert_array(all).contains_same(platform)

	# get_brushes() still drops UNKNOWN brushes.
	assert_int(collection.get_brushes(SemanticBrush.BrushType.UNKNOWN).size()).is_zero()


func test_get_all_brushes_preserves_insertion_order() -> void:
	var collection = BrushCollection.new()
	var platform = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	var wall = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.WALL))
	var unknown = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.UNKNOWN))

	collection.add_brush(platform)
	collection.add_brush(wall)
	collection.add_brush(unknown)

	var all = collection.get_all_brushes()
	assert_array(all).contains_same_exactly([platform, wall, unknown])


func test_get_all_brushes_returns_a_copy() -> void:
	var collection = BrushCollection.new()
	var platform = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))
	collection.add_brush(platform)

	var all = collection.get_all_brushes()
	all.clear()

	assert_int(collection.get_all_brushes().size()).is_equal(1)


func test_custom_brush_stored_by_custom_type_id() -> void:
	var collection = BrushCollection.new()
	var custom = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.UNKNOWN))
	custom.custom_type_id = "my.trap"

	collection.add_brush(custom)

	var all = collection.get_all_brushes()
	assert_int(all.size()).is_equal(1)
	assert_array(all).contains_same(custom)

	var custom_brushes = collection.get_custom_brushes("my.trap")
	assert_int(custom_brushes.size()).is_equal(1)
	assert_array(custom_brushes).contains_same(custom)


func test_custom_brush_not_in_enum_storage() -> void:
	var collection = BrushCollection.new()
	var custom = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.UNKNOWN))
	custom.custom_type_id = "my.trap"

	collection.add_brush(custom)

	assert_int(collection.get_brushes(SemanticBrush.BrushType.PLATFORM).size()).is_zero()
	assert_int(collection.get_brushes(SemanticBrush.BrushType.UNKNOWN).size()).is_zero()


func test_custom_type_brush_stored_by_custom_type_id() -> void:
	var collection = BrushCollection.new()
	var custom = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.CUSTOM))
	custom.custom_type_id = "my.trap"

	collection.add_brush(custom)

	var custom_brushes = collection.get_custom_brushes("my.trap")
	assert_int(custom_brushes.size()).is_equal(1)
	assert_array(custom_brushes).contains_same(custom)
	assert_int(collection.get_brushes(SemanticBrush.BrushType.CUSTOM).size()).is_zero()


func test_built_in_brush_with_custom_type_id_uses_custom_storage() -> void:
	var collection = BrushCollection.new()
	var brush = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.WALL))
	brush.custom_type_id = "my.wall"

	collection.add_brush(brush)

	# The custom id is the effective bake key, so the brush is stored under it.
	assert_int(collection.get_brushes(SemanticBrush.BrushType.WALL).size()).is_zero()
	assert_int(collection.get_custom_brushes("my.wall").size()).is_equal(1)


func test_built_in_brush_not_in_custom_storage() -> void:
	var collection = BrushCollection.new()
	var platform = auto_free(MockSemanticBrush.new(SemanticBrush.BrushType.PLATFORM))

	collection.add_brush(platform)

	assert_int(collection.get_brushes(SemanticBrush.BrushType.PLATFORM).size()).is_equal(1)
	assert_int(collection.get_custom_brushes("").size()).is_zero()
	assert_int(collection.get_custom_brushes("my.trap").size()).is_zero()


func test_get_custom_brushes_returns_empty_for_unregistered_type_id() -> void:
	var collection = BrushCollection.new()
	assert_int(collection.get_custom_brushes("nonexistent").size()).is_zero()
