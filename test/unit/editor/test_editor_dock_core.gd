# gdlint:ignore=max-file-lines,max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
## EchoWorldEditorDock non-rendering logic tests.
##
## `EchoWorldEditorDock` extends the editor-only `EditorDock` virtual class, so
## `EchoWorldEditorDock.new()` returns null outside the running editor and the
## scene instantiates as a script-less placeholder. The dock's state handling is
## still headless-testable: these tests build a copy of the real `editor_dock.gd`
## source with its base changed to `Control` and its `class_name` removed. The
## copy runs the same statements as production (including the CoverageRecorder
## calls the coverage runner inserts), against a minimal node tree that mirrors
## the paths in the dock's own constants. This follows the pattern in
## `test_plugin.gd`.
##
## Covered here: context/config/tool-controller/editor-interface setters, signal
## wiring delegates, tool-switch delegates, preference read/write, bake
## status/artifact state, and the pure count-text helper.
##
## Deliberately left uncovered (documented exclusion): code that needs a live
## editor viewport or window. `_center_2d_viewport()` mutates the editor 2D
## canvas transform, `_handle_navigation()` selects nodes through a real
## `EditorInterface`, and `show_overwrite_confirmation()` calls `popup_centered()`
## on a live dialog. Only their headless-safe null guards are exercised; forcing
## those paths would mean brittle GUI tests with no separable logic to assert.
## Visual layout of the dock scene is covered by the scene-authoring tests in
## `test_editor_dock_config.gd`, `test_editor_dock_validation.gd` and
## `test_editor_dock_bake.gd`.
extends GdUnitTestSuite

const DOCK_SCRIPT_PATH: String = "res://addons/echo_world_editor/ui/editor_dock.gd"

var _dock_script: GDScript = null
var _dock: Variant = null
var _config: EditorConfig = null
var _controller: ToolController = null

var _bake_emitted: bool = false
var _overwrite_emitted: bool = false
var _open_scene_path: String = ""
var _revalidate_emitted: bool = false


func before_test() -> void:
	BrushRegistry.init()
	_bake_emitted = false
	_overwrite_emitted = false
	_open_scene_path = ""
	_revalidate_emitted = false
	_dock_script = _build_headless_dock_script()
	_dock = auto_free(_dock_script.call("new"))
	_config = EditorConfig.new(32)
	_controller = ToolController.new()
	_register_tools()
	_build_dock_tree(_dock)
	_dock.call("_ready")


func after_test() -> void:
	BrushRegistry.reset()
	_dock = null
	_dock_script = null
	_config = null
	_controller = null


# --- Harness sanity ------------------------------------------------------


## The headless copy compiles and instantiates, so production dock statements
## can be exercised without a live editor dock.
func test_headless_copy_runs_production_logic() -> void:
	assert_object(_dock).is_not_null()
	assert_str(_dock.get_class()).is_equal("Control")
	assert_object(_dock.get("_editor_context")).is_null()
	assert_object(_dock.get("tool_controller")).is_null()


# --- Context, config, controller and editor-interface setters -------------


## set_context() stores the context and derives the status, tool-button and
## bake-button state from it.
func test_set_context_updates_status_and_button_state() -> void:
	var context := EditorContext.new()
	context.is_authoring = true
	context.status = EditorContext.STATUS_AUTHORING
	context.current_scene_path = "res://scenes/rooms/test_room.tscn"

	_dock.call("set_context", context)

	assert_object(_dock.get("_editor_context")).is_equal(context)
	assert_str(_label(EchoWorldEditorDock.TITLE_LABEL_PATH).text).is_equal(
		EchoWorldEditorDock.TITLE
	)
	assert_str(_label(EchoWorldEditorDock.STATUS_LABEL_PATH).text).is_equal(
		EchoWorldEditorDock.status_text(context)
	)
	assert_bool(_button(EchoWorldEditorDock.BAKE_BUTTON_PATH).disabled).is_false()
	assert_bool(_check(EchoWorldEditorDock.SELECT_TOOL_BUTTON_PATH).disabled).is_false()


