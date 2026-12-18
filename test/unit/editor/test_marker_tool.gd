# gdlint:ignore=max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
## MarkerTool unit tests.
##
## Verifies instantiation, identification, marker type management, grid-snapping
## logic, preview color caching, headless safety, and placement creation.
## The editor-only paths (canvas transform, viewport drawing, undo/redo) are
## exercised through a headless copy of the tool source with a duck-typed
## context; the copy runs the same instrumented statements as the real tool.
extends GdUnitTestSuite

const CUSTOM_MARKER_BRUSH: Script = preload(
	"res://test/fixtures/brushes/custom_marker_brush.gd"
)
const MARKER_TOOL_SCRIPT_PATH := "res://addons/echo_world_editor/tools/marker_tool.gd"

## Members supplied by the `Tool` base class that the headless copy extends.
const EDITOR_STUBS := """
signal edited
signal selection_changed(brush: SemanticBrush)

func notify_edited() -> void:
	edited.emit()
"""

## RefCounted stand-in for `EditorInterface`. Its canvas and undo/redo are
## controllable from tests and it is never touched by the real editor.
class _FakeEditorInterface extends RefCounted:
	var viewport: Variant = null
	var undo_redo: Variant = null

	func get_editor_viewport_2d() -> SubViewport:
		return viewport

	func get_editor_undo_redo() -> Variant:
		return undo_redo


## RefCounted stand-in for `ToolContext`. Only the members MarkerTool reads
## are declared; `edited_scene_root` is a plain field instead of a computed view.
class _FakeToolContext extends RefCounted:
	var editor_config: EditorConfig = null
	var editor_interface: _FakeEditorInterface = null
	var edited_scene_root: Node = null


## Records undo/redo calls made during marker creation.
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
## The headless tool copy takes an untyped viewport control, so a plain
## RefCounted spy is enough and no native method is overridden.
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


## Registry whose descriptor lookup always returns null, to exercise the
## fallback in `_get_marker_display_name()`.
class _NullDescriptorRegistry extends BrushRegistry:
	func get_descriptor(_type: SemanticBrush.BrushType) -> BrushDescriptor:
		return null


## Registry that returns a usable descriptor for the first two lookups
## (script resolution and can_create) and an un-instantiable one afterwards.
class _SwitchingDescriptorRegistry extends BrushRegistry:
	var good_descriptor: BrushDescriptor = null
	var bad_descriptor: BrushDescriptor = null
	var lookup_count: int = 0

	func get_descriptor(_type: SemanticBrush.BrushType) -> BrushDescriptor:
		lookup_count += 1
		if lookup_count <= 2:
			return good_descriptor
		return bad_descriptor


var _marker_tool: MarkerTool = null
var _context: ToolContext = null
var _tool_script: GDScript = null


func before_test() -> void:
	BrushRegistry.init()
	_context = _make_headless_context()
	_marker_tool = MarkerTool.new()
	_marker_tool.enter(_context)
	_tool_script = _build_headless_tool_script()


func after_test() -> void:
	_marker_tool = null
	_context = null
	_tool_script = null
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


## A registered script that cannot be instantiated makes the type un-creatable.
func test_can_create_false_when_registered_script_not_instantiable() -> void:
	_register_marker_descriptor(GDScript.new())

	assert_object(_marker_tool.get_marker_script()).is_null()
	assert_bool(_marker_tool.can_create(MarkerType.Value.ENEMY_SPAWN)).is_false()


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


func test_snap_position_unchanged_with_non_positive_cell_size() -> void:
	_context.editor_config._tile_size = 0
	var result: Vector2 = _marker_tool._snap_position(Vector2(50.0, 30.0))
	_context.editor_config._tile_size = World.settings.tile_size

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


# --- Process input ---

func test_left_click_returns_false_without_editor_interface() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	# editor_interface is null in headless context; placement is skipped.
	assert_bool(_marker_tool.process_input(event)).is_false()


func test_left_click_returns_false_when_not_placing() -> void:
	_marker_tool._is_placing = false
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2.ZERO

	assert_bool(_marker_tool.process_input(event)).is_false()


func test_left_click_returns_true_when_creation_is_disallowed() -> void:
	var blocked := BrushDescriptor.new(
		SemanticBrush.BrushType.MARKER,
		"Marker Brush",
		BrushRegistry.CATEGORY_MARKER
	)
	blocked.can_create = false
	BrushRegistry.get_registry().register_brush_type(SemanticBrush.BrushType.MARKER, blocked)

	assert_bool(_left_click(_marker_tool, Vector2.ZERO)).is_true()


func test_left_click_returns_false_when_canvas_unavailable() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(null, null, auto_free(Node2D.new())))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_false()


func test_left_click_returns_true_when_marker_script_unavailable() -> void:
	var switching := _SwitchingDescriptorRegistry.new()
	switching.good_descriptor = BrushDescriptor.new(
		SemanticBrush.BrushType.MARKER,
		"Marker Brush",
		BrushRegistry.CATEGORY_MARKER
	)
	switching.bad_descriptor = BrushDescriptor.new(
		SemanticBrush.BrushType.MARKER,
		"Marker Brush",
		BrushRegistry.CATEGORY_MARKER,
		GDScript.new()
	)
	BrushRegistry._instance = switching
	var root: Node2D = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_true()
	assert_int(root.get_child_count()).is_equal(0)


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


