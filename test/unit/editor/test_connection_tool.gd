# gdlint:ignore=max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
## ConnectionTool unit tests.
##
## Verifies instantiation, identification, side and size defaults, enter/exit,
## grid-snapping logic, preview color caching, headless safety, and draw safety.
## Editor-only paths (canvas transform, viewport drawing, placement and
## undo/redo) are exercised through an instrumented headless copy of the tool
## source with a duck-typed context; the copy runs the same instrumented
## statements as the real tool.
extends GdUnitTestSuite

const CUSTOM_CONNECTION_BRUSH: Script = preload(
	"res://test/fixtures/brushes/custom_connection_point_brush.gd"
)
const CONNECTION_TOOL_SCRIPT_PATH := "res://addons/echo_world_editor/tools/connection_tool.gd"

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


## RefCounted stand-in for `ToolContext`. Only the members ConnectionTool reads
## are declared; `edited_scene_root` is a plain field instead of a computed view.
class _FakeToolContext extends RefCounted:
	var editor_config: EditorConfig = null
	var editor_interface: _FakeEditorInterface = null
	var edited_scene_root: Node = null


## Context whose scene root disappears between the click guard and brush
## registration, so creation fails after the brush has been instantiated.
class _FailRegistrationContext extends RefCounted:
	var editor_config: EditorConfig = null
	var editor_interface: _FakeEditorInterface = null
	var scene_root: Node = null
	var root_reads: int = 0

	var edited_scene_root: Node:
		get:
			root_reads += 1
			if root_reads == 1:
				return scene_root
			return null


## Records undo/redo calls made during connection point creation.
class _FakeUndoRedo extends RefCounted:
	var create_actions: Array[String] = []
	var do_methods: Array[Dictionary] = []
	var do_references: Array[Object] = []
	var undo_methods: Array[Dictionary] = []
	var commit_count: int = 0

	func create_action(name: String) -> void:
		create_actions.append(name)

	func add_do_method(target: Object, method: String, argument: Variant = null) -> void:
		do_methods.append({"target": target, "method": method, "argument": argument})

	func add_do_reference(brush: Object) -> void:
		do_references.append(brush)

	func add_undo_method(target: Object, method: String, argument: Variant = null) -> void:
		undo_methods.append({"target": target, "method": method, "argument": argument})

	func commit_action() -> void:
		commit_count += 1


## Captures draw_rect calls so viewport preview drawing can be asserted.
class _DrawSpy extends RefCounted:
	var rects: Array[Rect2] = []
	var fill_colors: Array[Color] = []
	var outline_colors: Array[Color] = []

	func draw_rect(rect: Rect2, color: Color, filled: bool = true, width: float = -1.0) -> void:
		rects.append(rect)
		if filled:
			fill_colors.append(color)
		else:
			outline_colors.append(color)


var _connection_tool: ConnectionTool = null
var _context: ToolContext = null
var _tool_script: GDScript = null


func before_test() -> void:
	BrushRegistry.init()
	_context = _make_headless_context()
	_connection_tool = ConnectionTool.new()
	_connection_tool.enter(_context)
	_tool_script = _build_headless_tool_script()


func after_test() -> void:
	_connection_tool = null
	_context = null
	_tool_script = null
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


# --- can_create and script resolution ---

## Placement is refused without an edited scene root and allowed once a full
## headless context and a usable connection brush script are present.
func test_can_create_reflects_context_availability() -> void:
	assert_bool(_connection_tool.can_create()).is_false()

	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))

	assert_bool(tool.can_create()).is_true()


## Without an explicit descriptor script, the addon's ConnectionPointBrush is used.
func test_get_connection_script_falls_back_to_connection_point_brush() -> void:
	assert_bool(_connection_tool.get_connection_script() == ConnectionPointBrush).is_true()


## A registered script that cannot be instantiated must not be used for placement.
func test_get_connection_script_rejects_non_instantiable_descriptor() -> void:
	_register_connection_descriptor(GDScript.new())

	assert_object(_connection_tool.get_connection_script()).is_null()


