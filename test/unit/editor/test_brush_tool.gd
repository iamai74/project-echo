# gdlint:ignore=max-public-methods
## BrushTool unit tests.
##
## Verifies instantiation, identification, brush type management, can_create
## checks, type-to-class mapping, grid-snapping logic, headless safety, and
## placement preview behavior (fill color, early returns). Viewport placement,
## undo/redo, and overlay drawing require a live `EditorInterface` and are
## verified manually, not headless.
extends GdUnitTestSuite


class _CustomTrapBrush:
	extends SemanticBrush

	func get_brush_type() -> BrushType:
		return BrushType.CUSTOM


var _brush_tool: BrushTool = null
var _context: ToolContext = null
var _dummy_control: Control = null


func before_test() -> void:
	BrushRegistry.init()
	_context = _make_headless_context()
	_brush_tool = BrushTool.new()
	_brush_tool.enter(_context)


func after_test() -> void:
	if _dummy_control != null:
		_dummy_control.free()
		_dummy_control = null
	_brush_tool = null
	_context = null
	BrushRegistry.reset()


# --- Instantiation ---

func test_instantiates_as_refcounted_and_tool() -> void:
	var tool = auto_free(BrushTool.new())

	assert_object(tool).is_not_null()
	assert_bool(tool is BrushTool).is_true()
	assert_bool(tool is Tool).is_true()
	assert_bool(tool is RefCounted).is_true()


# --- Identification ---

func test_get_id_returns_brush_tool() -> void:
	assert_str(_brush_tool.get_id()).is_equal("brush_tool")


func test_get_name_returns_brush() -> void:
	assert_str(_brush_tool.get_name()).is_equal("Brush")


# --- Brush type management ---

func test_set_brush_type_changes_current_brush_type() -> void:
	assert_int(_brush_tool.current_brush_type).is_equal(SemanticBrush.BrushType.PLATFORM)

	_brush_tool.set_brush_type(SemanticBrush.BrushType.WALL)
	assert_int(_brush_tool.current_brush_type).is_equal(SemanticBrush.BrushType.WALL)

	_brush_tool.set_brush_type(SemanticBrush.BrushType.BACKGROUND)
	assert_int(_brush_tool.current_brush_type).is_equal(SemanticBrush.BrushType.BACKGROUND)


func test_default_brush_type_is_platform() -> void:
	var fresh_tool = BrushTool.new()

	assert_int(fresh_tool.current_brush_type).is_equal(SemanticBrush.BrushType.PLATFORM)


# --- can_create ---

func test_can_create_platform_returns_true() -> void:
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.PLATFORM)).is_true()


func test_can_create_wall_returns_true() -> void:
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.WALL)).is_true()


func test_can_create_background_returns_true() -> void:
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.BACKGROUND)).is_true()


func test_can_create_marker_returns_true() -> void:
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.MARKER)).is_true()


func test_can_create_connection_point_returns_true() -> void:
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.CONNECTION_POINT)).is_true()


func test_can_create_unknown_returns_false() -> void:
	# UNKNOWN has no concrete brush script, so it cannot be placed.
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.UNKNOWN)).is_false()


func test_can_create_respects_explicit_false() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()
	var original := registry.get_descriptor(SemanticBrush.BrushType.PLATFORM)

	var blocked := BrushDescriptor.new(
		SemanticBrush.BrushType.PLATFORM,
		"Platform Brush",
		BrushRegistry.CATEGORY_SPATIAL
	)
	blocked.can_create = false
	registry.register_brush_type(SemanticBrush.BrushType.PLATFORM, blocked)

	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.PLATFORM)).is_false()

	# Restore original descriptor.
	registry.register_brush_type(SemanticBrush.BrushType.PLATFORM, original)


# --- Type-to-class mapping ---

func test_brush_type_map_has_platform_script() -> void:
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.PLATFORM)).is_not_null()


func test_brush_type_map_has_wall_script() -> void:
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.WALL)).is_not_null()


func test_brush_type_map_has_background_script() -> void:
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.BACKGROUND)).is_not_null()


func test_brush_type_map_has_marker_script() -> void:
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.MARKER)).is_not_null()