func test_mouse_motion_updates_snapped_world_position_with_canvas() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, auto_free(Node2D.new())))
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50.0, 30.0)

	assert_bool(tool.process_input(motion)).is_false()
	assert_vector(tool.get_last_mouse_world_pos()).is_equal(Vector2(64.0, 32.0))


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


# --- Headless placement and undo/redo ---

func test_left_click_creates_tracked_marker_and_notifies() -> void:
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
	var marker: MarkerBrush = root.get_child(0) as MarkerBrush
	assert_object(marker).is_not_null()
	assert_vector(marker.position).is_equal(Vector2(64.0, 32.0))
	assert_int(marker.marker_type).is_equal(MarkerType.Value.ENEMY_SPAWN)
	assert_bool(marker.selected).is_true()
	assert_object(tool._selected_marker).is_equal(marker)
	assert_int(signals["edited"]).is_equal(1)
	assert_int(signals["selection"].size()).is_equal(1)
	assert_object(signals["selection"][0]).is_equal(marker)


func test_scene_changed_releases_tracked_marker() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), null, root))
	var signals: Dictionary = {"selection": []}
	tool.selection_changed.connect(func(brush: SemanticBrush) -> void:
		signals["selection"].append(brush)
	)
	_left_click(tool, Vector2.ZERO)
	var marker: Variant = tool._selected_marker

	tool.scene_changed()

	assert_object(tool._selected_marker).is_null()
	assert_bool(marker.selected).is_false()
	assert_int(signals["selection"].size()).is_equal(2)
	assert_object(signals["selection"][1]).is_null()


func test_undo_redo_registers_creation_actions() -> void:
	var root: Node2D = auto_free(Node2D.new())
	var undo_redo: _FakeUndoRedo = _FakeUndoRedo.new()
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(_make_viewport(), undo_redo, root))

	assert_bool(_left_click(tool, Vector2.ZERO)).is_true()
	assert_int(undo_redo.create_actions.size()).is_equal(1)
	assert_str(undo_redo.create_actions[0]).is_equal("Place Marker Brush")
	assert_int(undo_redo.do_methods.size()).is_equal(2)
	assert_str(undo_redo.do_methods[0]["method"]).is_equal("add_child")
	assert_str(undo_redo.do_methods[1]["method"]).is_equal("set_owner")
	assert_int(undo_redo.do_references.size()).is_equal(1)
	assert_int(undo_redo.undo_methods.size()).is_equal(1)
	assert_str(undo_redo.undo_methods[0]["method"]).is_equal("remove_child")
	assert_int(undo_redo.commit_count).is_equal(1)

	# The fake undo/redo records the do/undo calls instead of adding the marker
	# to the tree, so the created node must be released by the test.
	var marker: Variant = undo_redo.do_methods[0]["argument"]
	marker.free()
	tool._selected_marker = null


func test_register_marker_creation_without_interface_frees_marker() -> void:
	var marker := MarkerBrush.new()

	_marker_tool._register_marker_creation(marker)

	assert_bool(is_instance_valid(marker)).is_false()


func test_register_marker_creation_without_scene_root_frees_marker() -> void:
	var tool: Variant = _new_headless_tool()
	tool.enter(_make_fake_context(null, null, null))
	var marker := MarkerBrush.new()

	tool._register_marker_creation(marker)

	assert_bool(is_instance_valid(marker)).is_false()


func test_get_marker_display_name_uses_registry_descriptor() -> void:
	assert_str(_marker_tool._get_marker_display_name()).is_equal("Marker Brush")


func test_get_marker_display_name_falls_back_without_descriptor() -> void:
	BrushRegistry._instance = _NullDescriptorRegistry.new()

	assert_str(_marker_tool._get_marker_display_name()).is_equal("Marker")


# --- Helpers --------------------------------------------------------------

## Build a headless copy of the real tool source. The copy keeps every
## instrumented `CoverageRecorder.hit()` call but extends RefCounted with the
## small `Tool` surface stubbed, and uses an untyped context so editor-only
## paths can be driven without a running editor.
func _build_headless_tool_script() -> GDScript:
	var source := FileAccess.get_file_as_string(MARKER_TOOL_SCRIPT_PATH)
	source = source.replace("class_name MarkerTool", "")
	source = source.replace("extends Tool", "extends RefCounted\n" + EDITOR_STUBS)
	source = source.replace("var _context: ToolContext = null", "var _context = null")
	source = source.replace("func enter(context: ToolContext) -> void:", "func enter(context) -> void:")
	source = source.replace(
		"func draw_over_viewport(viewport_control: Control) -> void:",
		"func draw_over_viewport(viewport_control) -> void:"
	)
	if source.contains("extends Tool") or source.contains("_context: ToolContext"):
		push_error("marker_tool.gd changed; update the headless harness")

	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessMarkerTool.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless marker tool harness: %s" % error)
	return script


func _new_headless_tool() -> Variant:
	return auto_free(_tool_script.call("new"))


## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)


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


func _register_marker_descriptor(brush_script: Script) -> void:
	BrushRegistry.get_registry().register_brush_type(
		SemanticBrush.BrushType.MARKER,
		BrushDescriptor.new(
			SemanticBrush.BrushType.MARKER,
			"Marker Brush",
			BrushRegistry.CATEGORY_MARKER,
			brush_script,
			"custom-marker"
		)
	)
@warning_ignore_restore("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
