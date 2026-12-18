# gdlint:ignore=max-public-methods
## ToolController unit tests.
##
## The `ToolController` owns `Tool` instances, manages a single active tool,
## and routes editor input, viewport drawing and scene-change notifications.
## These tests verify registration, activation, deactivation, input forwarding,
## scene-change deactivation, and cleanup.
##
## All tests are headless-safe: `ToolContext` is built with a null
## `editor_interface`. No editor-only singletons are accessed.
extends GdUnitTestSuite


# --- Test Tool subclasses ---
## Two distinct recording tools so the controller can be tested with
## registration, lookup and activation/deactivation.
class _ToolA extends Tool:
	var _enter_called: bool = false
	var _enter_count: int = 0
	var _exit_called: bool = false
	var _input_consumed: bool = false
	var _draw_called: bool = false
	var _draw_control: Control = null
	var _scene_changed_called: bool = false
	var _scene_changed_count: int = 0

	func get_id() -> String:
		return "test_tool_a"

	func enter(_context: ToolContext) -> void:
		_enter_called = true
		_enter_count += 1

	func exit() -> void:
		_exit_called = true

	func process_input(_event: InputEvent) -> bool:
		return _input_consumed

	func draw_over_viewport(viewport_control: Control) -> void:
		_draw_called = true
		_draw_control = viewport_control

	func scene_changed() -> void:
		_scene_changed_called = true
		_scene_changed_count += 1

	func select_marker(marker: MarkerBrush) -> void:
		selection_changed.emit(marker)

	func emit_selection(brush: SemanticBrush) -> void:
		selection_changed.emit(brush)


class _ToolB extends Tool:
	var _enter_called: bool = false
	var _exit_called: bool = false

	func get_id() -> String:
		return "test_tool_b"

	func enter(_context: ToolContext) -> void:
		_enter_called = true

	func exit() -> void:
		_exit_called = true

	func select_marker(marker: MarkerBrush) -> void:
		selection_changed.emit(marker)


class _RefusingTool extends Tool:
	var _enter_called: bool = false
	var _exit_called: bool = false

	func get_id() -> String:
		return "test_refusing_tool"

	func enter(_context: ToolContext) -> void:
		_enter_called = true

	func exit() -> void:
		_exit_called = true

	func _can_enter() -> bool:
		return false


class _EmptyIdTool extends Tool:
	func get_id() -> String:
		return ""


# --- Helpers ---

var _controller: ToolController = null
var _tool_a: _ToolA = null
var _tool_b: _ToolB = null


func before_test() -> void:
	_controller = ToolController.new()
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	var context = ToolContext.new(editor_context, editor_config, null)
	_controller.set_context(context)
	_tool_a = _ToolA.new()
	_tool_b = _ToolB.new()
	_controller.register_tool(_tool_a)
	_controller.register_tool(_tool_b)


func after_test() -> void:
	if _controller != null:
		_controller = null
	_tool_a = null
	_tool_b = null


# --- Registration and lookup ---

func test_register_and_get_tool_returns_instance() -> void:
	assert_object(_controller.get_tool("test_tool_a")).is_equal(_tool_a)
	assert_object(_controller.get_tool("test_tool_b")).is_equal(_tool_b)


func test_get_tool_ids_lists_registered_tools() -> void:
	var ids: Array = _controller.get_tool_ids()

	assert_array(ids).has_size(2)
	assert_array(ids).contains("test_tool_a")
	assert_array(ids).contains("test_tool_b")


func test_get_tool_unknown_id_returns_null() -> void:
	assert_object(_controller.get_tool("nonexistent")).is_null()


func test_duplicate_registration_is_rejected() -> void:
	_controller.register_tool(_tool_a)

	assert_array(_controller.get_tool_ids()).has_size(2)
	assert_object(_controller.get_tool("test_tool_a")).is_equal(_tool_a)


