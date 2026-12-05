# gdlint:ignore=max-public-methods
## SelectTool unit tests.
##
## Verifies instantiation, identification, selection management, lifecycle
## cleanup, headless safety, and drag-move state transitions. Viewport picking,
## coordinate conversion, and undo/redo registration require a live
## `EditorInterface` and are verified manually, not headless.
extends GdUnitTestSuite


# --- Test brush subclass ---
## Minimal SemanticBrush subclass for headless testing. Overrides `get_brush_type`
## so `BrushCollector` does not push an error.
class _TestBrush extends SemanticBrush:
	func get_brush_type() -> BrushType:
		return BrushType.PLATFORM


var _select_tool: SelectTool = null
var _context: ToolContext = null
var _brush_a: _TestBrush = null
var _brush_b: _TestBrush = null
var _marker_brush: MarkerBrush = null
var _connection_brush: ConnectionPointBrush = null


func before_test() -> void:
	_context = _make_headless_context()
	_select_tool = SelectTool.new()
	_select_tool.enter(_context)
	_brush_a = _TestBrush.new()
	_brush_a.position = Vector2.ZERO
	_brush_a.size = Vector2i(2, 2)
	_brush_a.enabled = true
	_brush_b = _TestBrush.new()
	_brush_b.position = Vector2(64, 64)
	_brush_b.size = Vector2i(2, 2)
	_brush_b.enabled = true
	_marker_brush = MarkerBrush.new()
	_marker_brush.position = Vector2(32, 32)
	_marker_brush.size = Vector2i.ONE
	_marker_brush.enabled = true
	_connection_brush = ConnectionPointBrush.new()
	_connection_brush.position = Vector2(32, 32)
	_connection_brush.size = Vector2i(2, 1)
	_connection_brush.enabled = true


func after_test() -> void:
	if _brush_a != null:
		_brush_a.queue_free()
		_brush_a = null
	if _brush_b != null:
		_brush_b.queue_free()
		_brush_b = null
	if _marker_brush != null:
		_marker_brush.queue_free()
		_marker_brush = null
	if _connection_brush != null:
		_connection_brush.queue_free()
		_connection_brush = null
	_select_tool = null
	_context = null


# --- Instantiation ---

func test_instantiates_as_refcounted_and_tool() -> void:
	var tool = auto_free(SelectTool.new())

	assert_object(tool).is_not_null()
	assert_bool(tool is SelectTool).is_true()
	assert_bool(tool is Tool).is_true()
	assert_bool(tool is RefCounted).is_true()


# --- Identification ---

func test_get_id_returns_select_tool() -> void:
	assert_str(_select_tool.get_id()).is_equal("select_tool")


func test_get_name_returns_select() -> void:
	assert_str(_select_tool.get_name()).is_equal("Select")


# --- Select brush ---

func test_select_brush_sets_selected_true() -> void:
	_select_tool.select_brush(_brush_a)

	assert_bool(_brush_a.selected).is_true()


func test_select_brush_clears_previous_selection() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool.select_brush(_brush_b)

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_brush_b.selected).is_true()


func test_select_brush_reports_has_selection() -> void:
	assert_bool(_select_tool.has_selection()).is_false()
	_select_tool.select_brush(_brush_a)

	assert_bool(_select_tool.has_selection()).is_true()


# --- Get selected brushes ---

func test_get_selected_brushes_returns_selected_brush() -> void:
	_select_tool.select_brush(_brush_a)

	var selected: Array[SemanticBrush] = _select_tool.get_selected_brushes()
	assert_array(selected).has_size(1)
	assert_object(selected[0]).is_equal(_brush_a)


func test_get_selected_brushes_returns_copy() -> void:
	_select_tool.select_brush(_brush_a)

	var selected: Array[SemanticBrush] = _select_tool.get_selected_brushes()
	selected.clear()

	# Internal selection is unaffected.
	assert_bool(_select_tool.has_selection()).is_true()
	assert_array(_select_tool.get_selected_brushes()).has_size(1)


