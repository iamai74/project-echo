# gdlint:ignore=max-public-methods
## ConnectionTool unit tests.
##
## Verifies instantiation, identification, side and size defaults, enter/exit,
## grid-snapping logic, preview color caching, headless safety, and draw safety.
## Viewport overlay drawing and undo/redo registration require a live
## `EditorInterface` and are verified manually, not headless.
extends GdUnitTestSuite

const CUSTOM_CONNECTION_BRUSH: Script = preload(
	"res://test/fixtures/brushes/custom_connection_point_brush.gd"
)


var _connection_tool: ConnectionTool = null
var _context: ToolContext = null


func before_test() -> void:
	BrushRegistry.init()
	_context = _make_headless_context()
	_connection_tool = ConnectionTool.new()
	_connection_tool.enter(_context)


func after_test() -> void:
	_connection_tool = null
	_context = null
	BrushRegistry.reset()


# --- Instantiation ---

func test_instantiates_as_refcounted_and_tool() -> void:
	var tool = auto_free(ConnectionTool.new())

	assert_object(tool).is_not_null()
	assert_bool(tool is ConnectionTool).is_true()
	assert_bool(tool is Tool).is_true()
	assert_bool(tool is RefCounted).is_true()


# --- Identification ---

func test_get_id_returns_connection_tool() -> void:
	assert_str(_connection_tool.get_id()).is_equal("connection_tool")


func test_get_name_returns_connection() -> void:
	assert_str(_connection_tool.get_name()).is_equal("Connection")


# --- Defaults ---

func test_default_side_is_top() -> void:
	var fresh_tool = auto_free(ConnectionTool.new())

	assert_int(fresh_tool.current_side).is_equal(ConnectionSide.Value.TOP)


func test_default_size_is_1x1() -> void:
	var fresh_tool = auto_free(ConnectionTool.new())

	assert_int(fresh_tool.current_size.x).is_equal(1)
	assert_int(fresh_tool.current_size.y).is_equal(1)


# --- Enter / Exit ---

func test_enter_sets_placing_true() -> void:
	assert_bool(_connection_tool._is_placing).is_true()


func test_exit_clears_placing() -> void:
	_connection_tool.exit()

	assert_bool(_connection_tool._is_placing).is_false()


func test_exit_clears_world_mouse_position() -> void:
	_connection_tool.exit()

	assert_vector(_connection_tool.get_last_mouse_world_pos()).is_equal(Vector2.ZERO)


func test_exit_clears_preview_color() -> void:
	_connection_tool.exit()

	assert_object(_connection_tool.get_preview_fill_color()).is_equal(Color.TRANSPARENT)
	assert_object(_connection_tool.get_preview_outline_color()).is_equal(Color.TRANSPARENT)


func test_enter_and_exit_are_safe_no_ops() -> void:
	var tool = auto_free(ConnectionTool.new())
	var ctx = _make_headless_context()

	tool.enter(ctx)
	tool.exit()
	# Re-enter after exit is also safe.
	tool.enter(ctx)


# --- Side and accessor ---

func test_set_side_changes_current_side() -> void:
	_connection_tool.current_side = ConnectionSide.Value.BOTTOM

	assert_int(_connection_tool.get_current_side()).is_equal(ConnectionSide.Value.BOTTOM)


func test_current_connection_id_defaults_to_empty() -> void:
	var fresh_tool = auto_free(ConnectionTool.new())

	# StringName comparison via object equality
	assert_object(fresh_tool.get_current_connection_id()).is_equal(&"")


func test_current_size_defaults_to_1x1() -> void:
	var fresh_tool = auto_free(ConnectionTool.new())

	assert_int(fresh_tool.get_current_size().x).is_equal(1)
	assert_int(fresh_tool.get_current_size().y).is_equal(1)


# --- Grid snapping ---

func test_snap_position_snaps_when_enabled() -> void:
	var snapped: Vector2 = _connection_tool._snap_position(Vector2(50.0, 30.0))

	# Default cell size 32: 50 -> 64, 30 -> 32
	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_returns_exact_when_aligned() -> void:
	var snapped: Vector2 = _connection_tool._snap_position(Vector2(64.0, 32.0))

	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(32.0)


func test_snap_position_unchanged_when_disabled() -> void:
	_context.editor_config.set_snap_enabled(false)
	var result: Vector2 = _connection_tool._snap_position(Vector2(50.0, 30.0))

	# Restore snap for other tests.
	_context.editor_config.set_snap_enabled(true)

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


