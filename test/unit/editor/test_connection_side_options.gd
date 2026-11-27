## ConnectionSideOptions unit tests.
##
## `ConnectionSideOptions` is a plain `RefCounted` with no editor-only
## dependencies, so it can be instantiated and tested in headless mode against
## a real `OptionButton`. These tests verify `populate`, `side_at`, and
## `index_of`.
extends GdUnitTestSuite


var _option_button: OptionButton = null


func before_test() -> void:
	_option_button = auto_free(OptionButton.new())
	ConnectionSideOptions.populate(_option_button)


func after_test() -> void:
	_option_button = null


# --- populate ---

## `populate()` adds exactly one item per connection side (TOP, BOTTOM, RIGHT, LEFT).
func test_populate_adds_exactly_four_items() -> void:
	assert_int(_option_button.item_count).is_equal(4)


## Each item's text is the display name from `ConnectionSide.name_of()`.
func test_populate_sets_display_names() -> void:
	for value in ConnectionSide.Value.values():
		var index: int = ConnectionSideOptions.index_of(_option_button, value)

		assert_int(index).is_greater_equal(0)
		assert_str(_option_button.get_item_text(index)).is_equal(ConnectionSide.name_of(value))


## Each item's id is the corresponding `ConnectionSide.Value` enum value.
func test_populate_sets_item_ids_to_enum_values() -> void:
	for value in ConnectionSide.Value.values():
		var index: int = ConnectionSideOptions.index_of(_option_button, value)

		assert_int(index).is_greater_equal(0)
		assert_int(_option_button.get_item_id(index)).is_equal(value)


## Items are added in enum order: TOP, BOTTOM, RIGHT, LEFT.
func test_populate_items_are_in_enum_order() -> void:
	var expected_order: Array = ConnectionSide.Value.values()

	for index in range(_option_button.item_count):
		assert_int(_option_button.get_item_id(index)).is_equal(expected_order[index])


## `populate()` replaces existing items rather than appending to them.
func test_populate_replaces_existing_items() -> void:
	_option_button.add_item("Stale", 99)
	ConnectionSideOptions.populate(_option_button)

	assert_int(_option_button.item_count).is_equal(4)
	assert_str(_option_button.get_item_text(0)).is_equal(ConnectionSide.name_of(ConnectionSide.Value.TOP))


# --- side_at ---

## `side_at()` returns the correct enum value for each valid index.
func test_side_at_returns_correct_value_for_valid_index() -> void:
	for index in range(_option_button.item_count):
		var expected: int = _option_button.get_item_id(index)

		assert_int(ConnectionSideOptions.side_at(_option_button, index)).is_equal(expected)


## `side_at()` returns TOP for a negative index.
func test_side_at_negative_index_is_top() -> void:
	assert_int(ConnectionSideOptions.side_at(_option_button, -1)).is_equal(
		ConnectionSide.Value.TOP
	)


## `side_at()` returns TOP for an index past the end.
func test_side_at_out_of_range_is_top() -> void:
	assert_int(ConnectionSideOptions.side_at(_option_button, _option_button.item_count)).is_equal(
		ConnectionSide.Value.TOP
	)


## `side_at()` returns TOP for a wildly out-of-range index.
func test_side_at_wildly_out_of_range_is_top() -> void:
	assert_int(ConnectionSideOptions.side_at(_option_button, 999)).is_equal(
		ConnectionSide.Value.TOP
	)


# --- index_of ---

## `index_of()` returns the correct index for each side.
func test_index_of_returns_correct_index_for_each_side() -> void:
	for index in range(_option_button.item_count):
		var value: int = _option_button.get_item_id(index)

		assert_int(ConnectionSideOptions.index_of(_option_button, value)).is_equal(index)


## `index_of()` returns -1 for a side not listed.
func test_index_of_unlisted_side_is_minus_one() -> void:
	_option_button.clear()

	for value in ConnectionSide.Value.values():
		assert_int(ConnectionSideOptions.index_of(_option_button, value)).is_equal(-1)


# --- Round-trip: populate -> side_at -> index_of ---

## side_at and index_of round-trip for every populated side.
func test_side_at_index_of_round_trip() -> void:
	for value in ConnectionSide.Value.values():
		var index: int = ConnectionSideOptions.index_of(_option_button, value)
		var round_trip: int = ConnectionSideOptions.side_at(_option_button, index)

		assert_int(round_trip).is_equal(value)