func test_empty_id_registration_is_rejected() -> void:
	_controller.register_tool(_EmptyIdTool.new())

	assert_array(_controller.get_tool_ids()).has_size(2)


## A null tool is rejected and the registration table is unchanged.
func test_register_null_tool_is_rejected() -> void:
	_controller.register_tool(null)

	assert_array(_controller.get_tool_ids()).has_size(2)
	assert_object(_controller.get_tool("test_tool_a")).is_equal(_tool_a)


# --- Activation ---

func test_set_active_tool_enters_tool() -> void:
	assert_bool(_controller.set_active_tool("test_tool_a")).is_true()
	assert_bool(_tool_a._enter_called).is_true()


func test_switching_tools_exits_previous_and_enters_new() -> void:
	_controller.set_active_tool("test_tool_a")
	_controller.set_active_tool("test_tool_b")

	assert_bool(_tool_a._exit_called).is_true()
	assert_bool(_tool_b._enter_called).is_true()


func test_same_id_is_no_op() -> void:
	_controller.set_active_tool("test_tool_a")
	_controller.set_active_tool("test_tool_a")

	# enter was only called once by the first activation
	assert_bool(_tool_a._enter_called).is_true()
	assert_bool(_tool_a._exit_called).is_false()


func test_unknown_id_returns_false_and_keeps_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	assert_bool(_controller.set_active_tool("nonexistent")).is_false()

	# active tool is still A
	assert_object(_controller.get_active_tool()).is_equal(_tool_a)
	assert_str(_controller.get_active_tool_id()).is_equal("test_tool_a")


func test_refused_activation_keeps_previous_tool_active() -> void:
	var refusing_tool = _RefusingTool.new()
	_controller.register_tool(refusing_tool)
	_controller.set_active_tool("test_tool_a")

	assert_bool(_controller.set_active_tool("test_refusing_tool")).is_false()
	assert_bool(_tool_a._exit_called).is_false()
	assert_bool(refusing_tool._enter_called).is_false()
	assert_object(_controller.get_active_tool()).is_equal(_tool_a)
	assert_str(_controller.get_active_tool_id()).is_equal("test_tool_a")


# --- Active tool getters ---

func test_active_tool_is_null_before_activation() -> void:
	assert_object(_controller.get_active_tool()).is_null()
	assert_str(_controller.get_active_tool_id()).is_empty()


func test_active_tool_reflects_current_tool() -> void:
	_controller.set_active_tool("test_tool_b")

	assert_object(_controller.get_active_tool()).is_equal(_tool_b)
	assert_str(_controller.get_active_tool_id()).is_equal("test_tool_b")


# --- Context ---

## Updating the context while a tool is active notifies it via
## `scene_changed`.
func test_set_context_notifies_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var editor_config = EditorConfig.new(World.settings.tile_size)
	var context = ToolContext.new(_controller.get_context().editor_context, editor_config, null)

	_controller.set_context(context)

	assert_bool(_tool_a._scene_changed_called).is_true()
	assert_int(_tool_a._scene_changed_count).is_equal(1)


## Updating the context without an active tool is a safe no-op.
func test_set_context_without_active_tool_is_safe() -> void:
	var editor_config = EditorConfig.new(World.settings.tile_size)
	var context = ToolContext.new(_controller.get_context().editor_context, editor_config, null)

	_controller.set_context(context)

	assert_object(_controller.get_context()).is_equal(context)
	assert_bool(_tool_a._scene_changed_called).is_false()


# --- Input forwarding ---

func test_process_input_forwards_to_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var event = InputEventMouseButton.new()

	_tool_a._input_consumed = true
	assert_bool(_controller.process_input(event)).is_true()

	_tool_a._input_consumed = false
	assert_bool(_controller.process_input(event)).is_false()


func test_process_input_returns_false_with_no_active_tool() -> void:
	var event = InputEventMouseButton.new()

	assert_bool(_controller.process_input(event)).is_false()


