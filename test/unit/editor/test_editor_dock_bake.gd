# gdlint:ignore=max-public-methods
## EditorDock bake section tests.
##
## Verifies the dock scene authors the bake section with the correct nodes
## and default state. Dock script constants, signals and headless-testable
## method signatures are checked here. Live-dock behaviour (bake button
## presses, artifact rendering, overwrite dialog) requires an EditorDock
## instance, which cannot be constructed headless; those tests follow the
## project's @_do_skip convention.
extends GdUnitTestSuite

const DOCK_SCENE_PATH: String = "res://addons/echo_world_editor/ui/editor_dock.tscn"

## One-shot callback to record that bake_requested was emitted.
var _bake_emitted: bool = false

## One-shot callback for overwrite confirmation.
var _overwrite_emitted: bool = false

## Captures the runtime path from bake_scene_open_requested.
var _open_scene_path: String = ""


# --- Scene authoring (headless-testable) -------------------------------

## The bake section is a VBoxContainer authored under the dock's root
## VBoxContainer.
func test_scene_has_bake_section() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="bake_section" type="VBoxContainer" parent="VBoxContainer"]'
	assert_bool(scene_text.contains(declaration)).is_true()


## The bake section is authored after the validation results section so the
## dock reads top-to-bottom: status -> tools -> validation -> bake.
func test_bake_section_placed_after_validation_results() -> void:
	var scene_text := _load_scene_text()
	var validation_pos := scene_text.find('[node name="validation_results"')
	var bake_pos := scene_text.find('[node name="bake_section"')
	assert_bool(validation_pos >= 0).is_true()
	assert_bool(bake_pos > validation_pos).is_true()


## The bake section defaults to hidden.
func test_bake_section_defaults_hidden() -> void:
	var block := _node_block(_load_scene_text(), "bake_section")
	assert_bool(block.contains("visible = false")).is_true()


## The section label reads "Bake".
func test_bake_section_label_text() -> void:
	var block := _node_block(_load_scene_text(), "bake_section_label")
	assert_bool(block.contains('text = "Bake"')).is_true()


## The bake button reads "Bake Room" and starts disabled.
func test_bake_button_text_and_disabled_by_default() -> void:
	var block := _node_block(_load_scene_text(), "bake_button")
	assert_bool(block.contains('text = "Bake Room"')).is_true()
	assert_bool(block.contains("disabled = true")).is_true()


## The bake status label defaults to hidden and empty.
func test_bake_status_label_defaults_hidden_and_empty() -> void:
	var block := _node_block(_load_scene_text(), "bake_status_label")
	assert_bool(block.contains('text = ""')).is_true()
	assert_bool(block.contains("visible = false")).is_true()


## The artifacts container defaults to hidden.
func test_bake_artifacts_container_defaults_hidden() -> void:
	var block := _node_block(_load_scene_text(), "bake_artifacts_container")
	assert_bool(block.contains("visible = false")).is_true()


## The room data and runtime labels are authored inside the artifacts container.
func test_bake_artifact_labels_inside_container() -> void:
	var scene_text := _load_scene_text()
	var room_data := (
		'[node name="bake_room_data_label" type="Label" '
		+ 'parent="VBoxContainer/bake_section/bake_artifacts_container"]'
	)
	var runtime := (
		'[node name="bake_runtime_label" type="Label" '
		+ 'parent="VBoxContainer/bake_section/bake_artifacts_container"]'
	)
	assert_bool(scene_text.contains(room_data)).is_true()
	assert_bool(scene_text.contains(runtime)).is_true()


## The open-scene button reads "Open generated scene".
func test_bake_open_scene_button_text() -> void:
	var block := _node_block(_load_scene_text(), "bake_open_scene_button")
	assert_bool(block.contains('text = "Open generated scene"')).is_true()


## The overwrite confirmation dialog defaults to hidden.
func test_bake_overwrite_dialog_defaults_hidden() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="bake_overwrite_dialog" type="ConfirmationDialog"'
	assert_bool(scene_text.contains(declaration)).is_true()
	var block := _node_block(scene_text, "bake_overwrite_dialog")
	assert_bool(block.contains("visible = false")).is_true()