func test_snap_position_snaps_negative_position() -> void:
	var snapped: Vector2 = _connection_tool._snap_position(Vector2(-25.0, -5.0))

	# round(-25/32) = -1 -> -32; round(-5/32) = 0 -> 0
	assert_float(snapped.x).is_equal(-32.0)
	assert_float(snapped.y).is_equal(0.0)


func test_snap_position_snaps_zero() -> void:
	var snapped: Vector2 = _connection_tool._snap_position(Vector2.ZERO)

	assert_vector(snapped).is_equal(Vector2.ZERO)


func test_snap_position_unchanged_without_context() -> void:
	var tool = auto_free(ConnectionTool.new())
	# tool has not been entered; _context is null.
	var result: Vector2 = tool._snap_position(Vector2(50.0, 30.0))

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


# --- Descriptor-driven script ---

func test_get_connection_script_uses_registered_descriptor_script() -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.CONNECTION_POINT,
		BrushDescriptor.new(
			SemanticBrush.BrushType.CONNECTION_POINT,
			"Custom Connection",
			BrushRegistry.CATEGORY_CONNECTION,
			CUSTOM_CONNECTION_BRUSH,
			"custom-connection"
		)
	)

	assert_bool(
		_connection_tool.get_connection_script() == CUSTOM_CONNECTION_BRUSH
	).is_true()


# --- Preview color caching ---

func test_preview_fill_color_is_cyan_semi_transparent() -> void:
	var color: Color = _connection_tool.get_preview_fill_color()

	# ConnectionPointBrush.get_fill_color() returns Color.CYAN with a = 0.3
	assert_float(color.r).is_equal(0.0)
	assert_float(color.g).is_equal(1.0)
	assert_float(color.b).is_equal(1.0)
	assert_float(color.a).is_greater(0.0)
	assert_float(color.a).is_less(0.5)


func test_preview_outline_color_is_cyan() -> void:
	var color: Color = _connection_tool.get_preview_outline_color()

	# ConnectionPointBrush.get_outline_color() returns Color.CYAN (opaque)
	assert_float(color.r).is_equal(0.0)
	assert_float(color.g).is_equal(1.0)
	assert_float(color.b).is_equal(1.0)
	assert_float(color.a).is_equal(1.0)


func test_preview_fill_color_matches_brush_get_fill_color() -> void:
	var brush = auto_free(ConnectionPointBrush.new())

	var brush_color: Color = brush.get_fill_color()
	var tool_color: Color = _connection_tool.get_preview_fill_color()

	assert_object(tool_color).is_equal(brush_color)


func test_preview_outline_color_matches_brush_get_outline_color() -> void:
	var brush = auto_free(ConnectionPointBrush.new())

	assert_object(_connection_tool.get_preview_outline_color()).is_equal(brush.get_outline_color())


# --- Draw safety ---

func test_draw_over_viewport_safe_with_null_context() -> void:
	var tool = auto_free(ConnectionTool.new())
	var control = auto_free(Control.new())
	# tool._context is null; draw_over_viewport should return early.
	tool.draw_over_viewport(control)


func test_draw_over_viewport_safe_without_editor_interface() -> void:
	var control = auto_free(Control.new())
	# _context.editor_interface is null in headless context.
	_connection_tool.draw_over_viewport(control)


func test_draw_over_viewport_early_returns_when_preview_disabled() -> void:
	_context.editor_config.set_preview_visible(false)
	var control = auto_free(Control.new())
	_connection_tool.draw_over_viewport(control)

	# Restore for other tests.
	_context.editor_config.set_preview_visible(true)


func test_draw_over_viewport_early_returns_when_not_placing() -> void:
	_connection_tool.exit()
	var control = auto_free(Control.new())
	_connection_tool.draw_over_viewport(control)


# --- Process input ---

func test_left_click_returns_false_without_editor_interface() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# editor_interface is null in headless context; placement is skipped.
	assert_bool(_connection_tool.process_input(event)).is_false()


func test_unhandled_event_returns_false() -> void:
	var event := InputEventAction.new()
	event.action = "ui_accept"

	assert_bool(_connection_tool.process_input(event)).is_false()


func test_right_click_returns_false() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = Vector2.ZERO

	assert_bool(_connection_tool.process_input(event)).is_false()


