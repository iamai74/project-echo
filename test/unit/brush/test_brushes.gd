# gdlint:ignore=max-public-methods
## Brush unit tests.
## Covers: brush types, trait handling, size clamping, grid/pixel conversion,
## colour contracts, outline width expectation (skipped pending fix),
## label formatting and validation.
extends GdUnitTestSuite


class _CustomTypeIdBrush extends SemanticBrush:
	func get_brush_type() -> BrushType:
		return BrushType.CUSTOM

# ── Brush types ──────────────────────────────────────────────────────


func test_platform_brush_reports_platform_type() -> void:
	var brush = auto_free(PlatformBrush.new())
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.PLATFORM)


func test_wall_brush_reports_wall_type() -> void:
	var brush = auto_free(WallBrush.new())
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.WALL)


func test_background_brush_reports_background_type() -> void:
	var brush = auto_free(BackgroundBrush.new())
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.BACKGROUND)


# ── BrushType enum ──────────────────────────────────────────────────


func test_brush_type_custom_exists_as_last_value() -> void:
	var keys: Array = SemanticBrush.BrushType.keys()
	var values: Array = SemanticBrush.BrushType.values()
	assert_bool(keys.has("CUSTOM")).is_true()
	assert_str(keys[keys.size() - 1]).is_equal("CUSTOM")
	assert_int(values[values.size() - 1]).is_equal(SemanticBrush.BrushType.CUSTOM)


func test_brush_type_existing_values_keep_integer_positions() -> void:
	assert_array(SemanticBrush.BrushType.keys()).is_equal([
		"UNKNOWN",
		"PLATFORM",
		"WALL",
		"BACKGROUND",
		"MARKER",
		"CONNECTION_POINT",
		"CUSTOM"
	])
	assert_array(SemanticBrush.BrushType.values()).is_equal([0, 1, 2, 3, 4, 5, 6])
	assert_int(SemanticBrush.BrushType.UNKNOWN).is_equal(0)
	assert_int(SemanticBrush.BrushType.PLATFORM).is_equal(1)
	assert_int(SemanticBrush.BrushType.WALL).is_equal(2)
	assert_int(SemanticBrush.BrushType.BACKGROUND).is_equal(3)
	assert_int(SemanticBrush.BrushType.MARKER).is_equal(4)
	assert_int(SemanticBrush.BrushType.CONNECTION_POINT).is_equal(5)
	assert_int(SemanticBrush.BrushType.CUSTOM).is_equal(6)


# ── Marker and Volume Brushes ────────────────────────────────────────


func test_marker_brush_reports_type() -> void:
	var brush = auto_free(MarkerBrush.new())
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.MARKER)


func test_marker_brush_default_fields() -> void:
	var brush = auto_free(MarkerBrush.new())
	assert_int(brush.marker_type).is_equal(MarkerType.Value.ENEMY_SPAWN)
	assert_bool(brush.content_id == &"").is_true()
	assert_bool(brush.marker_id == &"").is_true()


# ── MarkerBrush validation ───────────────────────────────────────────


func test_marker_brush_valid_when_one_and_aligned() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.position = Vector2.ZERO
	brush.size = Vector2i(1, 1)
	assert_bool(brush.is_valid_brush()).is_true()


func test_marker_brush_invalid_when_stretched() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.position = Vector2.ZERO
	brush.size = Vector2i(2, 1)
	assert_bool(brush.is_valid_brush()).is_false()


func test_marker_brush_invalid_when_not_aligned() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.position = Vector2(10, 10)
	brush.size = Vector2i(1, 1)
	assert_bool(brush.is_valid_brush()).is_false()


# ── MarkerBrush label ────────────────────────────────────────────────


func test_marker_brush_label_default() -> void:
	var brush = auto_free(MarkerBrush.new())
	assert_str(brush.get_label()).is_equal("ENEMY_SPAWN\n<missing content_id>")