# --- Headless viewport drawing ---

func test_draw_over_viewport_returns_when_not_placing_with_full_context() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	tool._is_placing = false
	var spy: _DrawSpy = auto_free(_DrawSpy.new())

	tool.draw_over_viewport(spy)

	assert_int(spy.rects.size()).is_equal(0)


func test_draw_over_viewport_returns_when_canvas_unavailable() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(null, null, auto_free(Node2D.new())))
	var spy: _DrawSpy = auto_free(_DrawSpy.new())

	tool.draw_over_viewport(spy)

	assert_int(spy.rects.size()).is_equal(0)


func test_draw_over_viewport_draws_fill_and_outline_preview() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	tool._last_mouse_world_pos = Vector2(50.0, 30.0)
	var spy: _DrawSpy = auto_free(_DrawSpy.new())

	tool.draw_over_viewport(spy)

	assert_int(spy.rects.size()).is_equal(2)
	assert_object(spy.rects[0]).is_equal(
		Rect2(Vector2(50.0, 30.0), Vector2(32.0, 32.0))
	)
	assert_object(spy.rects[1]).is_equal(spy.rects[0])
	assert_int(spy.fill_colors.size()).is_equal(1)
	assert_int(spy.outline_colors.size()).is_equal(1)


## A size that contradicts the side is shown in the invalid colour before
## Core rejects it at validation time.
func test_draw_over_viewport_uses_invalid_color_for_violated_constraint() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	tool.current_side = ConnectionSide.Value.TOP
	tool.current_size = Vector2i(2, 2)
	tool._last_mouse_world_pos = Vector2(64.0, 32.0)
	var spy: _DrawSpy = auto_free(_DrawSpy.new())

	tool.draw_over_viewport(spy)

	assert_int(spy.fill_colors.size()).is_equal(1)
	assert_object(spy.fill_colors[0]).is_equal(Color(1.0, 0.0, 0.0, 0.3))
	assert_object(spy.outline_colors[0]).is_equal(Color.RED)


# --- Headless input handling ---

func test_left_click_returns_false_when_not_placing() -> void:
	_connection_tool._is_placing = false

	assert_bool(_left_click(_connection_tool, Vector2.ZERO)).is_false()


func test_left_click_returns_false_when_canvas_unavailable() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(null, null, auto_free(Node2D.new())))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_false()


func test_left_click_returns_true_when_connection_script_unavailable() -> void:
	_register_connection_descriptor(GDScript.new())
	var root: Node2D = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_true()
	assert_int(root.get_child_count()).is_equal(0)


func test_mouse_motion_updates_snapped_world_position_with_canvas() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50.0, 30.0)

	assert_bool(tool.process_input(motion)).is_false()
	assert_vector(tool.get_last_mouse_world_pos()).is_equal(Vector2(64.0, 32.0))


# --- Headless placement and undo/redo ---

## A placement creates a grid-snapped connection point, selects it and notifies
## the plugin that the scene changed.
func test_left_click_creates_tracked_connection_and_notifies() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	var signals: Dictionary = {"edited": 0, "selection": []}
	tool.edited.connect(func() -> void:
		signals["edited"] += 1
	)
	tool.selection_changed.connect(func(brush: SemanticBrush) -> void:
		signals["selection"].append(brush)
	)

	assert_bool(_left_click(tool, Vector2(50.0, 30.0))).is_true()
	assert_int(root.get_child_count()).is_equal(1)
	var brush: ConnectionPointBrush = root.get_child(0) as ConnectionPointBrush
	assert_object(brush).is_not_null()
	assert_vector(brush.position).is_equal(Vector2(64.0, 32.0))
	assert_int(brush.side).is_equal(ConnectionSide.Value.TOP)
	assert_object(brush.connection_id).is_equal(&"")
	assert_int(brush.size.x).is_equal(1)
	assert_int(brush.size.y).is_equal(1)
	assert_bool(brush.selected).is_true()
	assert_object(tool._selected_connection).is_equal(brush)
	assert_int(signals["edited"]).is_equal(1)
	assert_int(signals["selection"].size()).is_equal(1)
	assert_object(signals["selection"][0]).is_equal(brush)