func test_draw_over_viewport_forwards_control_to_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var control = auto_free(Control.new())

	_controller.draw_over_viewport(control)

	assert_bool(_tool_a._draw_called).is_true()
	assert_object(_tool_a._draw_control).is_equal(control)


# --- Scene change deactivation ---

## When the edited scene is not an authoring scene (is_authoring == false),
## the active tool is deactivated: exit is called and the active tool is
## cleared.
func test_scene_change_non_authoring_deactivates_tool() -> void:
	_controller.set_active_tool("test_tool_a")

	var editor_context: EditorContext = _controller.get_context().editor_context
	editor_context.is_authoring = false
	_controller.notify_scene_changed()

	assert_bool(_tool_a._exit_called).is_true()
	assert_object(_controller.get_active_tool()).is_null()
	assert_str(_controller.get_active_tool_id()).is_empty()


## When is_authoring stays true, the tool receives scene_changed but stays active.
func test_scene_change_authoring_keeps_tool_active() -> void:
	_controller.set_active_tool("test_tool_a")

	var editor_context: EditorContext = _controller.get_context().editor_context
	editor_context.is_authoring = true
	_controller.notify_scene_changed()

	assert_bool(_tool_a._exit_called).is_false()
	assert_object(_controller.get_active_tool()).is_equal(_tool_a)


## Leaving the authoring scene deactivates the tool; returning to one
## reactivates the tool the user had selected.
func test_scene_change_reactivates_previous_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var editor_context: EditorContext = _controller.get_context().editor_context

	editor_context.is_authoring = false
	_controller.notify_scene_changed()
	assert_str(_controller.get_active_tool_id()).is_empty()

	editor_context.is_authoring = true
	_controller.notify_scene_changed()

	assert_str(_controller.get_active_tool_id()).is_equal("test_tool_a")
	assert_int(_tool_a._enter_count).is_equal(2)


## Returning to an authoring scene without a previously selected tool leaves the
## controller idle instead of activating an arbitrary tool.
func test_scene_change_does_not_activate_tool_on_its_own() -> void:
	var editor_context: EditorContext = _controller.get_context().editor_context
	editor_context.is_authoring = true

	_controller.notify_scene_changed()

	assert_object(_controller.get_active_tool()).is_null()


## When the context has no editor context, the scene change is ignored and the
## active tool stays active.
func test_notify_scene_changed_ignores_null_editor_context() -> void:
	_controller.set_active_tool("test_tool_a")
	var editor_config = EditorConfig.new(World.settings.tile_size)
	var context = ToolContext.new(null, editor_config, null)
	_controller.set_context(context)
	_controller.notify_scene_changed()

	assert_bool(_tool_a._exit_called).is_false()
	assert_object(_controller.get_active_tool()).is_equal(_tool_a)


# --- Edited signal forwarding ---

## The controller forwards the active tool's `edited` signal.
func test_edited_signal_is_forwarded_from_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array[int] = [0]
	_controller.edited.connect(func() -> void: received[0] += 1)

	_tool_a.notify_edited()

	assert_int(received[0]).is_equal(1)


## An inactive tool's `edited` signal is not forwarded.
func test_edited_signal_is_not_forwarded_from_inactive_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array[int] = [0]
	_controller.edited.connect(func() -> void: received[0] += 1)

	_tool_b.notify_edited()

	assert_int(received[0]).is_equal(0)


## Deactivating a tool disconnects its forwarding, so a late emit is ignored.
func test_edited_signal_disconnects_on_deactivation() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array[int] = [0]
	_controller.edited.connect(func() -> void: received[0] += 1)

	_controller.cleanup()
	_tool_a.notify_edited()

	assert_int(received[0]).is_equal(0)