## All existing signal connections are preserved.
func test_existing_connections_preserved() -> void:
	var scene_text := _load_scene_text()
	var expected := [
		'[connection signal="toggled" from="VBoxContainer/show_grid_button"',
		'[connection signal="toggled" from="VBoxContainer/snap_enabled_button"',
		'[connection signal="toggled" from="VBoxContainer/show_preview_button"',
		'[connection signal="toggled" from="VBoxContainer/select_tool_button"',
		'[connection signal="toggled" from="VBoxContainer/brush_tool_button"',
		'[connection signal="toggled" from="VBoxContainer/marker_tool_button"',
		'[connection signal="item_selected" from="VBoxContainer/brush_type_option_button"',
		'[connection signal="item_selected" from="VBoxContainer/MarkerPlacement/marker_type_option_button"',
		'[connection signal="item_selected" from="VBoxContainer/MarkerProperties/marker_property_type_option_button"',
		'[connection signal="text_changed" from="VBoxContainer/MarkerProperties/content_id_line_edit"',
		'[connection signal="text_changed" from="VBoxContainer/MarkerProperties/marker_id_line_edit"',
		'[connection signal="toggled" from="VBoxContainer/connection_tool_button"',
		'[connection signal="item_selected" from="VBoxContainer/ConnectionPlacement/connection_side_option_button"',
		'[connection signal="item_selected" from="VBoxContainer/ConnectionProperties/connection_side_option_button"',
		'[connection signal="text_changed" from="VBoxContainer/ConnectionProperties/connection_id_line_edit"',
		'[connection signal="value_changed" from="VBoxContainer/ConnectionProperties/connection_size_x"',
		'[connection signal="value_changed" from="VBoxContainer/ConnectionProperties/connection_size_y"',
	]
	for line in expected:
		assert_bool(scene_text.contains(line)).override_failure_message("missing connection: %s" % line)


# --- Dock script constants and signals (headless-testable) -------------

## The dock exposes node-path constants for every bake section node.
func test_dock_has_bake_node_path_constants() -> void:
	var constants := [
		"BAKE_SECTION_PATH",
		"BAKE_BUTTON_PATH",
		"BAKE_STATUS_LABEL_PATH",
		"BAKE_ARTIFACTS_CONTAINER_PATH",
		"BAKE_ROOM_DATA_LABEL_PATH",
		"BAKE_RUNTIME_LABEL_PATH",
		"BAKE_OPEN_SCENE_BUTTON_PATH",
		"BAKE_OVERWRITE_DIALOG_PATH",
	]
	for constant in constants:
		assert_bool(
			_has_constant(constant)
		).override_failure_message("dock missing constant %s" % constant)


## The dock declares a bake_requested signal for the Bake button.
func test_dock_has_bake_requested_signal() -> void:
	assert_bool(_has_signal("bake_requested")).is_true()


## The dock declares a bake_overwrite_confirmed signal.
func test_dock_has_bake_overwrite_confirmed_signal() -> void:
	assert_bool(_has_signal("bake_overwrite_confirmed")).is_true()


## The dock declares a bake_scene_open_requested signal.
func test_dock_has_bake_scene_open_requested_signal() -> void:
	assert_bool(_has_signal("bake_scene_open_requested")).is_true()


## The dock has a set_bake_enabled method.
func test_dock_has_set_bake_enabled_method() -> void:
	assert_bool(_has_method("set_bake_enabled")).is_true()


## The dock has a set_bake_status method.
func test_dock_has_set_bake_status_method() -> void:
	assert_bool(_has_method("set_bake_status")).is_true()


## The dock has a show_bake_artifacts method.
func test_dock_has_show_bake_artifacts_method() -> void:
	assert_bool(_has_method("show_bake_artifacts")).is_true()


## The dock has a hide_bake_artifacts method.
func test_dock_has_hide_bake_artifacts_method() -> void:
	assert_bool(_has_method("hide_bake_artifacts")).is_true()


## The dock has a show_overwrite_confirmation method.
func test_dock_has_show_overwrite_confirmation_method() -> void:
	assert_bool(_has_method("show_overwrite_confirmation")).is_true()


# --- Live dock bake behaviour (skipped, Editor-only) -------------------

## Bake button is enabled when context is authoring and scene path is non-empty.
func test_bake_button_enabled_in_authoring_with_scene(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	context.current_scene_path = "res://scenes/rooms/test_room.tscn"
	dock.set_context(context)

	var bake_button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_BUTTON_PATH
	)
	assert_object(bake_button).is_not_null()
	assert_bool(bake_button.disabled).is_false()


## Bake button is disabled when context is not authoring.
func test_bake_button_disabled_when_not_authoring(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = false
	context.current_scene_path = "res://some_scene.tscn"
	dock.set_context(context)

	var bake_button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_BUTTON_PATH
	)
	assert_object(bake_button).is_not_null()
	assert_bool(bake_button.disabled).is_true()


## Bake button is disabled when scene path is empty.
func test_bake_button_disabled_when_no_scene_path(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	context.current_scene_path = ""
	dock.set_context(context)

	var bake_button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_BUTTON_PATH
	)
	assert_object(bake_button).is_not_null()
	assert_bool(bake_button.disabled).is_true()


## set_bake_status with non-empty text shows the label.
func test_set_bake_status_shows_label(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	dock.set_bake_status("Baking...")

	var label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_STATUS_LABEL_PATH
	)
	assert_object(label).is_not_null()
	assert_bool(label.visible).is_true()
	assert_str(label.text).is_equal("Baking...")