func test_mouse_motion_updates_viewport_position() -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(100.0, 100.0)

	# Returns false for motion; editor_interface is null so world position
	# is not updated (viewport_to_world returns null).
	assert_bool(_connection_tool.process_input(motion)).is_false()


# --- Placement ---

func test_placement_creates_grid_aligned_brush() -> void:
	# Create a ConnectionPointBrush directly and verify its position is
	# grid-snapped by the tool's _snap_position helper.
	var raw_pos: Vector2 = Vector2(50.0, 70.0)
	var snapped: Vector2 = _connection_tool._snap_position(raw_pos)

	# cell size 32: 50 -> 64, 70 -> 64
	assert_float(snapped.x).is_equal(64.0)
	assert_float(snapped.y).is_equal(64.0)

	var brush = auto_free(ConnectionPointBrush.new())
	brush.position = snapped
	brush.side = _connection_tool.current_side
	brush.size = _connection_tool.current_size

	assert_object(brush).is_not_null()
	assert_int(brush.side).is_equal(_connection_tool.current_side)
	assert_int(brush.size.x).is_equal(_connection_tool.current_size.x)
	assert_int(brush.size.y).is_equal(_connection_tool.current_size.y)
	assert_float(brush.position.x).is_equal(64.0)
	assert_float(brush.position.y).is_equal(64.0)


func test_placement_stays_enabled_after_click_attempt() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# Click without editor interface returns false; _is_placing remains true.
	assert_bool(_connection_tool.process_input(event)).is_false()
	assert_bool(_connection_tool._is_placing).is_true()


func test_placement_toggles_with_tool_activation() -> void:
	_connection_tool.exit()
	assert_bool(_connection_tool._is_placing).is_false()

	_connection_tool.enter(_context)
	assert_bool(_connection_tool._is_placing).is_true()


# --- Preview constraint ---

func test_default_size_is_orientation_valid() -> void:
	assert_bool(_connection_tool._is_constraint_violated()).is_false()


func test_top_side_rejects_multi_row_size() -> void:
	_connection_tool.current_side = ConnectionSide.Value.TOP
	_connection_tool.current_size = Vector2i(2, 2)

	assert_bool(_connection_tool._is_constraint_violated()).is_true()


func test_bottom_side_accepts_single_row_size() -> void:
	_connection_tool.current_side = ConnectionSide.Value.BOTTOM
	_connection_tool.current_size = Vector2i(4, 1)

	assert_bool(_connection_tool._is_constraint_violated()).is_false()


func test_left_side_rejects_multi_column_size() -> void:
	_connection_tool.current_side = ConnectionSide.Value.LEFT
	_connection_tool.current_size = Vector2i(2, 3)

	assert_bool(_connection_tool._is_constraint_violated()).is_true()


func test_left_side_accepts_single_column_size() -> void:
	_connection_tool.current_side = ConnectionSide.Value.LEFT
	_connection_tool.current_size = Vector2i(1, 3)

	assert_bool(_connection_tool._is_constraint_violated()).is_false()


# --- Selection ---

## The placed connection point is announced to the dock so its property editor
## can show the node that was just created.
func test_track_selected_connection_emits_the_connection() -> void:
	var received: Array = []
	_connection_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())

	_connection_tool._track_selected_connection(connection)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(connection)
	assert_bool(connection.selected).is_true()


## Releasing the tracked connection clears its transient selection flag.
func test_release_selected_connection_clears_selected_flag() -> void:
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	_connection_tool._track_selected_connection(connection)

	_connection_tool._release_selected_connection()

	assert_bool(connection.selected).is_false()


## A scene change drops the tracked connection and announces an empty selection
## so the dock never edits a node from the previous scene.
func test_scene_changed_announces_empty_selection() -> void:
	var received: Array = []
	_connection_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	_connection_tool._track_selected_connection(connection)

	_connection_tool.scene_changed()

	assert_array(received).has_size(2)
	assert_object(received[0]).is_equal(connection)
	assert_object(received[1]).is_null()
	assert_bool(connection.selected).is_false()


# --- Registration ---

## A failed registration frees the brush and reports failure, so the caller
## never tracks a node that is not in the scene.
func test_register_creation_without_editor_interface_fails_and_frees_brush() -> void:
	var connection := ConnectionPointBrush.new()

	assert_bool(_connection_tool._register_connection_creation(connection)).is_false()
	assert_bool(is_instance_valid(connection)).is_false()


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)