## The `edited` forwarding is not connected twice when the tool's signal is
## already connected, so an emit is still forwarded exactly once.
func test_connect_edited_skips_when_already_connected() -> void:
	_controller.set_active_tool("test_tool_a")
	_controller._connect_edited(_tool_a)
	var received: Array[int] = [0]
	_controller.edited.connect(func() -> void: received[0] += 1)

	_tool_a.notify_edited()

	assert_int(received[0]).is_equal(1)


# --- Selection signal forwarding ---

## The controller forwards the active tool's `selection_changed` signal.
func test_selection_changed_is_forwarded_from_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)
	var marker: MarkerBrush = auto_free(MarkerBrush.new())

	_tool_a.select_marker(marker)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(marker)


## An inactive tool's selection change is not forwarded.
func test_selection_changed_is_not_forwarded_from_inactive_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)

	_tool_b.select_marker(null)

	assert_array(received).has_size(0)


## The `selection_changed` forwarding is not connected twice when the tool's
## signal is already connected, so a selection is still forwarded exactly once.
func test_connect_selection_changed_skips_when_already_connected() -> void:
	_controller.set_active_tool("test_tool_a")
	_controller._connect_selection_changed(_tool_a)
	var received: Array = []
	_controller.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)
	var marker: MarkerBrush = auto_free(MarkerBrush.new())

	_tool_a.select_marker(marker)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(marker)


## Activating another tool announces an empty selection so the dock stops
## editing a marker the new tool does not track.
func test_activating_tool_emits_empty_selection() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)

	_controller.set_active_tool("test_tool_b")

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


## Leaving authoring mode announces an empty selection.
func test_leaving_authoring_scene_emits_empty_selection() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(marker: MarkerBrush) -> void: received.append(marker)
	)

	var editor_context: EditorContext = _controller.get_context().editor_context
	editor_context.is_authoring = false
	_controller.notify_scene_changed()

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


# --- Stage 7 regression: generalized selection forwarding ---

## Stage 7 generalized `selection_changed` to `SemanticBrush`. A
## ConnectionPointBrush selection must be forwarded like any other brush.
func test_selection_changed_forwards_connection_point_brush() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())

	_tool_a.emit_selection(connection)

	assert_array(received).has_size(1)
	assert_object(received[0]).is_equal(connection)
	assert_bool(received[0] is ConnectionPointBrush).is_true()


## After switching away, the previous tool's selection changes are ignored.
func test_selection_changed_disconnects_previous_tool_on_switch() -> void:
	_controller.set_active_tool("test_tool_a")
	var received: Array = []
	_controller.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)
	_controller.set_active_tool("test_tool_b")
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())

	_tool_a.emit_selection(connection)

	# Only the empty selection from the switch itself was forwarded.
	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


## Switching away from a tool with a connection selected announces an empty
## selection exactly once.
func test_switching_tools_clears_connection_selection() -> void:
	_controller.set_active_tool("test_tool_a")
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	_tool_a.emit_selection(connection)
	var received: Array = []
	_controller.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	_controller.set_active_tool("test_tool_b")

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


## Leaving authoring mode with a connection selected announces an empty
## selection exactly once.
func test_leaving_authoring_scene_clears_connection_selection() -> void:
	_controller.set_active_tool("test_tool_a")
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	_tool_a.emit_selection(connection)
	var received: Array = []
	_controller.selection_changed.connect(
		func(brush: SemanticBrush) -> void: received.append(brush)
	)

	var editor_context: EditorContext = _controller.get_context().editor_context
	editor_context.is_authoring = false
	_controller.notify_scene_changed()

	assert_array(received).has_size(1)
	assert_object(received[0]).is_null()


# --- Cleanup ---

func test_cleanup_exits_active_tool() -> void:
	_controller.set_active_tool("test_tool_a")
	_controller.cleanup()

	assert_bool(_tool_a._exit_called).is_true()
	assert_object(_controller.get_active_tool()).is_null()
	assert_str(_controller.get_active_tool_id()).is_empty()