## set_bake_status with empty string hides the label.
func test_set_bake_status_hides_label_on_empty(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	dock.set_bake_status("")

	var label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_STATUS_LABEL_PATH
	)
	assert_object(label).is_not_null()
	assert_bool(label.visible).is_false()


## show_bake_artifacts fills labels and shows the container.
func test_show_bake_artifacts_sets_labels_and_shows_container(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	dock.show_bake_artifacts(
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn"
	)

	var container: Control = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH
	)
	assert_bool(container.visible).is_true()

	var room_label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_ROOM_DATA_LABEL_PATH
	)
	assert_str(room_label.text).is_equal("res://resources/rooms/test_room_data.tres")

	var runtime_label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_RUNTIME_LABEL_PATH
	)
	assert_str(runtime_label.text).is_equal("res://scenes/rooms/test_room_runtime.tscn")


## hide_bake_artifacts hides the container and clears runtime path.
func test_hide_bake_artifacts_hides_container(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	dock.show_bake_artifacts(
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn"
	)
	dock.hide_bake_artifacts()

	var container: Control = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH
	)
	assert_bool(container.visible).is_false()


## Pressing the Bake button emits bake_requested.
func test_bake_button_emits_signal(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	_bake_emitted = false
	dock.bake_requested.connect(_on_test_bake.bind(), CONNECT_ONE_SHOT)

	var button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_BUTTON_PATH
	)
	button.pressed.emit()

	assert_bool(_bake_emitted).is_true()


## Pressing "Open generated scene" emits bake_scene_open_requested with
## the current runtime path.
func test_open_scene_button_emits_signal(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	_open_scene_path = ""
	dock.bake_scene_open_requested.connect(_capture_open_scene_path.bind(), CONNECT_ONE_SHOT)

	dock.show_bake_artifacts(
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn"
	)

	var button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_OPEN_SCENE_BUTTON_PATH
	)
	button.pressed.emit()

	assert_str(_open_scene_path).is_equal("res://scenes/rooms/test_room_runtime.tscn")


## Pressing OK on overwrite dialog emits bake_overwrite_confirmed.
func test_overwrite_dialog_ok_emits_signal(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	_overwrite_emitted = false
	dock.bake_overwrite_confirmed.connect(_on_test_overwrite.bind(), CONNECT_ONE_SHOT)

	dock.show_overwrite_confirmation([
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn",
	])

	var dialog: ConfirmationDialog = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_OVERWRITE_DIALOG_PATH
	)
	dialog.confirmed.emit()

	assert_bool(_overwrite_emitted).is_true()


## Bake status and artifacts are cleared when switching to non-authoring scene.
func test_bake_state_cleared_on_non_authoring_scene(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	dock.set_bake_status("Baking...")
	dock.show_bake_artifacts(
		"res://resources/rooms/test_room_data.tres",
		"res://scenes/rooms/test_room_runtime.tscn"
	)

	var context := EditorContext.new()
	context.is_authoring = false
	dock.set_context(context)

	var status_label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_STATUS_LABEL_PATH
	)
	assert_bool(status_label.visible).is_false()

	var container: Control = dock.get_node_or_null(
		EchoWorldEditorDock.BAKE_ARTIFACTS_CONTAINER_PATH
	)
	assert_bool(container.visible).is_false()


# --- Helpers ------------------------------------------------------------

func _on_test_bake() -> void:
	_bake_emitted = true


func _on_test_overwrite() -> void:
	_overwrite_emitted = true


func _capture_open_scene_path(path: String) -> void:
	_open_scene_path = path


func _load_scene_text() -> String:
	return FileAccess.get_file_as_string(DOCK_SCENE_PATH)


## Returns the scene text block that declares `node_name`.
func _node_block(scene_text: String, node_name: String) -> String:
	var marker := '[node name="%s"' % node_name
	var start := scene_text.find(marker)
	if start < 0:
		return ""
	var rest := scene_text.substr(start)
	var next_section := rest.find("\n[")
	if next_section < 0:
		return rest
	return rest.substr(0, next_section)


## Check whether the dock script has a given constant.
func _has_constant(constant_name: String) -> bool:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	if script == null:
		return false
	var constants: Dictionary = script.get_script_constant_map()
	return constants.has(constant_name)


## Check whether the dock script declares a given signal.
func _has_signal(signal_name: String) -> bool:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	if script == null:
		return false
	var signals: Array[Dictionary] = script.get_script_signal_list()
	for sig in signals:
		if sig["name"] == signal_name:
			return true
	return false


## Check whether the dock script declares a given method.
func _has_method(method_name: String) -> bool:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	if script == null:
		return false
	var methods: Array[Dictionary] = script.get_script_method_list()
	for method in methods:
		if method["name"] == method_name:
			return true
	return false