## clear() resets the dock to the no-scene state and clears bake state too.
func test_clear_resets_context_and_bake_state() -> void:
	var context := EditorContext.new()
	context.is_authoring = true
	context.current_scene_path = "res://scenes/rooms/test_room.tscn"
	_dock.call("set_context", context)
	_dock.call("set_bake_status", "Baking...")
	_dock.call("show_bake_artifacts", "res://a.tres", "res://b.tscn")

	_dock.call("clear")

	assert_object(_dock.get("_editor_context")).is_null()
	assert_str(_label(EchoWorldEditorDock.STATUS_LABEL_PATH).text).is_equal(
		EditorContext.STATUS_NO_SCENE
	)
	assert_str(_dock.get("_bake_runtime_path")).is_equal("")
	assert_bool(_node(EchoWorldEditorDock.BAKE_STATUS_LABEL_PATH).visible).is_false()
	assert_bool(_node(EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH).visible).is_false()


## set_config(null) stores the null reference and returns without syncing.
func test_set_config_null_is_safe() -> void:
	_dock.call("set_config", null)

	assert_object(_dock.get("config")).is_null()


## set_config() mirrors cell size and the three preferences into the dock.
func test_set_config_syncs_cell_size_and_preferences() -> void:
	_config.set_cell_size(16)
	_config.set_grid_visible(false)
	_config.set_snap_enabled(false)
	_config.set_preview_visible(false)

	_dock.call("set_config", _config)

	assert_str(_label(EchoWorldEditorDock.CELL_SIZE_LABEL_PATH).text).is_equal(
		"Cell size: 16 px"
	)
	assert_bool(_check(EchoWorldEditorDock.SHOW_GRID_BUTTON_PATH).is_pressed()).is_false()
	assert_bool(_check(EchoWorldEditorDock.SNAP_ENABLED_BUTTON_PATH).is_pressed()).is_false()
	assert_bool(_check(EchoWorldEditorDock.SHOW_PREVIEW_BUTTON_PATH).is_pressed()).is_false()


## set_tool_controller() stores the controller and refreshes button states.
func test_set_tool_controller_stores_reference() -> void:
	_controller.set_active_tool("marker_tool")

	_dock.call("set_tool_controller", _controller)

	assert_object(_dock.get("tool_controller")).is_equal(_controller)
	assert_bool(_check(EchoWorldEditorDock.MARKER_TOOL_BUTTON_PATH).is_pressed()).is_true()


## set_editor_interface(null) stores the null reference; navigation and undo
## helpers no-op safely without a live editor.
func test_editor_interface_null_guards_are_headless_safe() -> void:
	_dock.call("set_editor_interface", null)

	assert_object(_dock.get("_editor_interface")).is_null()
	assert_object(_dock.call("_get_editor_undo_redo")).is_null()
	_dock.call("_handle_navigation", null)
	_dock.call("_center_2d_viewport", Vector2.ZERO)
	assert_object(_dock.get("_editor_interface")).is_null()


## _get_cell_center uses the injected cell size and falls back to the default
## when no config is present.
func test_get_cell_center_uses_config_then_default() -> void:
	var cell_center: Vector2 = _dock.call("_get_cell_center", Vector2i(1, 1))
	assert_vector(cell_center).is_equal(Vector2(48.0, 48.0))

	_config.set_cell_size(64)
	_dock.call("set_config", _config)
	cell_center = _dock.call("_get_cell_center", Vector2i(1, 1))
	assert_vector(cell_center).is_equal(Vector2(96.0, 96.0))


# --- Signal wiring delegates ---------------------------------------------


## The wired Bake, open-scene and overwrite buttons emit the dock's bake
## signals with the cached runtime path.
func test_bake_signal_delegates() -> void:
	_dock.bake_requested.connect(_on_bake_requested, CONNECT_ONE_SHOT)
	_dock.bake_scene_open_requested.connect(_capture_open_scene_path, CONNECT_ONE_SHOT)
	_dock.bake_overwrite_confirmed.connect(_on_overwrite_confirmed, CONNECT_ONE_SHOT)
	_dock.call("show_bake_artifacts", "res://room.tres", "res://runtime.tscn")

	_button(EchoWorldEditorDock.BAKE_BUTTON_PATH).pressed.emit()
	_button(EchoWorldEditorDock.BAKE_OPEN_SCENE_BUTTON_PATH).pressed.emit()
	_dock.get_node_or_null(EchoWorldEditorDock.BAKE_OVERWRITE_DIALOG_PATH).confirmed.emit()

	assert_bool(_bake_emitted).is_true()
	assert_str(_open_scene_path).is_equal("res://runtime.tscn")
	assert_bool(_overwrite_emitted).is_true()


