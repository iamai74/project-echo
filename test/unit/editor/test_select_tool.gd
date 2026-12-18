# gdlint:ignore=max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
## SelectTool unit tests.
##
## Verifies instantiation, identification, selection management, lifecycle
## cleanup, headless safety, and drag-move state transitions. Editor-only paths
## (viewport picking, coordinate conversion and undo/redo registration) are
## exercised through an instrumented headless copy of the tool source with a
## duck-typed context; the copy runs the same instrumented statements as the
## real tool.
extends GdUnitTestSuite

const SELECT_TOOL_SCRIPT_PATH := "res://addons/echo_world_editor/tools/select_tool.gd"

## Members supplied by the `Tool` base class that the headless copy extends.
const EDITOR_STUBS := """
signal edited
signal selection_changed(brush: SemanticBrush)

func notify_edited() -> void:
	edited.emit()
"""

## RefCounted stand-in for `EditorInterface` used by the headless tool copy.
class _FakeEditorInterface extends RefCounted:
	var viewport: Variant = null
	var undo_redo: Variant = null

	func get_editor_viewport_2d() -> SubViewport:
		return viewport

	func get_editor_undo_redo() -> Variant:
		return undo_redo


## RefCounted stand-in for `ToolContext`. Only the members SelectTool reads
## are declared; `edited_scene_root` is a plain field instead of a computed view.
class _FakeToolContext extends RefCounted:
	var editor_config: EditorConfig = null
	var editor_interface: _FakeEditorInterface = null
	var edited_scene_root: Node = null


## Records undo/redo calls made during drag and delete operations.
class _FakeUndoRedo extends RefCounted:
	var create_actions: Array[String] = []
	var do_methods: Array[Dictionary] = []
	var do_references: Array[Object] = []
	var undo_methods: Array[Dictionary] = []
	var commit_count: int = 0

	func create_action(name: String) -> void:
		create_actions.append(name)

	func add_do_method(
		target: Object, method: String, argument: Variant = null, argument2: Variant = null
	) -> void:
		do_methods.append(
			{"target": target, "method": method, "argument": argument, "argument2": argument2}
		)

	func add_do_reference(brush: Object) -> void:
		do_references.append(brush)

	func add_undo_method(
		target: Object, method: String, argument: Variant = null, argument2: Variant = null
	) -> void:
		undo_methods.append(
			{"target": target, "method": method, "argument": argument, "argument2": argument2}
		)

	func commit_action() -> void:
		commit_count += 1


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
var _tool_script: GDScript = null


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
	_tool_script = _build_headless_tool_script()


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
	_tool_script = null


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


# --- Invalid brush selection ---

func test_select_brush_with_null_emits_null_selection() -> void:
	var received: Array = []
	_select_tool.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	_select_tool.select_brush(null)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()
	assert_bool(_select_tool.has_selection()).is_false()


func test_select_brush_with_freed_brush_emits_null_selection() -> void:
	var brush: _TestBrush = _TestBrush.new()
	brush.free()
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_headless_context())
	var received: Array = []
	tool.selection_changed.connect(
		func(value: SemanticBrush) -> void: received.append(value)
	)

	tool.select_brush(brush)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()
	assert_bool(tool.has_selection()).is_false()


# --- Editor-only paths (instrumented headless tool copy) ---

func test_mouse_press_with_editor_interface_but_no_viewport_returns_false() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(null, null, root))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_false()
	assert_bool(tool.has_selection()).is_false()


func test_mouse_press_selects_brush_under_cursor() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2.ZERO
	brush.size = Vector2i(2, 2)
	root.add_child(brush)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))

	assert_bool(_left_click(tool, Vector2(8.0, 8.0))).is_true()
	assert_bool(tool.has_selection()).is_true()
	assert_object(tool.get_selected_brushes()[0]).is_equal(brush)
	assert_bool(brush.selected).is_true()


func test_mouse_press_selects_topmost_overlapping_brush() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var lower: _TestBrush = auto_free(_TestBrush.new())
	lower.position = Vector2.ZERO
	lower.size = Vector2i(2, 2)
	root.add_child(lower)
	var upper: _TestBrush = auto_free(_TestBrush.new())
	upper.position = Vector2.ZERO
	upper.size = Vector2i(2, 2)
	root.add_child(upper)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))

	assert_bool(_left_click(tool, Vector2(8.0, 8.0))).is_true()
	assert_object(tool.get_selected_brushes()[0]).is_equal(upper)