func test_get_selected_brushes_empty_when_none_selected() -> void:
	var selected: Array[SemanticBrush] = _select_tool.get_selected_brushes()

	assert_array(selected).has_size(0)


# --- Clear selection ---

func test_clear_selection_resets_brush_selected() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool.clear_selection()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_clear_selection_on_empty_is_safe() -> void:
	_select_tool.clear_selection()

	assert_bool(_select_tool.has_selection()).is_false()


# --- Exit ---

func test_exit_clears_selection() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool.exit()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


# --- Scene changed ---

func test_scene_changed_clears_selection() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool.scene_changed()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


# --- Process input: Escape key ---

func test_escape_key_clears_selection() -> void:
	_select_tool.select_brush(_brush_a)

	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()


func test_unhandled_event_returns_false() -> void:
	var event := InputEventAction.new()
	event.action = "ui_accept"

	assert_bool(_select_tool.process_input(event)).is_false()


# --- Headless safety ---

func test_mouse_click_returns_false_without_editor_interface() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# editor_interface is null in headless context; picking is skipped.
	assert_bool(_select_tool.process_input(event)).is_false()


# --- Drag-move: grid snapping logic ---

func test_snap_to_grid_snaps_evenly_divisible_position() -> void:
	var snapped: Vector2 = _select_tool._snap_to_grid(Vector2(64.0, 96.0), 32)

	assert_vector(snapped).is_equal(Vector2(64.0, 96.0))


func test_snap_to_grid_snaps_offset_position() -> void:
	var snapped: Vector2 = _select_tool._snap_to_grid(Vector2(50.0, 80.0), 32)

	# round(50/32) = round(1.5625) = 2 → 64; round(80/32) = round(2.5) = 3 → 96
	assert_vector(snapped).is_equal(Vector2(64.0, 96.0))


func test_snap_to_grid_snaps_negative_position() -> void:
	var snapped: Vector2 = _select_tool._snap_to_grid(Vector2(-25.0, -5.0), 32)

	# round(-25/32) = round(-0.78125) = -1 → -32; round(-5/32) = round(-0.15625) = 0 → 0
	assert_vector(snapped).is_equal(Vector2(-32.0, 0.0))


func test_snap_to_grid_snaps_zero_position() -> void:
	var snapped: Vector2 = _select_tool._snap_to_grid(Vector2.ZERO, 32)

	assert_vector(snapped).is_equal(Vector2.ZERO)


# --- Drag-move: state transitions ---

func test_drag_state_starts_idle() -> void:
	assert_bool(_select_tool._is_dragging).is_false()


func test_clear_selection_cancels_in_progress_drag() -> void:
	# Start a drag programmatically.
	_select_tool.select_brush(_brush_a)
	_select_tool._start_drag(_brush_a, Vector2.ZERO)

	# Clearing selection cancels the drag; selection is removed.
	_select_tool.clear_selection()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_exit_cancels_in_progress_drag() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool._start_drag(_brush_a, Vector2.ZERO)

	_select_tool.exit()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_scene_changed_cancels_in_progress_drag() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool._start_drag(_brush_a, Vector2.ZERO)

	_select_tool.scene_changed()

	assert_bool(_brush_a.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


# --- Drag-move: world-space motion ---

func test_drag_motion_applies_world_delta_without_snap() -> void:
	_context.editor_config.set_snap_enabled(false)
	_select_tool.select_brush(_brush_a)
	_brush_a.position = Vector2.ZERO
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))

	_select_tool._apply_drag_world_position(Vector2(150.0, 150.0))

	# Delta is (50, 50); position = original (0, 0) + delta.
	assert_float(_brush_a.position.x).is_equal(50.0)
	assert_float(_brush_a.position.y).is_equal(50.0)