## The wired Revalidate button emits revalidate_requested.
func test_revalidate_signal_delegate() -> void:
	_dock.revalidate_requested.connect(_on_revalidate_requested, CONNECT_ONE_SHOT)

	_button(EchoWorldEditorDock.VALIDATION_REVALIDATE_BUTTON_PATH).pressed.emit()

	assert_bool(_revalidate_emitted).is_true()


## Pressing a wired preference toggle writes the value back to EditorConfig.
func test_preference_toggle_delegates_write_to_config() -> void:
	_dock.call("set_config", _config)

	_check(EchoWorldEditorDock.SHOW_GRID_BUTTON_PATH).toggled.emit(false)
	_check(EchoWorldEditorDock.SNAP_ENABLED_BUTTON_PATH).toggled.emit(false)
	_check(EchoWorldEditorDock.SHOW_PREVIEW_BUTTON_PATH).toggled.emit(false)

	assert_bool(_config.is_grid_visible()).is_false()
	assert_bool(_config.is_snap_enabled()).is_false()
	assert_bool(_config.is_preview_visible()).is_false()


## Toggle handlers are no-ops when no config reference is held.
func test_preference_toggle_delegates_safe_without_config() -> void:
	_dock.call("_on_show_grid_toggled", false)
	_dock.call("_on_snap_enabled_toggled", false)
	_dock.call("_on_show_preview_visible_toggled", false)

	assert_object(_dock.get("config")).is_null()


# --- Tool-switching delegates --------------------------------------------


## The four tool-button delegates switch the controller's active tool.
func test_tool_button_delegates_switch_active_tool() -> void:
	_dock.call("set_tool_controller", _controller)

	_dock.call("_on_select_tool_button_pressed")
	assert_str(_controller.get_active_tool_id()).is_equal("select_tool")
	_dock.call("_on_brush_tool_button_pressed")
	assert_str(_controller.get_active_tool_id()).is_equal("brush_tool")
	_dock.call("_on_marker_tool_button_pressed")
	assert_str(_controller.get_active_tool_id()).is_equal("marker_tool")
	_dock.call("_on_connection_tool_button_pressed")
	assert_str(_controller.get_active_tool_id()).is_equal("connection_tool")


## Tool-button toggles keep the four buttons mutually exclusive.
func test_tool_toggle_delegates_keep_buttons_exclusive() -> void:
	_dock.call("set_tool_controller", _controller)

	_dock.call("_on_brush_tool_button_toggled", true)

	assert_str(_controller.get_active_tool_id()).is_equal("brush_tool")
	assert_bool(_check(EchoWorldEditorDock.BRUSH_TOOL_BUTTON_PATH).is_pressed()).is_true()
	assert_bool(_check(EchoWorldEditorDock.SELECT_TOOL_BUTTON_PATH).is_pressed()).is_false()
	assert_bool(_check(EchoWorldEditorDock.MARKER_TOOL_BUTTON_PATH).is_pressed()).is_false()
	assert_bool(_check(EchoWorldEditorDock.CONNECTION_TOOL_BUTTON_PATH).is_pressed()).is_false()


## Tool delegates are safe no-ops when no controller reference is held.
func test_tool_delegates_safe_without_controller() -> void:
	_dock.call("_on_select_tool_button_pressed")
	_dock.call("_on_brush_tool_button_pressed")
	_dock.call("_on_marker_tool_button_pressed")
	_dock.call("_on_connection_tool_button_pressed")

	assert_bool(_dock.call("_is_brush_tool_active")).is_false()
	assert_bool(_dock.call("_is_marker_tool_active")).is_false()
	assert_bool(_dock.call("_is_connection_tool_active")).is_false()