func test_brush_type_map_has_connection_point_script() -> void:
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.CONNECTION_POINT)).is_not_null()


func test_brush_type_map_unknown_returns_null() -> void:
	# UNKNOWN is not mapped; only the five registered types are.
	assert_object(_brush_tool.get_brush_script(SemanticBrush.BrushType.UNKNOWN)).is_null()


## A registered descriptor script takes precedence over the addon's built-in
## brush, for both script resolution and the cached preview colour.
func test_get_brush_script_prefers_registered_descriptor_script() -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.PLATFORM,
		BrushDescriptor.new(
			SemanticBrush.BrushType.PLATFORM,
			"Custom Platform",
			BrushRegistry.CATEGORY_SPATIAL,
			BackgroundBrush,
			"custom-platform"
		)
	)

	var resolved: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.PLATFORM)
	assert_bool(resolved == BackgroundBrush).is_true()

	_brush_tool.set_brush_type(SemanticBrush.BrushType.PLATFORM)
	var color: Color = _brush_tool.get_preview_fill_color()
	# BackgroundBrush.get_fill_color() is gray: equal R/G/B components.
	assert_float(color.r).is_equal(color.g)
	assert_float(color.g).is_equal(color.b)


# --- Descriptor-first script resolution ---

## A registered descriptor script is returned for a custom `CUSTOM` type.
func test_get_brush_script_returns_custom_script_for_custom_type() -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.CUSTOM,
		BrushDescriptor.new(
			SemanticBrush.BrushType.CUSTOM,
			"Custom Brush",
			BrushRegistry.CATEGORY_SPATIAL,
			WallBrush,
			"custom-brush"
		)
	)

	var resolved: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.CUSTOM)
	assert_bool(resolved == WallBrush).is_true()


## Without a registered script, a built-in type resolves to its addon class.
func test_get_brush_script_platform_without_script_returns_platform_brush() -> void:
	var resolved: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.PLATFORM)
	assert_bool(resolved == PlatformBrush).is_true()


## An unregistered `CUSTOM` type with no script returns null.
func test_get_brush_script_unregistered_custom_returns_null() -> void:
	var resolved: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.CUSTOM)
	assert_object(resolved).is_null()


# --- Custom brush placement ---

## Selecting a registered custom id adopts its brush type and script.
func test_set_custom_brush_type_selects_registered_descriptor() -> void:
	_register_custom_trap()

	_brush_tool.set_custom_brush_type("my.trap")

	assert_str(_brush_tool.get_custom_brush_type_id()).is_equal("my.trap")
	assert_int(_brush_tool.get_brush_type()).is_equal(SemanticBrush.BrushType.CUSTOM)
	assert_bool(_brush_tool.can_create_current()).is_true()


## Selecting a built-in type clears the custom selection so the tool cannot
## place the previously selected custom brush.
func test_set_brush_type_clears_custom_selection() -> void:
	_register_custom_trap()
	_brush_tool.set_custom_brush_type("my.trap")

	_brush_tool.set_brush_type(SemanticBrush.BrushType.WALL)

	assert_str(_brush_tool.get_custom_brush_type_id()).is_equal("")
	assert_int(_brush_tool.get_brush_type()).is_equal(SemanticBrush.BrushType.WALL)


## An unregistered type id is rejected and keeps the previous selection.
func test_set_custom_brush_type_unknown_keeps_previous_selection() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.WALL)

	_brush_tool.set_custom_brush_type("missing.trap")

	assert_str(_brush_tool.get_custom_brush_type_id()).is_equal("")
	assert_int(_brush_tool.get_brush_type()).is_equal(SemanticBrush.BrushType.WALL)


## A custom descriptor script resolves by type id, not through the enum map.
func test_get_brush_script_by_type_id_returns_registered_script() -> void:
	_register_custom_trap()

	var resolved: Script = _brush_tool.get_brush_script_by_type_id("my.trap")
	assert_bool(resolved == _CustomTrapBrush).is_true()
	assert_object(_brush_tool.get_brush_script_by_type_id("missing.trap")).is_null()