func test_mouse_press_on_empty_space_clears_selection() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2.ZERO
	brush.size = Vector2i(2, 2)
	root.add_child(brush)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	tool.select_brush(brush)

	assert_bool(_left_click(tool, Vector2(512.0, 512.0))).is_true()
	assert_bool(tool.has_selection()).is_false()
	assert_bool(brush.selected).is_false()


func test_mouse_press_starts_drag_on_selected_brush() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2.ZERO
	brush.size = Vector2i(2, 2)
	root.add_child(brush)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	tool.select_brush(brush)

	assert_bool(_left_click(tool, Vector2(16.0, 16.0))).is_true()
	assert_bool(tool._is_dragging).is_true()
	assert_object(tool._drag_brush).is_equal(brush)


func test_mouse_press_with_freed_selected_brush_reselects_under_cursor() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var stale: _TestBrush = _TestBrush.new()
	stale.position = Vector2.ZERO
	stale.size = Vector2i(2, 2)
	root.add_child(stale)
	var fresh: _TestBrush = auto_free(_TestBrush.new())
	fresh.position = Vector2(64.0, 64.0)
	fresh.size = Vector2i(2, 2)
	root.add_child(fresh)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	tool.select_brush(stale)
	stale.free()

	assert_bool(_left_click(tool, Vector2(72.0, 72.0))).is_true()
	assert_object(tool.get_selected_brushes()[0]).is_equal(fresh)


func test_mouse_drag_without_drag_brush_cancels_drag() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	tool._is_dragging = true

	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50.0, 50.0)

	assert_bool(tool.process_input(motion)).is_true()
	assert_bool(tool._is_dragging).is_false()


func test_mouse_drag_with_freed_drag_brush_cancels_drag() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = _TestBrush.new()
	root.add_child(brush)

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	tool._start_drag(brush, Vector2.ZERO)
	brush.free()

	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50.0, 50.0)

	assert_bool(tool.process_input(motion)).is_true()
	assert_bool(tool._is_dragging).is_false()


func test_mouse_drag_updates_brush_world_position() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2(20.0, 30.0)
	root.add_child(brush)

	var tool: Variant = _new_headless_tool()
	var context: _FakeToolContext = _make_fake_context(_make_viewport(), null, root)
	context.editor_config.set_snap_enabled(false)
	tool.enter(context)
	tool._start_drag(brush, Vector2(100.0, 100.0))

	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(150.0, 160.0)

	assert_bool(tool.process_input(motion)).is_true()
	assert_vector(brush.position).is_equal(Vector2(70.0, 90.0))


func test_apply_drag_world_position_without_drag_brush_is_safe() -> void:
	_select_tool._apply_drag_world_position(Vector2(50.0, 50.0))

	assert_bool(_select_tool._is_dragging).is_false()


func test_mouse_release_registers_move_undo_action() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2.ZERO
	root.add_child(brush)

	var undo_redo: _FakeUndoRedo = _FakeUndoRedo.new()
	var tool: Variant = _new_headless_tool()
	var context: _FakeToolContext = _make_fake_context(_make_viewport(), undo_redo, root)
	context.editor_config.set_snap_enabled(false)
	tool.enter(context)
	tool._start_drag(brush, Vector2(100.0, 100.0))
	tool._apply_drag_world_position(Vector2(150.0, 150.0))

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false

	assert_bool(tool.process_input(release)).is_true()
	assert_int(undo_redo.create_actions.size()).is_equal(1)
	assert_str(undo_redo.create_actions[0]).is_equal("Move Brush")
	assert_int(undo_redo.do_methods.size()).is_equal(1)
	assert_str(undo_redo.do_methods[0]["method"]).is_equal("set_position")
	assert_int(undo_redo.undo_methods.size()).is_equal(1)
	assert_str(undo_redo.undo_methods[0]["method"]).is_equal("set_position")
	assert_int(undo_redo.commit_count).is_equal(1)
	assert_bool(tool._is_dragging).is_false()