func test_marker_brush_label_with_content_id() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.content_id = &"enemy_goblin"
	assert_str(brush.get_label()).is_equal("ENEMY_SPAWN\nenemy_goblin")


func test_marker_brush_label_with_content_and_marker_id() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.content_id = &"enemy_goblin"
	brush.marker_id = &"spawn_01"
	assert_str(brush.get_label()).is_equal("ENEMY_SPAWN\nenemy_goblin\nspawn_01")


func test_marker_brush_label_loot_type() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.marker_type = MarkerType.Value.LOOT_SPAWN
	brush.content_id = &"chest_gold"
	assert_str(brush.get_label()).is_equal("LOOT_SPAWN\nchest_gold")


func test_marker_brush_label_out_of_range_type() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.marker_type = 99
	brush.content_id = &"enemy_goblin"
	assert_str(brush.get_label()).is_equal("99\nenemy_goblin")


# ── MarkerBrush fill and outline colour ──────────────────────────────


func test_marker_brush_fill_and_outline_color_per_type() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.marker_type = MarkerType.Value.ENEMY_SPAWN
	_assert_marker_colors(brush, Color.ORANGE)
	brush.marker_type = MarkerType.Value.LOOT_SPAWN
	_assert_marker_colors(brush, Color.GOLD)
	brush.marker_type = MarkerType.Value.CHECKPOINT
	_assert_marker_colors(brush, Color.CYAN)


func test_marker_brush_fill_and_outline_fall_back_to_white() -> void:
	var brush = auto_free(MarkerBrush.new())
	brush.marker_type = 99
	_assert_marker_colors(brush, Color.WHITE)


func _assert_marker_colors(brush: MarkerBrush, color: Color) -> void:
	var fill: Color = brush.get_fill_color()
	assert_float(fill.r).is_equal(color.r)
	assert_float(fill.g).is_equal(color.g)
	assert_float(fill.b).is_equal(color.b)
	assert_bool(fill.a > 0.0 and fill.a < 1.0).is_true()
	assert_that(brush.get_outline_color()).is_equal(color)
	assert_float(brush.get_outline_color().a).is_equal(1.0)


func test_volume_brush_reports_type() -> void:
	var brush = auto_free(VolumeBrush.new())
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.UNKNOWN)


func test_volume_brush_fill_color_is_white() -> void:
	var brush = auto_free(VolumeBrush.new())
	assert_that(brush.get_fill_color()).is_equal(Color.WHITE)


# ── Base SemanticBrush type error ────────────────────────────────────


func test_semantic_brush_get_brush_type_returns_unknown() -> void:
	var brush = auto_free(SemanticBrush.new())
	# Base class pushes an error and returns UNKNOWN.
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.UNKNOWN)


# ── custom_type_id ──────────────────────────────────────────────────


func test_custom_type_id_defaults_to_empty_string() -> void:
	var brush = auto_free(_CustomTypeIdBrush.new())
	assert_str(brush.get_custom_type_id()).is_equal("")


func test_custom_type_id_returns_set_value() -> void:
	var brush = auto_free(_CustomTypeIdBrush.new())
	brush.custom_type_id = "custom/spike"
	assert_str(brush.get_custom_type_id()).is_equal("custom/spike")


func test_custom_type_id_strips_surrounding_whitespace() -> void:
	var brush = auto_free(_CustomTypeIdBrush.new())
	brush.custom_type_id = "  custom/spike  "
	assert_str(brush.get_custom_type_id()).is_equal("custom/spike")


# ── PlatformBrush traits ─────────────────────────────────────────────


func test_platform_brush_no_traits() -> void:
	var brush = auto_free(PlatformBrush.new())
	assert_bool(brush.has_trait(PlatformBrush.Trait.ONE_WAY)).is_false()
	assert_bool(brush.has_trait(PlatformBrush.Trait.BREAKABLE)).is_false()


func test_platform_brush_one_trait() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.traits = PlatformBrush.Trait.ONE_WAY
	assert_bool(brush.has_trait(PlatformBrush.Trait.ONE_WAY)).is_true()
	assert_bool(brush.has_trait(PlatformBrush.Trait.BREAKABLE)).is_false()


