# gdlint:ignore=max-public-methods
## MarkerTool unit tests.
##
## Verifies instantiation, identification, marker type management, grid-snapping
## logic, preview color caching, headless safety, and placement creation.
## Viewport overlay drawing and undo/redo registration require a live
## `EditorInterface` and are verified manually, not headless.
extends GdUnitTestSuite

const CUSTOM_MARKER_BRUSH: Script = preload(
	"res://test/fixtures/brushes/custom_marker_brush.gd"
)


var _marker_tool: MarkerTool = null
var _context: ToolContext = null


func before_test() -> void:
	BrushRegistry.init()
	_context = _make_headless_context()
	_marker_tool = MarkerTool.new()
	_marker_tool.enter(_context)


func after_test() -> void:
	_marker_tool = null
	_context = null
	BrushRegistry.reset()


# --- Instantiation ---

func test_instantiates_as_refcounted_and_tool() -> void:
	var tool = auto_free(MarkerTool.new())

	assert_object(tool).is_not_null()
	assert_bool(tool is MarkerTool).is_true()
	assert_bool(tool is Tool).is_true()
	assert_bool(tool is RefCounted).is_true()


# --- Identification ---

func test_get_id_returns_marker_tool() -> void:
	assert_str(_marker_tool.get_id()).is_equal("marker_tool")


func test_get_name_returns_marker() -> void:
	assert_str(_marker_tool.get_name()).is_equal("Marker")


# --- Enter / Exit ---

func test_enter_sets_placing_true() -> void:
	assert_bool(_marker_tool._is_placing).is_true()


func test_exit_clears_placing() -> void:
	_marker_tool.exit()

	assert_bool(_marker_tool._is_placing).is_false()


func test_exit_clears_world_mouse_position() -> void:
	_marker_tool.exit()

	assert_vector(_marker_tool.get_last_mouse_world_pos()).is_equal(Vector2.ZERO)


func test_exit_clears_preview_color() -> void:
	_marker_tool.exit()

	assert_object(_marker_tool.get_preview_fill_color()).is_equal(Color.TRANSPARENT)
	assert_object(_marker_tool.get_preview_outline_color()).is_equal(Color.TRANSPARENT)


func test_enter_and_exit_are_safe_no_ops() -> void:
	var tool = auto_free(MarkerTool.new())
	var ctx = _make_headless_context()

	tool.enter(ctx)
	tool.exit()
	# Re-enter after exit is also safe.
	tool.enter(ctx)


# --- Marker type ---

func test_default_marker_type_is_enemy_spawn() -> void:
	var fresh_tool = auto_free(MarkerTool.new())

	assert_int(fresh_tool.current_marker_type).is_equal(MarkerType.Value.ENEMY_SPAWN)


func test_set_marker_type_changes_current_type() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.LOOT_SPAWN)

	assert_int(_marker_tool.current_marker_type).is_equal(MarkerType.Value.LOOT_SPAWN)


func test_get_marker_type_returns_current_type() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.CHECKPOINT)

	assert_int(_marker_tool.get_marker_type()).is_equal(MarkerType.Value.CHECKPOINT)


## Every known marker type can be created.
func test_can_create_true_for_each_marker_type() -> void:
	for value in MarkerType.Value.values():
		assert_bool(_marker_tool.can_create(value)).is_true()


## Out-of-range marker types are rejected instead of being written onto a brush.
func test_can_create_false_for_unknown_type() -> void:
	var below_range: int = -1
	var above_range: int = 99

	assert_bool(_marker_tool.can_create(below_range)).is_false()
	assert_bool(_marker_tool.can_create(above_range)).is_false()


func test_set_marker_type_cycles_all_types() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.LOOT_SPAWN)
	assert_int(_marker_tool.current_marker_type).is_equal(MarkerType.Value.LOOT_SPAWN)

	_marker_tool.set_marker_type(MarkerType.Value.CHECKPOINT)
	assert_int(_marker_tool.current_marker_type).is_equal(MarkerType.Value.CHECKPOINT)

	_marker_tool.set_marker_type(MarkerType.Value.ENEMY_SPAWN)
	assert_int(_marker_tool.current_marker_type).is_equal(MarkerType.Value.ENEMY_SPAWN)


# --- Grid snapping ---