## set_selected_marker tracks a brush and clearing it hides the properties
## section; null and stale references are handled safely.
func test_selected_marker_delegate_handles_brush_and_null() -> void:
	_authoring_context()
	_dock.call("set_tool_controller", _controller)
	var marker: MarkerBrush = auto_free(MarkerBrush.new())

	_dock.call("set_selected_marker", marker)
	assert_object(_dock.get("_selected_marker")).is_equal(marker)
	assert_bool(_node(EchoWorldEditorDock.MARKER_PROPS_SECTION_PATH).visible).is_true()

	_dock.call("clear_selected_marker")
	assert_object(_dock.get("_selected_marker")).is_null()
	assert_bool(_node(EchoWorldEditorDock.MARKER_PROPS_SECTION_PATH).visible).is_false()

	_dock.call("set_selected_marker", null)
	assert_object(_dock.get("_selected_marker")).is_null()


## set_selected_connection tracks a brush and clearing it hides the properties
## section; null and stale references are handled safely.
func test_selected_connection_delegate_handles_brush_and_null() -> void:
	_authoring_context()
	_dock.call("set_tool_controller", _controller)
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())

	_dock.call("set_selected_connection", connection)
	assert_object(_dock.get("_selected_connection")).is_equal(connection)
	assert_bool(_node(EchoWorldEditorDock.CONNECTION_PROPS_SECTION_PATH).visible).is_true()

	_dock.call("clear_selected_connection")
	assert_object(_dock.get("_selected_connection")).is_null()
	assert_bool(_node(EchoWorldEditorDock.CONNECTION_PROPS_SECTION_PATH).visible).is_false()

	_dock.call("set_selected_connection", null)
	assert_object(_dock.get("_selected_connection")).is_null()


## Marker property edits fall back to direct assignment without an editor
## undo/redo manager, and the population guard suppresses echo writes.
func test_marker_property_edits_use_headless_fallback() -> void:
	_authoring_context()
	var marker: MarkerBrush = auto_free(MarkerBrush.new())
	_dock.call("set_selected_marker", marker)

	_dock.call("_on_content_id_changed", "hero")
	_dock.call("_on_marker_id_changed", "spawn_1")
	assert_str(String(marker.content_id)).is_equal("hero")
	assert_str(String(marker.marker_id)).is_equal("spawn_1")

	_dock.set("_populating_fields", true)
	_dock.call("_on_content_id_changed", "ignored")
	_dock.set("_populating_fields", false)
	assert_str(String(marker.content_id)).is_equal("hero")


## Connection property edits fall back to direct assignment without an editor
## undo/redo manager, and the population guard suppresses echo writes.
func test_connection_property_edits_use_headless_fallback() -> void:
	_authoring_context()
	var connection: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	_dock.call("set_selected_connection", connection)

	_dock.call("_on_connection_id_changed", "door_a")
	_dock.call("_on_connection_size_x_changed", 3.0)
	_dock.call("_on_connection_size_y_changed", 2.0)
	assert_str(String(connection.connection_id)).is_equal("door_a")
	assert_vector(connection.size).is_equal(Vector2i(3, 2))

	_dock.set("_populating_connection_fields", true)
	_dock.call("_on_connection_id_changed", "ignored")
	_dock.set("_populating_connection_fields", false)
	assert_str(String(connection.connection_id)).is_equal("door_a")


# --- Bake state (no rendering) -------------------------------------------


## set_bake_status and set_bake_enabled only change label/button state.
func test_bake_status_and_enabled_toggle() -> void:
	_dock.call("set_bake_status", "Baking...")
	var status_label: Label = _label(EchoWorldEditorDock.BAKE_STATUS_LABEL_PATH)
	assert_str(status_label.text).is_equal("Baking...")
	assert_bool(status_label.visible).is_true()

	_dock.call("set_bake_status", "")
	assert_str(status_label.text).is_equal("")
	assert_bool(status_label.visible).is_false()

	_dock.call("set_bake_enabled", false)
	assert_bool(_button(EchoWorldEditorDock.BAKE_BUTTON_PATH).disabled).is_true()
	_dock.call("set_bake_enabled", true)
	assert_bool(_button(EchoWorldEditorDock.BAKE_BUTTON_PATH).disabled).is_false()