func test_platform_brush_both_traits() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.traits = PlatformBrush.Trait.ONE_WAY | PlatformBrush.Trait.BREAKABLE
	assert_bool(brush.has_trait(PlatformBrush.Trait.ONE_WAY)).is_true()
	assert_bool(brush.has_trait(PlatformBrush.Trait.BREAKABLE)).is_true()


func test_platform_brush_label_with_no_traits() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(3, 2)
	assert_str(brush.get_label()).is_equal("3x2")


func test_platform_brush_label_with_one_way_trait() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(2, 1)
	brush.traits = PlatformBrush.Trait.ONE_WAY
	assert_str(brush.get_label()).is_equal("2x1\nOne Way")


func test_platform_brush_label_with_breakable_trait() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(4, 1)
	brush.traits = PlatformBrush.Trait.BREAKABLE
	assert_str(brush.get_label()).is_equal("4x1\nBreakable")


func test_platform_brush_label_with_both_traits() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(2, 2)
	brush.traits = PlatformBrush.Trait.ONE_WAY | PlatformBrush.Trait.BREAKABLE
	assert_str(brush.get_label()).is_equal("2x2\nOne Way\nBreakable")


# ── Parameterized: Brush colour contracts ───────────────────────────


func test_brush_fill_color_contracts(
	brush_type: String,
	expected_color: Color,
	_test_parameters := [
		["SemanticBrush", Color.TRANSPARENT],
		["SpatialBrush", Color.WHITE],
		["PlatformBrush", Color.BLUE],
		["WallBrush", Color.DARK_GREEN],
		["BackgroundBrush", Color.GRAY]
	]
) -> void:
	var brush: SemanticBrush
	match brush_type:
		"SemanticBrush":
			brush = auto_free(SemanticBrush.new())
		"SpatialBrush":
			brush = auto_free(SpatialBrush.new())
		"PlatformBrush":
			brush = auto_free(PlatformBrush.new())
		"WallBrush":
			brush = auto_free(WallBrush.new())
		"BackgroundBrush":
			brush = auto_free(BackgroundBrush.new())
	assert_that(brush.get_fill_color()).is_equal(expected_color)


# ── Parameterized: SemanticBrush colour getters ─────────────────────


func test_semantic_brush_color_getters(
	color_type: String,
	expected_color: Color,
	_test_parameters := [
		["outline", Color.WHITE],
		["label", Color.WHITE],
		["disabled", Color.DIM_GRAY],
		["invalid", Color.RED],
		["selected", Color.WHITE]
	]
) -> void:
	var brush = auto_free(SemanticBrush.new())
	var actual: Color
	match color_type:
		"outline":
			actual = brush.get_outline_color()
		"label":
			actual = brush.get_label_color()
		"disabled":
			actual = brush.get_disabled_color()
		"invalid":
			actual = brush.get_invalid_color()
		"selected":
			actual = brush.get_selected_color()
	assert_that(actual).is_equal(expected_color)


func test_semantic_brush_grid_color_follows_outline() -> void:
	var brush = auto_free(SemanticBrush.new())
	assert_that(brush.get_grid_color()).is_equal(brush.get_outline_color())


# ── Parameterized: Brush size clamping ──────────────────────────────


func test_brush_size_clamping(
	initial_size: Vector2i,
	expected_size: Vector2i,
	_test_parameters := [
		[Vector2i(5, 10), Vector2i(5, 10)],
		[Vector2i(1, 1), Vector2i(1, 1)],
		[Vector2i(0, 0), Vector2i(1, 1)],
		[Vector2i(0, 5), Vector2i(1, 5)],
		[Vector2i(5, 0), Vector2i(5, 1)],
		[Vector2i(-1, -1), Vector2i(1, 1)],
		[Vector2i(-5, 10), Vector2i(1, 10)],
		[Vector2i(10, -5), Vector2i(10, 1)]
	]
) -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.size = initial_size
	assert_vector(brush.size).is_equal(expected_size)


