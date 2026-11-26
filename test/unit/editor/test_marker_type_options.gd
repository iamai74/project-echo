## MarkerTypeOptions unit tests.
##
## `MarkerTypeOptions` is a plain `RefCounted` with no editor-only dependencies,
## so it can be instantiated and tested in headless mode against a real
## `OptionButton`. These tests verify `populate`, `marker_type_at`, and
## `index_of`.
extends GdUnitTestSuite


var _option_button: OptionButton = null


func before_test() -> void:
	_option_button = auto_free(OptionButton.new())
	MarkerTypeOptions.populate(_option_button)


func after_test() -> void:
	_option_button = null


# --- populate ---

## `populate()` adds exactly one item per marker type.
func test_populate_adds_exactly_three_items() -> void:
	assert_int(_option_button.item_count).is_equal(3)


## Each item's text is the display name from `MarkerType.name_of()`.
func test_populate_sets_display_names() -> void:
	for value in MarkerType.Value.values():
		var index: int = MarkerTypeOptions.index_of(_option_button, value)

		assert_int(index).is_greater_equal(0)
		assert_str(_option_button.get_item_text(index)).is_equal(MarkerType.name_of(value))


## Each item's id is the corresponding `MarkerType.Value` enum value.
func test_populate_sets_item_ids_to_enum_values() -> void:
	for value in MarkerType.Value.values():
		var index: int = MarkerTypeOptions.index_of(_option_button, value)

		assert_int(index).is_greater_equal(0)
		assert_int(_option_button.get_item_id(index)).is_equal(value)


## `populate()` replaces existing items rather than appending to them.
func test_populate_replaces_existing_items() -> void:
	_option_button.add_item("Stale", 99)
	MarkerTypeOptions.populate(_option_button)

	assert_int(_option_button.item_count).is_equal(3)
	assert_str(_option_button.get_item_text(0)).is_equal(MarkerType.name_of(MarkerType.Value.ENEMY_SPAWN))


# --- marker_type_at ---

## `marker_type_at()` returns the correct enum value for each valid index.
func test_marker_type_at_returns_correct_value_for_valid_index() -> void:
	for index in range(_option_button.item_count):
		var expected: MarkerType.Value = _option_button.get_item_id(index) as MarkerType.Value

		assert_int(MarkerTypeOptions.marker_type_at(_option_button, index)).is_equal(expected)


## `marker_type_at()` returns ENEMY_SPAWN for a negative index.
func test_marker_type_at_negative_index_is_enemy_spawn() -> void:
	assert_int(MarkerTypeOptions.marker_type_at(_option_button, -1)).is_equal(
		MarkerType.Value.ENEMY_SPAWN
	)


## `marker_type_at()` returns ENEMY_SPAWN for an index past the end.
func test_marker_type_at_out_of_range_is_enemy_spawn() -> void:
	assert_int(MarkerTypeOptions.marker_type_at(_option_button, _option_button.item_count)).is_equal(
		MarkerType.Value.ENEMY_SPAWN
	)


# --- index_of ---

## `index_of()` returns the correct index for each type.
func test_index_of_returns_correct_index_for_each_type() -> void:
	for index in range(_option_button.item_count):
		var value: MarkerType.Value = _option_button.get_item_id(index) as MarkerType.Value

		assert_int(MarkerTypeOptions.index_of(_option_button, value)).is_equal(index)


## `index_of()` returns -1 for a type not listed.
func test_index_of_unlisted_type_is_minus_one() -> void:
	_option_button.clear()

	assert_int(MarkerTypeOptions.index_of(_option_button, MarkerType.Value.ENEMY_SPAWN)).is_equal(-1)
	assert_int(MarkerTypeOptions.index_of(_option_button, MarkerType.Value.LOOT_SPAWN)).is_equal(-1)
	assert_int(MarkerTypeOptions.index_of(_option_button, MarkerType.Value.CHECKPOINT)).is_equal(-1)