## show/hide bake artifacts cache the runtime path for the open-scene signal.
func test_bake_artifacts_state() -> void:
	_dock.call(
		"show_bake_artifacts",
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn"
	)

	assert_str(_label(EchoWorldEditorDock.BAKE_ROOM_DATA_LABEL_PATH).text).is_equal(
		"res://resources/rooms/test_room_data.tres"
	)
	assert_str(_label(EchoWorldEditorDock.BAKE_RUNTIME_LABEL_PATH).text).is_equal(
		"res://scenes/rooms/test_room_runtime.tscn"
	)
	assert_bool(_node(EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH).visible).is_true()
	assert_str(_dock.get("_bake_runtime_path")).is_equal(
		"res://scenes/rooms/test_room_runtime.tscn"
	)

	_dock.call("hide_bake_artifacts")
	assert_bool(_node(EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH).visible).is_false()
	assert_str(_dock.get("_bake_runtime_path")).is_equal("")


# --- Pure helpers ---------------------------------------------------------


## _counts_text is the pure formatter shared by the validation status and
## header labels.
func test_counts_text_formats_errors_and_warnings() -> void:
	assert_str(EchoWorldEditorDock._counts_text(0, 0)).is_equal("")
	assert_str(EchoWorldEditorDock._counts_text(1, 0)).is_equal("1 error")
	assert_str(EchoWorldEditorDock._counts_text(2, 0)).is_equal("2 errors")
	assert_str(EchoWorldEditorDock._counts_text(0, 1)).is_equal("1 warning")
	assert_str(EchoWorldEditorDock._counts_text(3, 4)).is_equal("3 errors, 4 warnings")


## set_validation_issues([]) selects the empty state only for authoring scenes.
func test_empty_validation_state_is_context_dependent() -> void:
	var empty: Array[ValidationIssue] = []
	_authoring_context()
	_dock.call("set_validation_issues", empty)
	assert_bool(_node(EchoWorldEditorDock.VALIDATION_EMPTY_LABEL_PATH).visible).is_true()

	_dock.call("set_context", null)
	_dock.call("set_validation_issues", empty)
	assert_bool(_node(EchoWorldEditorDock.VALIDATION_EMPTY_LABEL_PATH).visible).is_false()
	assert_bool(_node(EchoWorldEditorDock.VALIDATION_RESULTS_PATH).visible).is_false()


# --- Helpers --------------------------------------------------------------


## Build a headless copy that runs the production statements. Replacing the
## base and removing the global name keeps every line number, so the recorder
## calls embedded by the coverage tool still report the production file.
func _build_headless_dock_script() -> GDScript:
	var source := FileAccess.get_file_as_string(DOCK_SCRIPT_PATH)
	source = source.replace("class_name EchoWorldEditorDock", "")
	source = source.replace("extends EditorDock", "extends Control")
	if (source.contains("class_name EchoWorldEditorDock")
		or not source.contains("extends Control")):
		push_error("editor_dock.gd no longer extends EditorDock; update the headless harness")
	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessEchoWorldEditorDock.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless dock harness: %s" % error)
	return script


func _register_tools() -> void:
	_controller.register_tool(SelectTool.new())
	_controller.register_tool(BrushTool.new())
	_controller.register_tool(MarkerTool.new())
	_controller.register_tool(ConnectionTool.new())