## Placement stamps the selected custom type id on the instantiated brush.
func test_create_brush_instance_stamps_custom_type_id() -> void:
	_register_custom_trap()
	_brush_tool.set_custom_brush_type("my.trap")

	var brush: SemanticBrush = _brush_tool._create_brush_instance()
	auto_free(brush)

	assert_object(brush).is_not_null()
	assert_int(brush.get_brush_type()).is_equal(SemanticBrush.BrushType.CUSTOM)
	assert_str(brush.get_custom_type_id()).is_equal("my.trap")


## Built-in placement leaves the custom type id empty.
func test_create_brush_instance_without_custom_id_is_empty() -> void:
	var brush: SemanticBrush = _brush_tool._create_brush_instance()
	auto_free(brush)

	assert_object(brush).is_not_null()
	assert_str(brush.get_custom_type_id()).is_equal("")


## A custom descriptor whose script is missing cannot be created.
func test_can_create_custom_requires_script() -> void:
	BrushRegistry.get_registry().register_custom_brush(
		"my.trap",
		BrushDescriptor.new(
			SemanticBrush.BrushType.CUSTOM,
			"Trap",
			BrushRegistry.CATEGORY_SPATIAL,
			null,
			"my.trap"
		)
	)

	assert_bool(_brush_tool.can_create_custom("my.trap")).is_false()


func _register_custom_trap() -> void:
	BrushRegistry.get_registry().register_custom_brush(
		"my.trap",
		BrushDescriptor.new(
			SemanticBrush.BrushType.CUSTOM,
			"Trap",
			BrushRegistry.CATEGORY_SPATIAL,
			_CustomTrapBrush,
			"my.trap"
		)
	)


# --- Grid snapping ---

func test_snap_position_snaps_when_enabled() -> void:
	var snapped: Vector2 = _brush_tool._snap_position(Vector2(50.0, 30.0))

	# With the default cell size (World.settings.tile_size = 32), 50 -> 64, 30 -> 32.
	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_returns_exact_when_aligned() -> void:
	var snapped: Vector2 = _brush_tool._snap_position(Vector2(64.0, 32.0))

	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_unchanged_when_disabled() -> void:
	_context.editor_config.set_snap_enabled(false)
	var result: Vector2 = _brush_tool._snap_position(Vector2(50.0, 30.0))

	# Restore snap for other tests.
	_context.editor_config.set_snap_enabled(true)

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


# --- Headless safety ---

func test_left_click_returns_false_without_editor_interface() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# editor_interface is null in headless context; placement is skipped.
	assert_bool(_brush_tool.process_input(event)).is_false()


func test_unhandled_event_returns_false() -> void:
	var event := InputEventAction.new()
	event.action = "ui_accept"

	assert_bool(_brush_tool.process_input(event)).is_false()


func test_right_click_returns_false() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = Vector2.ZERO

	assert_bool(_brush_tool.process_input(event)).is_false()


# --- Lifecycle ---

func test_exit_clears_preview_state() -> void:
	_brush_tool.exit()

	assert_bool(_brush_tool.get_last_mouse_world_pos() == Vector2.ZERO).is_true()


## Placement stays enabled after a click so the user can place more than one
## brush without switching tools.
func test_placement_stays_enabled_after_click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	_brush_tool.process_input(event)

	assert_bool(_brush_tool._is_placing).is_true()


## Deactivating the tool disables placement; reactivating enables it again.
func test_placement_toggles_with_tool_activation() -> void:
	_brush_tool.exit()
	assert_bool(_brush_tool._is_placing).is_false()

	_brush_tool.enter(_context)
	assert_bool(_brush_tool._is_placing).is_true()


# --- Preview fill color ---

func test_preview_fill_color_platform_is_blue() -> void:
	var color: Color = _brush_tool.get_preview_fill_color()

	# PlatformBrush.get_fill_color() returns Color.BLUE: (0, 0, 1, 1)
	assert_float(color.r).is_equal(0.0)
	assert_float(color.g).is_equal(0.0)
	assert_float(color.b).is_equal(1.0)


func test_preview_fill_color_wall_is_dark_green() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.WALL)
	var color: Color = _brush_tool.get_preview_fill_color()

	assert_float(color.r).is_less(color.g)
	assert_float(color.g).is_greater(color.b)


