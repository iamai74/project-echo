## Tool unit tests.
##
## The `Tool` base class is a plain `RefCounted` with a virtual interface and
## safe no-op defaults. These tests verify instantiation, default behaviour,
## lifecycle safety, and subclass override mechanics, following the project's
## headless-test convention (see `test_editor_context.gd` and
## `test_editor_config.gd`).
##
## No concrete editor tools are tested yet (none exist); local test subclasses
## are defined inside this file.
extends GdUnitTestSuite


# --- Test Tool subclass ---
## A minimal Tool subclass that records enter/exit/process_input calls so the
## test suite can verify the controller's routing behaviour.
class _RecordingTool extends Tool:
	var _enter_called: bool = false
	var _exit_called: bool = false
	var _input_result: bool = false
	var _enter_context: ToolContext = null
	var _draw_called: bool = false
	var _draw_control: Control = null

	func get_id() -> String:
		return "test_recording_tool"

	func enter(context: ToolContext) -> void:
		_enter_called = true
		_enter_context = context

	func exit() -> void:
		_exit_called = true

	func process_input(_event: InputEvent) -> bool:
		return _input_result

	func draw_over_viewport(viewport_control: Control) -> void:
		_draw_called = true
		_draw_control = viewport_control


# --- Instantiation ---

func test_tool_instantiates_as_refcounted() -> void:
	var tool = auto_free(Tool.new())

	assert_object(tool).is_not_null()
	assert_bool(tool is Tool).is_true()
	assert_bool(tool is RefCounted).is_true()


# --- Default behaviour ---

func test_default_get_id_returns_tool() -> void:
	var tool = auto_free(Tool.new())

	assert_str(tool.get_id()).is_equal("tool")


func test_default_get_name_returns_class_name() -> void:
	var tool = auto_free(Tool.new())

	assert_str(tool.get_name()).is_equal("Tool")


func test_default_process_input_returns_false() -> void:
	var tool = auto_free(Tool.new())
	var event = InputEventMouseButton.new()

	assert_bool(tool.process_input(event)).is_false()


# --- Lifecycle safety (no-op defaults) ---

## enter, exit, draw_over_viewport and scene_changed are safe no-ops on the
## base class. A ToolContext is built with null editor_interface so the test
## runs headless without touching editor singletons.
func test_lifecycle_methods_are_safe_no_ops() -> void:
	var context = _make_headless_context()
	var control = auto_free(Control.new())
	var tool = auto_free(Tool.new())

	tool.enter(context)
	tool.exit()
	tool.draw_over_viewport(control)
	tool.scene_changed()


# --- Subclass override ---

func test_subclass_get_id_returns_custom_id() -> void:
	var tool = auto_free(_RecordingTool.new())

	assert_str(tool.get_id()).is_equal("test_recording_tool")


func test_subclass_enter_is_called_with_context() -> void:
	var context = _make_headless_context()
	var tool = auto_free(_RecordingTool.new())

	tool.enter(context)

	assert_bool(tool._enter_called).is_true()
	assert_object(tool._enter_context).is_not_null()


func test_subclass_exit_is_called() -> void:
	var tool = auto_free(_RecordingTool.new())

	tool.exit()

	assert_bool(tool._exit_called).is_true()


func test_subclass_process_input_returns_controlled_value() -> void:
	var tool = auto_free(_RecordingTool.new())
	var event = InputEventMouseButton.new()

	tool._input_result = true
	assert_bool(tool.process_input(event)).is_true()

	tool._input_result = false
	assert_bool(tool.process_input(event)).is_false()


func test_subclass_draw_receives_viewport_control() -> void:
	var tool = auto_free(_RecordingTool.new())
	var control = auto_free(Control.new())

	tool.draw_over_viewport(control)

	assert_bool(tool._draw_called).is_true()
	assert_object(tool._draw_control).is_equal(control)


# --- Helpers ---

## Build a ToolContext suitable for headless tests: real EditorContext and
## EditorConfig, but a null editor_interface.
func _make_headless_context() -> ToolContext:
	var editor_context = EditorContext.new()
	var editor_config = EditorConfig.new(World.settings.tile_size)
	return ToolContext.new(editor_context, editor_config, null)