## A minimal node tree matching every path the dock reads through
## get_node_or_null(), so state changes reach real nodes instead of no-ops.
func _build_dock_tree(dock: Node) -> void:
	var vbox := _add(dock, "VBoxContainer", VBoxContainer.new())
	_add(vbox, "title_label", Label.new())
	_add(vbox, "status_label", Label.new())
	_add(vbox, "show_grid_button", CheckButton.new())
	_add(vbox, "snap_enabled_button", CheckButton.new())
	_add(vbox, "show_preview_button", CheckButton.new())
	_add(vbox, "cell_size_label", Label.new())
	_add(vbox, "select_tool_button", CheckButton.new())
	_add(vbox, "brush_tool_button", CheckButton.new())
	_add(vbox, "marker_tool_button", CheckButton.new())
	_add(vbox, "connection_tool_button", CheckButton.new())
	_add(vbox, "brush_type_option_button", OptionButton.new())
	_add(vbox, "validation_status_label", Label.new())

	var marker_placement := _add(vbox, "MarkerPlacement", VBoxContainer.new())
	_add(marker_placement, "marker_type_option_button", OptionButton.new())
	var marker_props := _add(vbox, "MarkerProperties", VBoxContainer.new())
	_add(marker_props, "marker_property_type_option_button", OptionButton.new())
	_add(marker_props, "content_id_line_edit", LineEdit.new())
	_add(marker_props, "marker_id_line_edit", LineEdit.new())

	var connection_placement := _add(vbox, "ConnectionPlacement", VBoxContainer.new())
	_add(connection_placement, "connection_side_option_button", OptionButton.new())
	var connection_props := _add(vbox, "ConnectionProperties", VBoxContainer.new())
	_add(connection_props, "connection_side_option_button", OptionButton.new())
	_add(connection_props, "connection_id_line_edit", LineEdit.new())
	_add(connection_props, "connection_size_x", SpinBox.new())
	_add(connection_props, "connection_size_y", SpinBox.new())

	var validation := _add(vbox, "validation_results", VBoxContainer.new())
	var header := _add(validation, "validation_header", VBoxContainer.new())
	_add(header, "validation_counts_label", Label.new())
	_add(header, "validation_safe_to_bake_label", Label.new())
	var scroll := _add(validation, "validation_scroll_container", ScrollContainer.new())
	_add(scroll, "validation_issue_list", VBoxContainer.new())
	_add(validation, "validation_empty_label", Label.new())
	_add(validation, "validation_revalidate_button", Button.new())

	var bake := _add(vbox, "bake_section", VBoxContainer.new())
	_add(bake, "bake_button", Button.new())
	_add(bake, "bake_status_label", Label.new())
	var artifacts := _add(bake, "bake_artifacts_container", VBoxContainer.new())
	_add(artifacts, "bake_room_data_label", Label.new())
	_add(artifacts, "bake_runtime_label", Label.new())
	_add(artifacts, "bake_open_scene_button", Button.new())
	_add(bake, "bake_overwrite_dialog", ConfirmationDialog.new())

	# The three preference toggles are wired in editor_dock.tscn, not in _ready().
	_check(EchoWorldEditorDock.SHOW_GRID_BUTTON_PATH).toggled.connect(
		Callable(_dock, "_on_show_grid_toggled")
	)
	_check(EchoWorldEditorDock.SNAP_ENABLED_BUTTON_PATH).toggled.connect(
		Callable(_dock, "_on_snap_enabled_toggled")
	)
	_check(EchoWorldEditorDock.SHOW_PREVIEW_BUTTON_PATH).toggled.connect(
		Callable(_dock, "_on_show_preview_visible_toggled")
	)


func _add(parent: Node, name: String, node: Node) -> Node:
	node.name = name
	parent.add_child(node)
	return node


func _node(path: String) -> Node:
	return _dock.get_node_or_null(path)


func _label(path: String) -> Label:
	return _node(path) as Label


func _button(path: String) -> Button:
	return _node(path) as Button


func _check(path: String) -> CheckButton:
	return _node(path) as CheckButton


func _authoring_context() -> void:
	var context := EditorContext.new()
	context.is_authoring = true
	context.status = EditorContext.STATUS_AUTHORING
	context.current_scene_path = "res://scenes/rooms/test_room.tscn"
	_dock.call("set_context", context)


func _on_bake_requested() -> void:
	_bake_emitted = true


func _on_overwrite_confirmed() -> void:
	_overwrite_emitted = true


func _on_revalidate_requested() -> void:
	_revalidate_emitted = true


func _capture_open_scene_path(runtime_path: String) -> void:
	_open_scene_path = runtime_path
@warning_ignore_restore("inferred_declaration", "unsafe_method_access", \
	"unsafe_property_access", "unsafe_call_argument")