func test_drag_motion_with_snap_enabled_snaps_position() -> void:
	_context.editor_config.set_snap_enabled(true)
	_select_tool.select_brush(_brush_a)
	_brush_a.position = Vector2.ZERO
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))

	# Delta = (55, 60); unsnapped result (55, 60) snaps to cell 32 = (64, 64).
	_select_tool._apply_drag_world_position(Vector2(155.0, 160.0))

	assert_float(_brush_a.position.x).is_equal(64.0)
	assert_float(_brush_a.position.y).is_equal(64.0)


func test_drag_motion_with_snap_disabled_keeps_exact_position() -> void:
	_context.editor_config.set_snap_enabled(false)
	_select_tool.select_brush(_brush_a)
	_brush_a.position = Vector2.ZERO
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))

	_select_tool._apply_drag_world_position(Vector2(155.0, 173.0))

	# No snap: position = original (0) + delta (55, 73).
	assert_float(_brush_a.position.x).is_equal(55.0)
	assert_float(_brush_a.position.y).is_equal(73.0)


## Without an editor viewport the viewport-to-world conversion returns null and
## the drag must not fall back to mixing viewport and world coordinates.
func test_drag_motion_without_editor_viewport_does_not_move_brush() -> void:
	_context.editor_config.set_snap_enabled(false)
	_select_tool.select_brush(_brush_a)
	_brush_a.position = Vector2(10.0, 20.0)
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))

	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(150.0, 150.0)

	assert_bool(_select_tool.process_input(motion)).is_true()
	assert_vector(_brush_a.position).is_equal(Vector2(10.0, 20.0))


func test_mouse_release_finalizes_drag() -> void:
	_context.editor_config.set_snap_enabled(false)
	_select_tool.select_brush(_brush_a)
	_brush_a.position = Vector2.ZERO
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))
	_select_tool._apply_drag_world_position(Vector2(164.0, 164.0))

	# Release. In headless mode undo_redo is null so the brush keeps its
	# moved position and drag state is cleared (selection remains).
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false

	assert_bool(_select_tool.process_input(release)).is_true()
	assert_vector(_brush_a.position).is_equal(Vector2(64.0, 64.0))
	assert_bool(_select_tool.has_selection()).is_true()


func test_mouse_release_without_movement_emits_no_edit() -> void:
	_select_tool.select_brush(_brush_a)
	_select_tool._start_drag(_brush_a, Vector2(100.0, 100.0))

	var edited_count: Array[int] = [0]
	_select_tool.edited.connect(func() -> void: edited_count[0] += 1)

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	_select_tool.process_input(release)

	assert_int(edited_count[0]).is_equal(0)


# --- Process input: Delete key ---

func test_delete_key_clears_selection_when_brush_selected() -> void:
	_select_tool.select_brush(_brush_a)

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()


## Delete with no selection is not consumed, so other editor handlers still see it.
func test_delete_key_is_not_consumed_when_no_selection() -> void:
	assert_bool(_select_tool.has_selection()).is_false()

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_delete_key_no_crash_when_brush_has_no_parent() -> void:
	_select_tool.select_brush(_brush_a)
	# _brush_a was created with Node.new() and never added to a parent.

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()


# --- Regression: MarkerBrush selection ---

## Stage 6 introduced `selection_changed` and MarkerBrush support.
## These tests confirm SelectTool still works with MarkerBrush nodes.

func test_select_marker_brush_sets_selected_true() -> void:
	_select_tool.select_brush(_marker_brush)

	assert_bool(_marker_brush.selected).is_true()