func test_preview_fill_color_background_is_gray() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.BACKGROUND)
	var color: Color = _brush_tool.get_preview_fill_color()

	# Color.GRAY has equal R/G/B components
	assert_float(color.r).is_equal(color.g)
	assert_float(color.g).is_equal(color.b)


func test_preview_fill_color_marker_is_semi_transparent() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.MARKER)
	var color: Color = _brush_tool.get_preview_fill_color()

	# MarkerBrush uses FILL_ALPHA = 0.3
	assert_float(color.a).is_less(0.5)
	assert_float(color.a).is_greater(0.0)


func test_preview_fill_color_updates_on_brush_type_change() -> void:
	# Start with Platform (blue).
	_brush_tool.set_brush_type(SemanticBrush.BrushType.PLATFORM)
	var blue_color: Color = _brush_tool.get_preview_fill_color()
	assert_float(blue_color.b).is_greater(blue_color.r)

	# Switch to Wall (dark green).
	_brush_tool.set_brush_type(SemanticBrush.BrushType.WALL)
	var green_color: Color = _brush_tool.get_preview_fill_color()
	assert_float(green_color.g).is_greater(green_color.b)


# --- Preview early returns ---

func test_draw_over_viewport_early_returns_when_preview_disabled() -> void:
	_context.editor_config.set_preview_visible(false)

	# Should not throw or error even with no scene root.
	_brush_tool.draw_over_viewport(_dummy_viewport_control())

	# Restore for other tests.
	_context.editor_config.set_preview_visible(true)


func test_draw_over_viewport_early_returns_when_no_edited_scene_root() -> void:
	# _make_headless_context creates a context with null current_scene_root.
	# draw_over_viewport should return early without error.
	_brush_tool.draw_over_viewport(_dummy_viewport_control())


func test_draw_over_viewport_early_returns_when_not_placing() -> void:
	_brush_tool.exit()

	# Should not throw or error when placement is inactive.
	_brush_tool.draw_over_viewport(_dummy_viewport_control())


# --- Constraint violation ---

func test_constraint_not_violated_for_platform() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.PLATFORM)
	# PlatformBrush has no inherent size constraint.
	# We verify the preview fill color is blue (0,0,1) — not warning orange.
	var color: Color = _brush_tool.get_preview_fill_color()
	assert_float(color.r).is_equal(0.0)
	assert_float(color.b).is_equal(1.0)


func test_constraint_not_violated_for_marker_at_default_size() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.MARKER)
	# MarkerBrush default size is 1x1; no violation expected.
	var size: Vector2i = _brush_tool.get_preview_brush_size()
	assert_int(size.x).is_equal(1)
	assert_int(size.y).is_equal(1)


# --- Regression: MarkerBrush placement ---

## Stage 6 introduced MarkerBrush support. These tests confirm BrushTool
## resolves and handles MarkerBrush correctly through the descriptor mapping.

func test_brush_type_map_marker_resolves_to_marker_brush_script() -> void:
	var script: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.MARKER)

	assert_object(script).is_not_null()
	# Instantiate to confirm it is a MarkerBrush.
	var instance: MarkerBrush = script.new() as MarkerBrush
	assert_object(instance).is_not_null()
	assert_bool(instance is MarkerBrush).is_true()
	instance.free()


func test_marker_brush_preview_fill_color_is_semi_transparent_orange() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.MARKER)
	var color: Color = _brush_tool.get_preview_fill_color()

	# MarkerBrush defaults to ENEMY_SPAWN (orange) with FILL_ALPHA = 0.3.
	assert_float(color.a).is_less(0.5)
	assert_float(color.a).is_greater(0.0)
	# Orange: R > G and R > B
	assert_float(color.r).is_greater(color.g)
	assert_float(color.r).is_greater(color.b)


func test_marker_brush_fill_color_enemy_spawn_is_orange() -> void:
	var brush := MarkerBrush.new()
	brush.marker_type = MarkerType.Value.ENEMY_SPAWN
	var fill: Color = brush.get_fill_color()
	var outline: Color = brush.get_outline_color()

	# Orange: (1, 0.5, 0, 1) — R is max
	assert_float(fill.r).is_greater(fill.g)
	assert_float(fill.r).is_greater(fill.b)
	assert_float(outline.r).is_equal(fill.r)
	brush.free()