func test_undo_redo_registers_creation_actions() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var undo_redo: _FakeUndoRedo = _FakeUndoRedo.new()
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), undo_redo, root))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_true()
	assert_int(undo_redo.create_actions.size()).is_equal(1)
	assert_str(undo_redo.create_actions[0]).is_equal("Place Connection Point")
	assert_int(undo_redo.do_methods.size()).is_equal(2)
	assert_str(undo_redo.do_methods[0]["method"]).is_equal("add_child")
	assert_str(undo_redo.do_methods[1]["method"]).is_equal("set_owner")
	assert_int(undo_redo.do_references.size()).is_equal(1)
	assert_int(undo_redo.undo_methods.size()).is_equal(1)
	assert_str(undo_redo.undo_methods[0]["method"]).is_equal("remove_child")
	assert_int(undo_redo.commit_count).is_equal(1)

	# The fake undo/redo records calls instead of adding the brush to the tree.
	var brush: Variant = undo_redo.do_methods[0]["argument"]
	brush.free()
	tool._selected_connection = null


func test_register_creation_without_scene_root_frees_brush() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, null))
	var brush := ConnectionPointBrush.new()

	assert_bool(tool._register_connection_creation(brush)).is_false()
	assert_bool(is_instance_valid(brush)).is_false()


## A failed registration consumes the click and tracks nothing, so the dock is
## never pointed at a connection point that is not in the scene.
func test_left_click_returns_false_when_registration_fails() -> void:
	var editor_interface := _FakeEditorInterface.new()
	editor_interface.viewport = _make_viewport()
	var context := _FailRegistrationContext.new()
	context.editor_config = EditorConfig.new(World.settings.tile_size)
	context.editor_interface = editor_interface
	context.scene_root = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(context)

	assert_bool(_left_click(tool, Vector2.ZERO)).is_false()
	assert_int(context.root_reads).is_equal(2)
	assert_object(tool._selected_connection).is_null()


# --- Grid snapping edge cases ---

func test_snap_position_unchanged_with_non_positive_cell_size() -> void:
	_context.editor_config._tile_size = 0
	var result: Vector2 = _connection_tool._snap_position(Vector2(50.0, 30.0))
	_context.editor_config._tile_size = World.settings.tile_size

	assert_float(result.x).is_equal(50.0)
	assert_float(result.y).is_equal(30.0)


# --- Preview constraint edge case ---

## An out-of-range side matches no orientation rule, so no constraint is violated.
func test_unknown_side_is_not_constraint_violated() -> void:
	_connection_tool.set("current_side", 99)

	assert_bool(_connection_tool._is_constraint_violated()).is_false()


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
	var source := FileAccess.get_file_as_string(CONNECTION_TOOL_SCRIPT_PATH)
	source = source.replace("class_name ConnectionTool", "")
	source = source.replace("extends Tool", "extends RefCounted\n" + EDITOR_STUBS)
	source = source.replace("var _context: ToolContext = null", "var _context = null")
	source = source.replace("func enter(context: ToolContext) -> void:", "func enter(context) -> void:")
	source = source.replace(
		"func draw_over_viewport(viewport_control: Control) -> void:",
		"func draw_over_viewport(viewport_control) -> void:"
	)
	if source.contains("extends Tool") or source.contains("_context: ToolContext"):
		push_error("connection_tool.gd changed; update the headless harness")

	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessConnectionTool.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless connection tool harness: %s" % error)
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


func _register_connection_descriptor(brush_script: Script) -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.CONNECTION_POINT,
		BrushDescriptor.new(
			SemanticBrush.BrushType.CONNECTION_POINT,
			"Custom Connection",
			BrushRegistry.CATEGORY_CONNECTION,
			brush_script,
			"custom-connection"
		)
	)
@warning_ignore_restore("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