# ── Grid and pixel conversion ────────────────────────────────────────


func test_get_grid_rect_converts_position_and_size() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(tile_size * 2, tile_size)
	brush.size = Vector2i(2, 3)

	var rect = brush.get_grid_rect()

	assert_vector(rect.position).is_equal(Vector2i(2, 1))
	assert_vector(rect.size).is_equal(Vector2i(2, 3))


func test_get_pixel_rect_uses_tile_size() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(2, 3)

	var rect = brush.get_pixel_rect()

	assert_float(rect.size.x).is_equal(float(tile_size * 2))
	assert_float(rect.size.y).is_equal(float(tile_size * 3))


func test_get_grid_size_returns_size() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = Vector2i(5, 3)
	assert_vector(brush.get_grid_size()).is_equal(Vector2i(5, 3))


func test_conversions_accept_an_explicit_tile_size() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(48, 32)
	brush.size = Vector2i(2, 3)

	assert_vector(brush.get_grid_position(16)).is_equal(Vector2i(3, 2))
	var grid_rect = brush.get_grid_rect(16)
	assert_vector(grid_rect.position).is_equal(Vector2i(3, 2))
	assert_vector(grid_rect.size).is_equal(Vector2i(2, 3))
	assert_vector(brush.get_pixel_size(16)).is_equal(Vector2(32, 48))
	assert_float(brush.get_pixel_rect(16).size.x).is_equal(32.0)
	assert_bool(brush.is_grid_aligned(16)).is_true()

	brush.tile_size = 16
	assert_vector(brush.get_grid_position()).is_equal(Vector2i(3, 2))
	assert_vector(brush.get_pixel_size()).is_equal(Vector2(32, 48))
	assert_bool(brush.is_grid_aligned()).is_true()


# ── SemanticBrush geometry ───────────────────────────────────────────


func test_semantic_brush_grid_conversion_with_fractions() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(tile_size + 0.7, tile_size * 2.0 + 0.2)
	assert_vector(brush.get_grid_position()).is_equal(Vector2i(1, 2))


func test_semantic_brush_size_clamping_with_zero_or_negative() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.size = Vector2i(0, -5)
	assert_vector(brush.size).is_equal(Vector2i(1, 1))


func test_semantic_brush_pixel_size_and_position() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(tile_size, tile_size * 2)
	brush.size = Vector2i(2, 3)
	assert_vector(brush.get_pixel_position()).is_equal(Vector2(tile_size, tile_size * 2))
	assert_vector(brush.get_pixel_size()).is_equal(Vector2(tile_size * 2, tile_size * 3))


func test_semantic_brush_grid_position_with_negative_coordinates() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(-tile_size - 0.5, 0)
	assert_vector(brush.get_grid_position()).is_equal(Vector2i(-1, 0))


func test_semantic_brush_grid_position_at_origin() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2.ZERO
	assert_vector(brush.get_grid_position()).is_equal(Vector2i(0, 0))


func test_semantic_brush_grid_position_large_coordinates() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(tile_size * 30, tile_size * 20)
	assert_vector(brush.get_grid_position()).is_equal(Vector2i(30, 20))


func test_semantic_brush_pixel_rect_origin_is_zero() -> void:
	var brush = auto_free(PlatformBrush.new())
	var rect = brush.get_pixel_rect()
	assert_float(rect.position.x).is_equal(0.0)
	assert_float(rect.position.y).is_equal(0.0)


func test_semantic_brush_pixel_position_forwards_node_position() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(100, 200)
	assert_vector(brush.get_pixel_position()).is_equal(Vector2(100, 200))


# ── Outline colour resolution ────────────────────────────────────────