func test_snap_to_grid_with_non_positive_cell_size_returns_position() -> void:
	var position := Vector2(50.0, 70.0)

	assert_vector(_select_tool._snap_to_grid(position, 0)).is_equal(position)
	assert_vector(_select_tool._snap_to_grid(position, -32)).is_equal(position)


func test_delete_with_freed_brush_clears_selection() -> void:
	var brush: _TestBrush = _TestBrush.new()
	_select_tool.select_brush(brush)
	brush.free()

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(_select_tool.process_input(event)).is_true()
	assert_bool(_select_tool.has_selection()).is_false()


func test_delete_registers_undo_action() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var brush: _TestBrush = auto_free(_TestBrush.new())
	brush.position = Vector2.ZERO
	root.add_child(brush)

	var undo_redo: _FakeUndoRedo = _FakeUndoRedo.new()
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), undo_redo, root))
	tool.select_brush(brush)

	var event := InputEventKey.new()
	event.keycode = KEY_DELETE
	event.pressed = true

	assert_bool(tool.process_input(event)).is_true()
	assert_int(undo_redo.create_actions.size()).is_equal(1)
	assert_str(undo_redo.create_actions[0]).is_equal("Delete Brush")
	assert_int(undo_redo.do_methods.size()).is_equal(1)
	assert_str(undo_redo.do_methods[0]["method"]).is_equal("remove_child")
	assert_int(undo_redo.do_references.size()).is_equal(1)
	assert_object(undo_redo.do_references[0]).is_equal(brush)
	assert_int(undo_redo.undo_methods.size()).is_equal(3)
	assert_str(undo_redo.undo_methods[0]["method"]).is_equal("add_child")
	assert_str(undo_redo.undo_methods[1]["method"]).is_equal("move_child")
	assert_int(undo_redo.undo_methods[1]["argument2"]).is_equal(0)
	assert_str(undo_redo.undo_methods[2]["method"]).is_equal("set_owner")
	assert_int(undo_redo.commit_count).is_equal(1)
	assert_bool(tool.has_selection()).is_false()


func test_brush_contains_with_freed_brush_returns_false() -> void:
	var brush: _TestBrush = _TestBrush.new()
	brush.free()
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_headless_context())

	assert_bool(tool._brush_contains(brush, Vector2.ZERO)).is_false()


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)


## Build a headless copy of the real tool source. The copy keeps every
## instrumented `CoverageRecorder.hit()` call but extends RefCounted with the
## small `Tool` surface stubbed, and uses an untyped context so editor-only
## paths can be driven without a running editor.
func _build_headless_tool_script() -> GDScript:
	var source := FileAccess.get_file_as_string(SELECT_TOOL_SCRIPT_PATH)
	source = source.replace("class_name SelectTool", "")
	source = source.replace("extends Tool", "extends RefCounted\n" + EDITOR_STUBS)
	source = source.replace("var _context: ToolContext = null", "var _context = null")
	source = source.replace("func enter(context: ToolContext) -> void:", "func enter(context) -> void:")
	source = source.replace(
		"func select_brush(brush: SemanticBrush) -> void:", "func select_brush(brush) -> void:"
	)
	source = source.replace(
		"func _brush_contains(brush: SemanticBrush, world_position: Vector2) -> bool:",
		"func _brush_contains(brush, world_position: Vector2) -> bool:"
	)
	if source.contains("extends Tool") or source.contains("_context: ToolContext"):
		push_error("select_tool.gd changed; update the headless harness")

	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessSelectTool.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless select tool harness: %s" % error)
	return script


func _new_headless_tool() -> Variant:
	return auto_free(_tool_script.call("new"))


func _make_fake_context(viewport: Variant, undo_redo: Variant, root: Node) -> _FakeToolContext:
	var editor_interface := _FakeEditorInterface.new()
	editor_interface.viewport = viewport
	editor_interface.undo_redo = undo_redo
	var context := _FakeToolContext.new()
	context.editor_config = EditorConfig.new(World.settings.tile_size)
	context.editor_interface = editor_interface
	context.edited_scene_root = root
	return context


func _make_viewport() -> Variant:
	return auto_free(SubViewport.new())


func _left_click(tool: Variant, position: Vector2) -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = position
	return tool.process_input(event)


@warning_ignore_restore("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