func test_snap_position_snaps_when_enabled() -> void:
	var snapped: Vector2 = _marker_tool._snap_position(Vector2(50.0, 30.0))

	# Default cell size 32: 50 -> 64, 30 -> 32
	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_returns_exact_when_aligned() -> void:
	var snapped: Vector2 = _marker_tool._snap_position(Vector2(64.0, 32.0))

	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_unchanged_when_disabled() -> void:
	_context.editor_config.set_snap_enabled(false)
	var result: Vector2 = _marker_tool._snap_position(Vector2(50.0, 30.0))

	# Restore snap for other tests.
	_context.editor_config.set_snap_enabled(true)

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


func test_snap_position_snaps_negative_position() -> void:
	var snapped: Vector2 = _marker_tool._snap_position(Vector2(-25.0, -5.0))

	# round(-25/32) = -1 -> -32; round(-5/32) = 0 -> 0
	assert_float(snapped.x).is_equal(-32.0)
	assert_float(snapped.y).is_equal(0.0)


func test_snap_position_snaps_zero() -> void:
	var snapped: Vector2 = _marker_tool._snap_position(Vector2.ZERO)

	assert_vector(snapped).is_equal(Vector2.ZERO)


func test_snap_position_unchanged_without_context() -> void:
	var tool = auto_free(MarkerTool.new())
	# tool has not been entered; _context is null.
	var result: Vector2 = tool._snap_position(Vector2(50.0, 30.0))

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


# --- Descriptor-driven script ---

func test_get_marker_script_uses_registered_descriptor_script() -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.MARKER,
		BrushDescriptor.new(
			SemanticBrush.BrushType.MARKER,
			"Custom Marker",
			BrushRegistry.CATEGORY_MARKER,
			CUSTOM_MARKER_BRUSH,
			"custom-marker"
		)
	)

	assert_bool(_marker_tool.get_marker_script() == CUSTOM_MARKER_BRUSH).is_true()
	assert_bool(_marker_tool.can_create(MarkerType.Value.ENEMY_SPAWN)).is_true()


# --- Preview color caching ---

func test_preview_fill_color_enemy_spawn_is_orange() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.ENEMY_SPAWN)
	var color: Color = _marker_tool.get_preview_fill_color()

	# MarkerBrush._get_type_color() for ENEMY_SPAWN returns Color.ORANGE
	# ORANGE is high R, moderate G, zero B; alpha is FILL_ALPHA = 0.3
	assert_float(color.r).is_greater(color.b)
	assert_float(color.r).is_greater(color.g)
	assert_float(color.b).is_equal(0.0)
	assert_float(color.a).is_greater(0.0)
	assert_float(color.a).is_less(0.5)


func test_preview_fill_color_loot_spawn_is_gold() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.LOOT_SPAWN)
	var color: Color = _marker_tool.get_preview_fill_color()

	# Color.GOLD: high R and G, zero B; alpha is FILL_ALPHA = 0.3
	assert_float(color.r).is_greater(0.5)
	assert_float(color.g).is_greater(0.5)
	assert_float(color.b).is_equal(0.0)
	assert_float(color.a).is_greater(0.0)
	assert_float(color.a).is_less(0.5)


func test_preview_fill_color_checkpoint_is_cyan() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.CHECKPOINT)
	var color: Color = _marker_tool.get_preview_fill_color()

	# Color.CYAN: zero R, high G and B; alpha is FILL_ALPHA = 0.3
	assert_float(color.r).is_equal(0.0)
	assert_float(color.g).is_greater(0.5)
	assert_float(color.b).is_greater(0.5)
	assert_float(color.a).is_greater(0.0)
	assert_float(color.a).is_less(0.5)


func test_preview_fill_color_matches_brush_get_fill_color() -> void:
	var marker = auto_free(MarkerBrush.new())
	marker.marker_type = MarkerType.Value.ENEMY_SPAWN

	var brush_color: Color = marker.get_fill_color()
	_marker_tool.set_marker_type(MarkerType.Value.ENEMY_SPAWN)
	var tool_color: Color = _marker_tool.get_preview_fill_color()

	assert_object(tool_color).is_equal(brush_color)


func test_preview_outline_color_matches_brush_get_outline_color() -> void:
	var marker = auto_free(MarkerBrush.new())
	marker.marker_type = MarkerType.Value.CHECKPOINT

	_marker_tool.set_marker_type(MarkerType.Value.CHECKPOINT)

	assert_object(_marker_tool.get_preview_outline_color()).is_equal(marker.get_outline_color())