func test_semantic_brush_outline_color_resolution() -> void:
	var brush = auto_free(SemanticBrush.new())

	# Default (valid, not selected, enabled)
	brush.selected = false
	brush.enabled = true
	brush.position = Vector2(0, 0)
	assert_that(brush._resolve_outline_color()).is_equal(Color.WHITE)

	# Selected overrides default
	brush.selected = true
	assert_that(brush._resolve_outline_color()).is_equal(Color.WHITE)

	# Invalid (unaligned position) overrides selected
	brush.position = Vector2(10, 10)
	assert_that(brush._resolve_outline_color()).is_equal(Color.RED)

	# Disabled overrides everything
	brush.enabled = false
	assert_that(brush._resolve_outline_color()).is_equal(Color.DIM_GRAY)


func test_semantic_brush_outline_color_valid_and_not_selected() -> void:
	var tile_size := World.settings.tile_size
	var brush = auto_free(SemanticBrush.new())
	brush.enabled = true
	brush.selected = false
	brush.position = Vector2(tile_size, tile_size * 2)
	assert_that(brush._resolve_outline_color()).is_equal(Color.WHITE)


func test_semantic_brush_outline_color_disabled_takes_highest_priority() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.enabled = false
	brush.selected = true
	brush.position = Vector2(10, 10)
	assert_that(brush._resolve_outline_color()).is_equal(Color.DIM_GRAY)


# ── Outline width ────────────────────────────────────────────────────


func test_semantic_brush_outline_width() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.selected = true
	assert_float(brush.get_outline_width()).is_equal(3.0)
	brush.selected = false
	assert_float(brush.get_outline_width()).is_equal(2.0)


# ── Parameterized: Brush label formatting ──────────────────────────


func test_brush_label_formatting(
	initial_size: Vector2i,
	initial_traits: int,
	expected_label: String,
	_test_parameters := [
		[Vector2i(3, 2), 0, "3x2"],
		[Vector2i.ZERO, 0, "1x1"],
		[Vector2i(2, 1), PlatformBrush.Trait.ONE_WAY, "2x1\nOne Way"],
		[Vector2i(4, 1), PlatformBrush.Trait.BREAKABLE, "4x1\nBreakable"],
		[
			Vector2i(2, 2),
			PlatformBrush.Trait.ONE_WAY | PlatformBrush.Trait.BREAKABLE,
			"2x2\nOne Way\nBreakable"
		]
	]
) -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.size = initial_size
	brush.traits = initial_traits
	assert_str(brush.get_label()).is_equal(expected_label)


# ── Parameterized: Validation ───────────────────────────────────────


func _grid_alignment_cases() -> Array[Dictionary]:
	var tile_size := World.settings.tile_size
	return [
		{"position": Vector2(tile_size * 2, tile_size * 3), "aligned": true},
		{"position": Vector2(tile_size * 2 + 1, tile_size * 3), "aligned": false},
		{"position": Vector2.ZERO, "aligned": true},
		{"position": Vector2(tile_size, tile_size * 3), "aligned": true},
		{"position": Vector2(tile_size * 0.5, tile_size), "aligned": false},
		{"position": Vector2(-tile_size * 2 + 1, tile_size), "aligned": false},
		{"position": Vector2(-tile_size, -tile_size * 2), "aligned": true}
	]


func test_is_valid_brush() -> void:
	for case in _grid_alignment_cases():
		var brush = auto_free(SemanticBrush.new())
		brush.position = case["position"]
		assert_bool(brush.is_valid_brush()) \
			.override_failure_message(
				"is_valid_brush(%s) expected %s" % [case["position"], case["aligned"]]
			) \
			.is_equal(case["aligned"])


# ── is_grid_aligned (public, delegates into is_valid_brush) ──────────


func test_is_grid_aligned() -> void:
	for case in _grid_alignment_cases():
		var brush = auto_free(SemanticBrush.new())
		brush.position = case["position"]
		assert_bool(brush.is_grid_aligned()) \
			.override_failure_message(
				"is_grid_aligned(%s) expected %s" % [case["position"], case["aligned"]]
			) \
			.is_equal(case["aligned"])