func test_marker_brush_fill_color_loot_spawn_is_gold() -> void:
	var brush := MarkerBrush.new()
	brush.marker_type = MarkerType.Value.LOOT_SPAWN
	var fill: Color = brush.get_fill_color()

	# Gold is a warm yellow: R and G are high and close, B is low.
	assert_float(fill.r).is_greater(fill.b)
	assert_float(fill.g).is_greater(fill.b)
	brush.free()


func test_marker_brush_fill_color_checkpoint_is_cyan() -> void:
	var brush := MarkerBrush.new()
	brush.marker_type = MarkerType.Value.CHECKPOINT
	var fill: Color = brush.get_fill_color()

	# Cyan: (0, 1, 1, 1) — G and B are max, R is zero.
	assert_float(fill.r).is_equal(0.0)
	assert_float(fill.g).is_equal(1.0)
	assert_float(fill.b).is_equal(1.0)
	brush.free()


func test_marker_brush_fill_alpha_is_constant() -> void:
	# Every marker type uses the same FILL_ALPHA = 0.3.
	for mt in [MarkerType.Value.ENEMY_SPAWN, MarkerType.Value.LOOT_SPAWN, MarkerType.Value.CHECKPOINT]:
		var brush := MarkerBrush.new()
		brush.marker_type = mt
		var fill: Color = brush.get_fill_color()
		assert_float(fill.a).is_less(0.5)
		assert_float(fill.a).is_greater(0.0)
		brush.free()


# --- Regression: ConnectionPointBrush placement ---

## Stage 7 adds connection-point editing. These tests confirm BrushTool
## still resolves and handles ConnectionPointBrush through the descriptor mapping.

func test_brush_type_map_connection_point_resolves_to_connection_point_brush_script() -> void:
	var script: Script = _brush_tool.get_brush_script(SemanticBrush.BrushType.CONNECTION_POINT)

	assert_object(script).is_not_null()
	# Instantiate to confirm it is a ConnectionPointBrush.
	var instance: ConnectionPointBrush = script.new() as ConnectionPointBrush
	assert_object(instance).is_not_null()
	assert_bool(instance is ConnectionPointBrush).is_true()
	assert_int(instance.get_brush_type()).is_equal(SemanticBrush.BrushType.CONNECTION_POINT)
	instance.free()


func test_set_brush_type_connection_point_updates_current_type() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.CONNECTION_POINT)

	assert_int(_brush_tool.get_brush_type()).is_equal(SemanticBrush.BrushType.CONNECTION_POINT)
	assert_bool(_brush_tool.can_create(SemanticBrush.BrushType.CONNECTION_POINT)).is_true()


func test_connection_point_preview_fill_color_is_semi_transparent_cyan() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.CONNECTION_POINT)
	var color: Color = _brush_tool.get_preview_fill_color()

	# ConnectionPointBrush uses Color.CYAN with a 0.3 fill alpha.
	assert_float(color.r).is_equal(0.0)
	assert_float(color.g).is_equal(1.0)
	assert_float(color.b).is_equal(1.0)
	assert_float(color.a).is_less(0.5)
	assert_float(color.a).is_greater(0.0)


func test_connection_point_preview_brush_size_is_default() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.CONNECTION_POINT)
	var size: Vector2i = _brush_tool.get_preview_brush_size()

	assert_int(size.x).is_equal(1)
	assert_int(size.y).is_equal(1)


func test_connection_point_constraint_not_violated_at_default_size() -> void:
	_brush_tool.set_brush_type(SemanticBrush.BrushType.CONNECTION_POINT)

	assert_bool(_brush_tool._is_constraint_violated()).is_false()


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)


## Return a bare Control for use as a viewport_control mock.
##
## In headless mode `draw_over_viewport()` returns early before any draw calls
## are made, so a real viewport control is not required.
func _dummy_viewport_control() -> Control:
	_dummy_control = Control.new()
	return _dummy_control