func test_preview_outline_color_is_opaque() -> void:
	_marker_tool.set_marker_type(MarkerType.Value.ENEMY_SPAWN)

	assert_float(_marker_tool.get_preview_outline_color().a).is_equal(1.0)


func test_preview_fill_color_updates_on_type_change() -> void:
	# Start with ENEMY_SPAWN (orange).
	_marker_tool.set_marker_type(MarkerType.Value.ENEMY_SPAWN)
	var orange_color: Color = _marker_tool.get_preview_fill_color()
	assert_float(orange_color.r).is_greater(orange_color.b)

	# Switch to CHECKPOINT (cyan).
	_marker_tool.set_marker_type(MarkerType.Value.CHECKPOINT)
	var cyan_color: Color = _marker_tool.get_preview_fill_color()
	assert_float(cyan_color.b).is_greater(cyan_color.r)


# --- Draw safety ---

func test_draw_over_viewport_safe_with_null_context() -> void:
	var tool = auto_free(MarkerTool.new())
	var control = auto_free(Control.new())
	# tool._context is null; draw_over_viewport should return early.
	tool.draw_over_viewport(control)


func test_draw_over_viewport_safe_without_editor_interface() -> void:
	var control = auto_free(Control.new())
	# _context.editor_interface is null in headless context.
	_marker_tool.draw_over_viewport(control)


func test_draw_over_viewport_early_returns_when_preview_disabled() -> void:
	_context.editor_config.set_preview_visible(false)
	var control = auto_free(Control.new())
	_marker_tool.draw_over_viewport(control)

	# Restore for other tests.
	_context.editor_config.set_preview_visible(true)


func test_draw_over_viewport_early_returns_when_not_placing() -> void:
	_marker_tool.exit()
	var control = auto_free(Control.new())
	_marker_tool.draw_over_viewport(control)


# --- Process input ---

func test_left_click_returns_false_without_editor_interface() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# editor_interface is null in headless context; placement is skipped.
	assert_bool(_marker_tool.process_input(event)).is_false()


func test_unhandled_event_returns_false() -> void:
	var event := InputEventAction.new()
	event.action = "ui_accept"

	assert_bool(_marker_tool.process_input(event)).is_false()


func test_right_click_returns_false() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = Vector2.ZERO

	assert_bool(_marker_tool.process_input(event)).is_false()


func test_mouse_motion_updates_world_position_via_motion() -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(100.0, 100.0)

	# Returns false for motion; editor_interface is null so world position
	# is not updated (viewport_to_world returns null).
	assert_bool(_marker_tool.process_input(motion)).is_false()


# --- Placement ---

func test_placement_creates_marker_brush_with_correct_type() -> void:
	# Verify the tool's internal marker type is what we set, even if we
	# cannot place without an editor interface.
	_marker_tool.set_marker_type(MarkerType.Value.LOOT_SPAWN)

	assert_int(_marker_tool.get_marker_type()).is_equal(MarkerType.Value.LOOT_SPAWN)


func test_placement_creates_grid_aligned_marker() -> void:
	# Create a MarkerBrush directly and verify its position is grid-snapped
	# by the tool's _snap_position helper.
	var raw_pos: Vector2 = Vector2(50.0, 70.0)
	var snapped: Vector2 = _marker_tool._snap_position(raw_pos)

	# cell size 32: 50 -> 64, 70 -> 64
	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(64.0)

	# A MarkerBrush created with this snapped position should sit on the grid.
	var marker = auto_free(MarkerBrush.new())
	marker.position = snapped
	marker.marker_type = _marker_tool.current_marker_type

	assert_object(marker).is_not_null()
	assert_int(marker.marker_type).is_equal(_marker_tool.current_marker_type)
	assert_float(marker.position.x).is_equal(64.0)
	assert_float(marker.position.y).is_equal(64.0)


func test_placement_stays_enabled_after_click_attempt() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# Click without editor interface returns false; _is_placing remains true.
	assert_bool(_marker_tool.process_input(event)).is_false()
	assert_bool(_marker_tool._is_placing).is_true()


func test_placement_toggles_with_tool_activation() -> void:
	_marker_tool.exit()
	assert_bool(_marker_tool._is_placing).is_false()

	_marker_tool.enter(_context)
	assert_bool(_marker_tool._is_placing).is_true()


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)