func test_clear_selection_resets_marker_brush_selected() -> void:
	_select_tool.select_brush(_marker_brush)
	_select_tool.clear_selection()

	assert_bool(_marker_brush.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_get_selected_brushes_returns_marker_brush() -> void:
	_select_tool.select_brush(_marker_brush)

	var selected: Array[SemanticBrush] = _select_tool.get_selected_brushes()
	assert_array(selected).has_size(1)
	assert_object(selected[0]).is_equal(_marker_brush)
	assert_bool(selected[0] is MarkerBrush).is_true()


func test_escape_key_clears_marker_brush_selection() -> void:
	_select_tool.select_brush(_marker_brush)

	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_marker_brush.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_delete_key_removes_marker_brush_from_parent() -> void:
	var parent := Node2D.new()
	parent.add_child(_marker_brush)
	_select_tool.select_brush(_marker_brush)

	var child_count_before: int = parent.get_child_count()

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()
	assert_int(parent.get_child_count()).is_equal(child_count_before - 1)

	parent.free()


# --- Regression: ConnectionPointBrush selection ---

## Stage 7 adds connection-point editing. These tests confirm SelectTool
## still selects, moves and deletes ConnectionPointBrush nodes.

func test_select_connection_point_brush_sets_selected_true() -> void:
	_select_tool.select_brush(_connection_brush)

	assert_bool(_connection_brush.selected).is_true()


func test_clear_selection_resets_connection_point_brush_selected() -> void:
	_select_tool.select_brush(_connection_brush)
	_select_tool.clear_selection()

	assert_bool(_connection_brush.selected).is_false()
	assert_bool(_select_tool.has_selection()).is_false()


func test_get_selected_brushes_returns_connection_point_brush() -> void:
	_select_tool.select_brush(_connection_brush)

	var selected: Array[SemanticBrush] = _select_tool.get_selected_brushes()
	assert_array(selected).has_size(1)
	assert_object(selected[0]).is_equal(_connection_brush)
	assert_bool(selected[0] is ConnectionPointBrush).is_true()


func test_drag_motion_moves_connection_point_brush() -> void:
	_context.editor_config.set_snap_enabled(false)
	_select_tool.select_brush(_connection_brush)
	_connection_brush.position = Vector2.ZERO
	_select_tool._start_drag(_connection_brush, Vector2(100.0, 100.0))

	_select_tool._apply_drag_world_position(Vector2(150.0, 150.0))

	# Delta is (50, 50); position = original (0, 0) + delta.
	assert_float(_connection_brush.position.x).is_equal(50.0)
	assert_float(_connection_brush.position.y).is_equal(50.0)


func test_delete_key_removes_connection_point_brush_from_parent() -> void:
	var parent := Node2D.new()
	parent.add_child(_connection_brush)
	_select_tool.select_brush(_connection_brush)

	var child_count_before: int = parent.get_child_count()

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()
	assert_int(parent.get_child_count()).is_equal(child_count_before - 1)

	parent.free()


# --- Selection signal ---

## Selecting a MarkerBrush emits the marker so the dock can edit its properties.
func test_selecting_marker_emits_marker() -> void:
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)

	_select_tool.select_brush(_marker_brush)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(_marker_brush)


## Stage 7 generalized `selection_changed` to `SemanticBrush`. Selecting a
## brush that is neither a marker nor a connection point emits the brush
## itself, so the plugin can clear both dock sections for that type.
func test_selecting_non_marker_emits_the_brush() -> void:
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	_select_tool.select_brush(_brush_a)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(_brush_a)


## Selecting a ConnectionPointBrush emits the brush itself (not null) after
## the signal generalization, so the dock can show connection properties.
func test_selecting_connection_point_emits_the_brush() -> void:
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	_select_tool.select_brush(_connection_brush)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(_connection_brush)
	assert_bool(received[0] is ConnectionPointBrush).is_true()


## Clearing a connection-point selection emits null once.
func test_clear_connection_selection_emits_null() -> void:
	_select_tool.select_brush(_connection_brush)
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	_select_tool.clear_selection()

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


## Clearing the selection emits null once.
func test_clear_selection_emits_null() -> void:
	_select_tool.select_brush(_marker_brush)
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)

	_select_tool.clear_selection()

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)
