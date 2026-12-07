# gdlint:disable=max-file-lines
## Minimal EditorDock for the Echo World Editor.
##
## Displays the addon title and the current editor context status. It holds no
## dependency on EditorPlugin: the editor context is passed in through
## set_context(), so the dock can be instantiated and inspected in isolation.
##
## The dock also shows the authoritative cell size and reads and writes three
## editor preferences (show grid, snap to grid, show preview) through the shared
## EditorConfig: the check buttons store the values in EditorSettings and are
## synced from it on set_config(). Grid rendering is a later milestone; the snap
## and preview preferences are consumed by the editing tools.
##
## Marked `@tool` so the script runs in the editor: the plugin instantiates this
## dock and calls its methods from a tool context, which requires a tool script
## (otherwise the methods run on a placeholder instance).
@tool
class_name EchoWorldEditorDock
extends EditorDock

## Emitted after the dock changed an authoring node.
##
## Placement and selection changes reach the plugin through the tool signals.
## A property edit happens in the dock with no tool involved, so this signal
## tells the plugin to re-run validation and refresh the issue list.
signal marker_edited

## Emitted after the dock changed a connection point property.
signal connection_edited

## Emitted when the user presses the Revalidate button in the validation panel.
signal revalidate_requested

## Emitted when the user presses a "Go" button on a navigable validation issue row.
signal navigation_requested

## Emitted when the user presses the Bake button in the bake panel.
signal bake_requested

## Emitted when the user confirms the overwrite dialog.
signal bake_overwrite_confirmed

## Emitted when the user presses "Open generated scene" with the runtime path.
signal bake_scene_open_requested(runtime_path: String)

const TITLE: String = "Echo World Editor"

const TITLE_LABEL_PATH: String = "VBoxContainer/title_label"
const STATUS_LABEL_PATH: String = "VBoxContainer/status_label"

const SHOW_GRID_BUTTON_PATH: String = "VBoxContainer/show_grid_button"
const SNAP_ENABLED_BUTTON_PATH: String = "VBoxContainer/snap_enabled_button"
const SHOW_PREVIEW_BUTTON_PATH: String = "VBoxContainer/show_preview_button"
const CELL_SIZE_LABEL_PATH: String = "VBoxContainer/cell_size_label"

const SELECT_TOOL_BUTTON_PATH: String = "VBoxContainer/select_tool_button"
const BRUSH_TOOL_BUTTON_PATH: String = "VBoxContainer/brush_tool_button"
const MARKER_TOOL_BUTTON_PATH: String = "VBoxContainer/marker_tool_button"
const CONNECTION_TOOL_BUTTON_PATH: String = "VBoxContainer/connection_tool_button"
const BRUSH_TYPE_OPTION_BUTTON_PATH: String = "VBoxContainer/brush_type_option_button"
const MARKER_PLACEMENT_SECTION_PATH: String = "VBoxContainer/MarkerPlacement"
const MARKER_TYPE_OPTION_BUTTON_PATH = "VBoxContainer/MarkerPlacement/marker_type_option_button"
const MARKER_PROPS_SECTION_PATH: String = "VBoxContainer/MarkerProperties"
const MARKER_PROPERTY_TYPE_OPTION_BUTTON_PATH = "VBoxContainer/MarkerProperties/marker_property_type_option_button"
const CONTENT_ID_LINE_EDIT_PATH: String = "VBoxContainer/MarkerProperties/content_id_line_edit"
const MARKER_ID_LINE_EDIT_PATH: String = "VBoxContainer/MarkerProperties/marker_id_line_edit"

const CONNECTION_PLACEMENT_SECTION_PATH: String = "VBoxContainer/ConnectionPlacement"
const CONNECTION_PLACEMENT_SIDE_PATH = "VBoxContainer/ConnectionPlacement/connection_side_option_button"
const CONNECTION_PROPS_SECTION_PATH: String = "VBoxContainer/ConnectionProperties"
const CONNECTION_PROPS_SIDE_PATH = "VBoxContainer/ConnectionProperties/connection_side_option_button"
const CONNECTION_ID_LINE_EDIT_PATH = "VBoxContainer/ConnectionProperties/connection_id_line_edit"
const CONNECTION_SIZE_X_PATH: String = "VBoxContainer/ConnectionProperties/connection_size_x"
const CONNECTION_SIZE_Y_PATH: String = "VBoxContainer/ConnectionProperties/connection_size_y"

const VALIDATION_STATUS_LABEL_PATH: String = "VBoxContainer/validation_status_label"

const VALIDATION_RESULTS_PATH: String = "VBoxContainer/validation_results"
const VALIDATION_HEADER_PATH: String = "VBoxContainer/validation_results/validation_header"
const VALIDATION_COUNTS_LABEL_PATH = "VBoxContainer/validation_results/validation_header/validation_counts_label"
# gdlint:ignore=max-line-length
const VALIDATION_SAFE_TO_BAKE_LABEL_PATH: String = "VBoxContainer/validation_results/validation_header/validation_safe_to_bake_label"
const VALIDATION_SCROLL_CONTAINER_PATH = "VBoxContainer/validation_results/validation_scroll_container"
const VALIDATION_ISSUE_LIST_PATH = "VBoxContainer/validation_results/validation_scroll_container/validation_issue_list"
const VALIDATION_EMPTY_LABEL_PATH = "VBoxContainer/validation_results/validation_empty_label"
const VALIDATION_REVALIDATE_BUTTON_PATH = "VBoxContainer/validation_results/validation_revalidate_button"

const BAKE_SECTION_PATH: String = "VBoxContainer/bake_section"
const BAKE_BUTTON_PATH: String = "VBoxContainer/bake_section/bake_button"
const BAKE_STATUS_LABEL_PATH: String = "VBoxContainer/bake_section/bake_status_label"
const BAKE_ARTIFACTS_CONTAINER_PATH: String = "VBoxContainer/bake_section/bake_artifacts_container"
const BAKE_ROOM_DATA_LABEL_PATH = "VBoxContainer/bake_section/bake_artifacts_container/bake_room_data_label"
const BAKE_RUNTIME_LABEL_PATH = "VBoxContainer/bake_section/bake_artifacts_container/bake_runtime_label"
const BAKE_OPEN_SCENE_BUTTON_PATH = "VBoxContainer/bake_section/bake_artifacts_container/bake_open_scene_button"
const BAKE_OVERWRITE_DIALOG_PATH: String = "VBoxContainer/bake_section/bake_overwrite_dialog"

## Holds the shared editor configuration the plugin passes in.
##
## The dock reads the three editor preferences from this config on set_config()
## and writes toggle changes back through it. A null reference is stored as-is
## and handled safely by the toggle handlers.
var config: EditorConfig = null

## Holds the tool controller reference so the dock can switch active tools.
var tool_controller: ToolController = null

## Cached editor context for button enable/disable state.
var _editor_context: EditorContext = null

## Tracks the currently selected MarkerBrush for property editing.
var _selected_marker: MarkerBrush = null

## Tracks the currently selected ConnectionPointBrush for property editing.
var _selected_connection: ConnectionPointBrush = null

## Guard against feedback loops while populating fields from a selected marker.
var _populating_fields: bool = false

## Guard against feedback loops while populating connection fields.
var _populating_connection_fields: bool = false

## Cached adapted validation issues for safe-to-bake queries and re-rendering.
var _last_adapted_issues: Array[ValidationIssue] = []

## Editor interface for navigation. May be null in headless contexts.
var _editor_interface: EditorInterface = null

## Converts BakeIssues to ValidationIssues and owns severity presentation.
var _validation_adapter: ValidationAdapter = null

## Cached runtime path for bake_scene_open_requested signal.
var _bake_runtime_path: String = ""


## Connect the revalidate button, bake signals, and initialize panel state.
func _ready() -> void:
	var revalidate_button: Button = get_node_or_null(VALIDATION_REVALIDATE_BUTTON_PATH)
	if revalidate_button != null:
		revalidate_button.pressed.connect(_on_revalidate_button_pressed)
	var bake_button: Button = get_node_or_null(BAKE_BUTTON_PATH)
	if bake_button != null:
		bake_button.pressed.connect(func() -> void: bake_requested.emit())
	var open_scene_button: Button = get_node_or_null(BAKE_OPEN_SCENE_BUTTON_PATH)
	if open_scene_button != null:
		open_scene_button.pressed.connect(
			func() -> void: bake_scene_open_requested.emit(_bake_runtime_path)
		)
	var overwrite_dialog: ConfirmationDialog = get_node_or_null(BAKE_OVERWRITE_DIALOG_PATH)
	if overwrite_dialog != null:
		overwrite_dialog.confirmed.connect(func() -> void: bake_overwrite_confirmed.emit())
	_clear_validation_panel()


## Sets the title and status labels from the given context.
##
## A null context produces the same "No scene" state as clear().
func set_context(context: EditorContext) -> void:
	var title_label: Label = get_node_or_null(TITLE_LABEL_PATH)
	var status_label: Label = get_node_or_null(STATUS_LABEL_PATH)
	if title_label == null or status_label == null:
		return
	title_label.text = TITLE
	status_label.text = status_text(context)
	_editor_context = context
	_update_tool_button_states()


## Stores the shared EditorConfig reference and syncs the cell-size label and
## check buttons from it.
##
## The buttons are synced with set_pressed_no_signal() so the sync does not emit
## `toggled` and write the value back to EditorSettings; only a user toggle
## persists a preference. A null reference is stored as-is and returns early
## without syncing, since the getters would otherwise be called on a null object.
func set_config(new_config: EditorConfig) -> void:
	config = new_config
	if new_config == null:
		return
	var cell_size_label: Label = get_node_or_null(CELL_SIZE_LABEL_PATH)
	if cell_size_label != null:
		cell_size_label.text = "Cell size: %d px" % new_config.get_cell_size()
	var show_grid_button: CheckButton = get_node_or_null(SHOW_GRID_BUTTON_PATH)
	if show_grid_button != null:
		show_grid_button.set_pressed_no_signal(new_config.is_grid_visible())
	var snap_enabled_button: CheckButton = get_node_or_null(SNAP_ENABLED_BUTTON_PATH)
	if snap_enabled_button != null:
		snap_enabled_button.set_pressed_no_signal(new_config.is_snap_enabled())
	var show_preview_button: CheckButton = get_node_or_null(SHOW_PREVIEW_BUTTON_PATH)
	if show_preview_button != null:
		show_preview_button.set_pressed_no_signal(new_config.is_preview_visible())


## Stores the EditorInterface reference for navigation.
##
## A null reference is stored as-is; navigation safely no-ops when the interface
## is unavailable (headless or test runtimes).
func set_editor_interface(editor_interface: EditorInterface) -> void:
	_editor_interface = editor_interface


## Resets the dock to the "No scene" state, clearing any scene path.
func clear() -> void:
	set_context(null)


## Enable or disable the bake button.
func set_bake_enabled(enabled: bool) -> void:
	var bake_button: Button = get_node_or_null(BAKE_BUTTON_PATH)
	if bake_button != null:
		bake_button.disabled = not enabled


## Set bake status text; empty string hides the label.
func set_bake_status(message: String) -> void:
	var label: Label = get_node_or_null(BAKE_STATUS_LABEL_PATH)
	if label != null:
		label.text = message
		label.visible = not message.is_empty()


## Show bake artifact paths and the open-scene button.
func show_bake_artifacts(room_data_path: String, runtime_path: String) -> void:
	_bake_runtime_path = runtime_path
	var container: Control = get_node_or_null(BAKE_ARTIFACTS_CONTAINER_PATH)
	if container == null:
		return
	var room_label: Label = get_node_or_null(BAKE_ROOM_DATA_LABEL_PATH)
	if room_label != null:
		room_label.text = room_data_path
	var runtime_label: Label = get_node_or_null(BAKE_RUNTIME_LABEL_PATH)
	if runtime_label != null:
		runtime_label.text = runtime_path
	container.show()


## Hide the bake artifacts container.
func hide_bake_artifacts() -> void:
	var container: Control = get_node_or_null(BAKE_ARTIFACTS_CONTAINER_PATH)
	if container != null:
		container.hide()
	_bake_runtime_path = ""


## Show overwrite confirmation dialog with existing artifact file names.
func show_overwrite_confirmation(existing_paths: Array[String]) -> void:
	var dialog: ConfirmationDialog = get_node_or_null(BAKE_OVERWRITE_DIALOG_PATH)
	if dialog == null:
		return
	var names: PackedStringArray = PackedStringArray()
	for path in existing_paths:
		names.append(path.get_file())
	dialog.dialog_text = "%s already exist. Overwrite?" % " and ".join(names)
	dialog.popup_centered()


## Hide the overwrite confirmation dialog.
##
## Called on scene changes and plugin disable so a stale dialog never
## outlives the bake context that produced it.
func hide_overwrite_dialog() -> void:
	var dialog: ConfirmationDialog = get_node_or_null(BAKE_OVERWRITE_DIALOG_PATH)
	if dialog != null and dialog.visible:
		dialog.hide()


## Stores the tool controller reference so the dock can switch tools via UI.
func set_tool_controller(controller: ToolController) -> void:
	tool_controller = controller
	_update_tool_button_states()


## Store the selected MarkerBrush and refresh the dock.
##
## The Marker Properties section is shown by `_update_tool_button_states()`,
## which owns every section's visibility, so this method only records state.
func set_selected_marker(marker: MarkerBrush) -> void:
	_selected_marker = marker
	_update_tool_button_states()


## Clear the selected MarkerBrush and refresh the dock.
func clear_selected_marker() -> void:
	_selected_marker = null
	_update_tool_button_states()


## Store the selected ConnectionPointBrush and refresh the dock.
func set_selected_connection(connection: ConnectionPointBrush) -> void:
	_selected_connection = connection
	_update_tool_button_states()


## Clear the selected ConnectionPointBrush and refresh the dock.
func clear_selected_connection() -> void:
	_selected_connection = null
	_update_tool_button_states()


## Populate the Marker Properties fields from the currently selected marker.
## Uses `_populating_fields` guard to prevent feedback loops with signal handlers.
func _populate_marker_fields() -> void:
	if _selected_marker == null or not is_instance_valid(_selected_marker):
		return
	_populating_fields = true
	var marker_type_option: OptionButton = get_node_or_null(MARKER_PROPERTY_TYPE_OPTION_BUTTON_PATH)
	if marker_type_option != null:
		if marker_type_option.item_count == 0:
			MarkerTypeOptions.populate(marker_type_option)
		var item_index: int = MarkerTypeOptions.index_of(
			marker_type_option, _selected_marker.marker_type
		)
		if item_index >= 0:
			marker_type_option.select(item_index)
	var content_id_edit: LineEdit = get_node_or_null(CONTENT_ID_LINE_EDIT_PATH)
	if content_id_edit != null:
		content_id_edit.set_text(String(_selected_marker.content_id))
	var marker_id_edit: LineEdit = get_node_or_null(MARKER_ID_LINE_EDIT_PATH)
	if marker_id_edit != null:
		marker_id_edit.set_text(String(_selected_marker.marker_id))
	_populating_fields = false


## Populate the Connection Properties fields from the currently selected connection.
## Uses `_populating_connection_fields` guard to prevent feedback loops.
func _populate_connection_fields() -> void:
	if _selected_connection == null or not is_instance_valid(_selected_connection):
		return
	_populating_connection_fields = true
	var side_option: OptionButton = get_node_or_null(CONNECTION_PROPS_SIDE_PATH)
	if side_option != null:
		if side_option.item_count == 0:
			ConnectionSideOptions.populate(side_option)
		var item_index: int = ConnectionSideOptions.index_of(side_option, _selected_connection.side)
		if item_index >= 0:
			side_option.select(item_index)
	var id_edit: LineEdit = get_node_or_null(CONNECTION_ID_LINE_EDIT_PATH)
	if id_edit != null:
		id_edit.set_text(String(_selected_connection.connection_id))
	var size_x_spin: SpinBox = get_node_or_null(CONNECTION_SIZE_X_PATH)
	if size_x_spin != null:
		size_x_spin.value = float(_selected_connection.size.x)
	var size_y_spin: SpinBox = get_node_or_null(CONNECTION_SIZE_Y_PATH)
	if size_y_spin != null:
		size_y_spin.value = float(_selected_connection.size.y)
	_populating_connection_fields = false


## Return the editor undo/redo manager, or `null` in headless contexts.
func _get_editor_undo_redo() -> Variant:
	if tool_controller == null:
		return null
	var context: ToolContext = tool_controller.get_context()
	if context == null or context.editor_interface == null:
		return null
	return context.editor_interface.get_editor_undo_redo()


## Apply a property change to the selected marker through undo/redo.
##
## Consecutive edits of the same property are merged into one undo step, so
## typing a `content_id` does not leave one action per keystroke. Falls back to
## direct assignment when the undo/redo manager is unavailable.
func _apply_marker_property(property: String, value: Variant) -> void:
	if _selected_marker == null or not is_instance_valid(_selected_marker):
		return
	var old_value: Variant = _selected_marker.get(property)
	if old_value == value:
		return
	var undo_redo: Variant = _get_editor_undo_redo()
	if undo_redo == null:
		_selected_marker.set(property, value)
		return
	undo_redo.create_action("Change " + property, UndoRedo.MERGE_ENDS)
	undo_redo.add_do_property(_selected_marker, property, value)
	undo_redo.add_undo_property(_selected_marker, property, old_value)
	undo_redo.commit_action()
	marker_edited.emit()


## Apply a property change to the selected connection through undo/redo.
##
## Consecutive edits of the same property are merged into one undo step. Falls
## back to direct assignment when the undo/redo manager is unavailable.
func _apply_connection_property(property: String, value: Variant) -> void:
	if _selected_connection == null or not is_instance_valid(_selected_connection):
		return
	var old_value: Variant = _selected_connection.get(property)
	if old_value == value:
		return
	var undo_redo: Variant = _get_editor_undo_redo()
	if undo_redo == null:
		_selected_connection.set(property, value)
		return
	undo_redo.create_action("Change " + property, UndoRedo.MERGE_ENDS)
	undo_redo.add_do_property(_selected_connection, property, value)
	undo_redo.add_undo_property(_selected_connection, property, old_value)
	undo_redo.commit_action()
	connection_edited.emit()


## Display validation issue counts and status in the dock.
##
## Renders one row per adapted issue, sorted by severity then position. An empty
## array shows the empty state while an authoring scene is open; outside an
## authoring scene the whole panel is hidden. Adapted `ValidationIssue`s are
## passed from the plugin; the dock handles rendering.
func set_validation_issues(issues: Array[ValidationIssue]) -> void:
	var status_label: Label = get_node_or_null(VALIDATION_STATUS_LABEL_PATH)
	if status_label == null:
		return
	_last_adapted_issues = issues
	_clear_issue_list()

	if issues.is_empty():
		status_label.hide()
		_show_empty_validation_state()
		return

	issues.sort_custom(_sort_validation_issues)
	var error_count: int = 0
	var warning_count: int = 0
	for issue in issues:
		if issue.severity == BakeIssue.Severity.WARNING:
			warning_count += 1
		else:
			error_count += 1

	status_label.text = "Validation: " + _counts_text(error_count, warning_count)
	status_label.add_theme_color_override(
		"font_color", Color.RED if error_count > 0 else Color.ORANGE
	)
	status_label.show()
	_show_issue_rows(issues, error_count, warning_count)


## Sort comparator: severity descending (FATAL > ERROR > WARNING), then position, message.
static func _sort_validation_issues(a: ValidationIssue, b: ValidationIssue) -> bool:
	if a.severity != b.severity:
		return a.severity > b.severity
	if a.position.y != b.position.y:
		return a.position.y < b.position.y
	if a.position.x != b.position.x:
		return a.position.x < b.position.x
	return a.message < b.message


## Build the "X errors, Y warnings" text shared by the status and header labels.
static func _counts_text(error_count: int, warning_count: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if error_count > 0:
		parts.append(str(error_count) + " error" + ("s" if error_count > 1 else ""))
	if warning_count > 0:
		parts.append(str(warning_count) + " warning" + ("s" if warning_count > 1 else ""))
	return ", ".join(parts)


## Remove every rendered issue row, including rows queued earlier in this frame.
func _clear_issue_list() -> void:
	var issue_list: VBoxContainer = get_node_or_null(VALIDATION_ISSUE_LIST_PATH)
	if issue_list == null:
		return
	for child in issue_list.get_children():
		issue_list.remove_child(child)
		child.queue_free()


## Hide the whole panel: there is no authoring scene to validate.
func _clear_validation_panel() -> void:
	_clear_issue_list()
	_set_validation_panel_visible(false, false, false, false)


## Show the "No validation issues" state for an authoring scene without issues.
func _show_empty_validation_state() -> void:
	if _editor_context == null or not _editor_context.is_authoring:
		_clear_validation_panel()
		return
	_update_counts_label(0, 0)
	_update_safe_chip()
	_set_validation_panel_visible(true, true, true, false)


## Show the header, the safe-to-bake chip and one row per issue.
func _show_issue_rows(issues: Array[ValidationIssue], error_count: int, warning_count: int) -> void:
	_update_counts_label(error_count, warning_count)
	_update_safe_chip()
	_set_validation_panel_visible(true, false, true, true)
	var issue_list: VBoxContainer = get_node_or_null(VALIDATION_ISSUE_LIST_PATH)
	if issue_list == null:
		return
	for issue in issues:
		var row := _create_issue_row(issue)
		if row != null:
			issue_list.add_child(row)


## Show or hide the results container, empty label, header and issue list.
func _set_validation_panel_visible(
	results_visible: bool, empty_visible: bool, header_visible: bool, list_visible: bool
) -> void:
	var results: Control = get_node_or_null(VALIDATION_RESULTS_PATH)
	if results != null:
		results.visible = results_visible
	var empty_label: Label = get_node_or_null(VALIDATION_EMPTY_LABEL_PATH)
	if empty_label != null:
		empty_label.visible = empty_visible
	var header: Control = get_node_or_null(VALIDATION_HEADER_PATH)
	if header != null:
		header.visible = header_visible
	var scroll: Control = get_node_or_null(VALIDATION_SCROLL_CONTAINER_PATH)
	if scroll != null:
		scroll.visible = list_visible


## Write the issue counts into the panel header label.
func _update_counts_label(error_count: int, warning_count: int) -> void:
	var counts_label: Label = get_node_or_null(VALIDATION_COUNTS_LABEL_PATH)
	if counts_label != null:
		counts_label.text = _counts_text(error_count, warning_count)


## Write the safe-to-bake chip text and color from the last adapted issues.
func _update_safe_chip() -> void:
	var safe_label: Label = get_node_or_null(VALIDATION_SAFE_TO_BAKE_LABEL_PATH)
	if safe_label == null:
		return
	var safe: bool = _is_safe_to_bake()
	safe_label.text = "Safe to bake" if safe else "Not safe to bake"
	safe_label.add_theme_color_override("font_color", Color.GREEN if safe else Color.RED)


## Return true when the last adapted issues contain no errors or fatal issues.
func _is_safe_to_bake() -> bool:
	return _get_adapter().is_safe_to_bake(_last_adapted_issues)


## Return the shared adapter, creating it on first use so severity helpers and
## safe-to-bake work before `_ready()`.
func _get_adapter() -> ValidationAdapter:
	if _validation_adapter == null:
		_validation_adapter = ValidationAdapter.new()
	return _validation_adapter


## Build a single issue row with severity chip, message, position, and optional Go button.
func _create_issue_row(issue: ValidationIssue) -> Control:
	var adapter: ValidationAdapter = _get_adapter()
	var row := HBoxContainer.new()

	var chip := ColorRect.new()
	chip.set_size_flags(Control.SIZE_SHRINK_BEGIN)
	chip.custom_minimum_size = Vector2(12.0, 0.0)
	chip.color = adapter.severity_color(issue.severity)
	row.add_child(chip)

	var severity_label := Label.new()
	severity_label.text = adapter.severity_label(issue.severity)
	severity_label.set_size_flags(Control.SIZE_SHRINK_BEGIN)
	row.add_child(severity_label)

	var message_label := Label.new()
	message_label.text = issue.message
	message_label.tooltip_text = issue.target_description
	message_label.set_size_flags(Control.SIZE_EXPAND_FILL)
	row.add_child(message_label)

	var pos_label := Label.new()
	pos_label.text = "(%d, %d)" % [issue.position.x, issue.position.y]
	pos_label.set_size_flags(Control.SIZE_SHRINK_END)
	row.add_child(pos_label)

	var go_button := Button.new()
	go_button.text = "Go"
	go_button.set_size_flags(Control.SIZE_SHRINK_END)
	go_button.visible = issue.is_navigable
	go_button.pressed.connect(_on_issue_go_button_pressed.bind(issue))
	row.add_child(go_button)

	return row


## Handle "Go" button press: navigate to the issue, then notify observers.
func _on_issue_go_button_pressed(issue: ValidationIssue) -> void:
	_handle_navigation(issue)
	navigation_requested.emit(issue)


## Handle Revalidate button press.
func _on_revalidate_button_pressed() -> void:
	revalidate_requested.emit()


## Handle navigation to a validation issue.
##
## Selects the target node in the editor (if valid) and centres the 2D viewport
## on the issue's cell. Guards against a null editor interface for headless
## safety. When the target node is null (cell-level issue), only the viewport
## is centred.
func _handle_navigation(issue: ValidationIssue) -> void:
	if _editor_interface == null or issue == null:
		return
	if is_instance_valid(issue.target_node):
		var selection: EditorSelection = _editor_interface.get_selection()
		if selection != null:
			selection.clear()
			selection.add_node(issue.target_node)
	_center_2d_viewport(_get_cell_center(issue.position))


## Centre the 2D editor viewport on the given world-space position.
##
## Godot 4.7 exposes no camera API for the 2D editor, so the viewport's canvas
## transform is adjusted: its scale (zoom) is kept and the origin is set so the
## target sits in the middle of the visible viewport.
func _center_2d_viewport(target_position: Vector2) -> void:
	if _editor_interface == null:
		return
	var editor_viewport: SubViewport = _editor_interface.get_editor_viewport_2d()
	if editor_viewport == null:
		return
	var canvas_transform: Transform2D = editor_viewport.global_canvas_transform
	var zoom: Vector2 = canvas_transform.get_scale()
	var viewport_center: Vector2 = editor_viewport.get_visible_rect().size / 2.0
	canvas_transform.origin = viewport_center - target_position * zoom
	editor_viewport.global_canvas_transform = canvas_transform


## Convert a grid position to the centre of its cell in world-space pixels.
func _get_cell_center(grid_position: Vector2i) -> Vector2:
	var tile_size: float = float(
		config.get_cell_size() if config != null else EditorConfig.DEFAULT_TILE_SIZE
	)
	return grid_position * tile_size + Vector2(tile_size / 2.0, tile_size / 2.0)


## Switch to the Select tool when the user clicks the Select button.
func _on_select_tool_button_pressed() -> void:
	if tool_controller == null:
		return
	tool_controller.set_active_tool("select_tool")


## Switch to the Brush tool when the user clicks the Brush button.
func _on_brush_tool_button_pressed() -> void:
	if tool_controller == null:
		return
	tool_controller.set_active_tool("brush_tool")


## Switch to the Marker tool when the user clicks the Marker button.
func _on_marker_tool_button_pressed() -> void:
	if tool_controller == null:
		return
	tool_controller.set_active_tool("marker_tool")


## Switch to the Connection tool when the user clicks the Connection button.
func _on_connection_tool_button_pressed() -> void:
	if tool_controller == null:
		return
	tool_controller.set_active_tool("connection_tool")


## Handle brush type selection from the OptionButton.
##
## Each item id is the numeric `SemanticBrush.BrushType`, so the handler passes
## it straight to the Brush tool. It only acts while the Brush tool is active;
## a selection change at any other time is a no-op.
func _on_brush_type_selected(index: int) -> void:
	if tool_controller == null:
		return
	if not _is_brush_tool_active():
		return
	var option_button: OptionButton = get_node_or_null(BRUSH_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	var brush_tool: BrushTool = tool_controller.get_tool("brush_tool") as BrushTool
	if brush_tool == null:
		return
	var type_id: String = BrushTypeOptions.type_id_at(option_button, index)
	if type_id != "":
		brush_tool.set_custom_brush_type(type_id)
		return
	var brush_type: SemanticBrush.BrushType = BrushTypeOptions.brush_type_at(option_button, index)
	if brush_type == SemanticBrush.BrushType.UNKNOWN:
		return
	brush_tool.set_brush_type(brush_type)


## Handle marker type selection for the next placed marker.
##
## This picker only drives placement, so it never edits an existing marker.
## It acts while the Marker tool is active; a selection change at any other
## time is a no-op.
func _on_marker_type_selected(index: int) -> void:
	if tool_controller == null or not _is_marker_tool_active():
		return
	var option_button: OptionButton = get_node_or_null(MARKER_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	var marker_tool: MarkerTool = tool_controller.get_tool("marker_tool") as MarkerTool
	if marker_tool != null:
		marker_tool.set_marker_type(MarkerTypeOptions.marker_type_at(option_button, index))


## Handle marker type selection in the Marker Properties editor.
##
## Writes the chosen type to the selected marker via undo/redo. No-op when no
## marker is selected or when fields are being populated programmatically.
func _on_marker_property_type_selected(index: int) -> void:
	if _populating_fields or _selected_marker == null:
		return
	var option_button: OptionButton = get_node_or_null(MARKER_PROPERTY_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	_apply_marker_property("marker_type", MarkerTypeOptions.marker_type_at(option_button, index))


## Handle content_id text changes from the LineEdit.
##
## Writes the new value to the selected marker via undo/redo. No-op when no
## marker is selected or when fields are being populated programmatically.
func _on_content_id_changed(text: String) -> void:
	if _populating_fields or _selected_marker == null:
		return
	_apply_marker_property("content_id", StringName(text))


## Handle marker_id text changes from the LineEdit.
##
## Writes the new value to the selected marker via undo/redo. No-op when no
## marker is selected or when fields are being populated programmatically.
func _on_marker_id_changed(text: String) -> void:
	if _populating_fields or _selected_marker == null:
		return
	_apply_marker_property("marker_id", StringName(text))


## Toggle the Select tool button on and off.
##
## Connected to `select_tool_button.toggled` in the scene. When the user
## toggles the button, the corresponding tool is activated and the sibling
## brush, marker and connection buttons are de-selected so all four remain
## mutually exclusive.
func _on_select_tool_button_toggled(pressed: bool) -> void:
	if pressed:
		_on_select_tool_button_pressed()
	var brush_tool_button: CheckButton = get_node_or_null(BRUSH_TOOL_BUTTON_PATH)
	if brush_tool_button != null:
		brush_tool_button.set_pressed_no_signal(false)
	var marker_tool_button: CheckButton = get_node_or_null(MARKER_TOOL_BUTTON_PATH)
	if marker_tool_button != null:
		marker_tool_button.set_pressed_no_signal(false)
	var connection_tool_button: CheckButton = get_node_or_null(CONNECTION_TOOL_BUTTON_PATH)
	if connection_tool_button != null:
		connection_tool_button.set_pressed_no_signal(false)
	_update_tool_button_states()


## Toggle the Marker tool button on and off.
##
## Connected to `marker_tool_button.toggled` in the scene. When the user
## toggles the button, the corresponding tool is activated and the sibling
## select, brush and connection buttons are de-selected so all four remain
## mutually exclusive.
func _on_marker_tool_button_toggled(pressed: bool) -> void:
	if pressed:
		_on_marker_tool_button_pressed()
	var select_tool_button: CheckButton = get_node_or_null(SELECT_TOOL_BUTTON_PATH)
	if select_tool_button != null:
		select_tool_button.set_pressed_no_signal(false)
	var brush_tool_button: CheckButton = get_node_or_null(BRUSH_TOOL_BUTTON_PATH)
	if brush_tool_button != null:
		brush_tool_button.set_pressed_no_signal(false)
	var connection_tool_button: CheckButton = get_node_or_null(CONNECTION_TOOL_BUTTON_PATH)
	if connection_tool_button != null:
		connection_tool_button.set_pressed_no_signal(false)
	_update_tool_button_states()


## Toggle the Brush tool button on and off.
##
## Connected to `brush_tool_button.toggled` in the scene. When the user
## toggles the button, the corresponding tool is activated and the sibling
## select, marker and connection buttons are de-selected so all four remain
## mutually exclusive.
func _on_brush_tool_button_toggled(pressed: bool) -> void:
	if pressed:
		_on_brush_tool_button_pressed()
	var select_tool_button: CheckButton = get_node_or_null(SELECT_TOOL_BUTTON_PATH)
	if select_tool_button != null:
		select_tool_button.set_pressed_no_signal(false)
	var marker_tool_button: CheckButton = get_node_or_null(MARKER_TOOL_BUTTON_PATH)
	if marker_tool_button != null:
		marker_tool_button.set_pressed_no_signal(false)
	var connection_tool_button: CheckButton = get_node_or_null(CONNECTION_TOOL_BUTTON_PATH)
	if connection_tool_button != null:
		connection_tool_button.set_pressed_no_signal(false)
	_update_tool_button_states()


## Toggle the Connection tool button on and off.
##
## Connected to `connection_tool_button.toggled` in the scene. When the user
## toggles the button, the corresponding tool is activated and the sibling
## select, brush and marker buttons are de-selected so all four remain
## mutually exclusive.
func _on_connection_tool_button_toggled(pressed: bool) -> void:
	if pressed:
		_on_connection_tool_button_pressed()
	var select_tool_button: CheckButton = get_node_or_null(SELECT_TOOL_BUTTON_PATH)
	if select_tool_button != null:
		select_tool_button.set_pressed_no_signal(false)
	var brush_tool_button: CheckButton = get_node_or_null(BRUSH_TOOL_BUTTON_PATH)
	if brush_tool_button != null:
		brush_tool_button.set_pressed_no_signal(false)
	var marker_tool_button: CheckButton = get_node_or_null(MARKER_TOOL_BUTTON_PATH)
	if marker_tool_button != null:
		marker_tool_button.set_pressed_no_signal(false)
	_update_tool_button_states()


## Writes a toggle change to the show-grid preference.
##
## Connected to `show_grid_button.toggled` in editor_dock.tscn. No-op when the
## dock holds no config reference.
func _on_show_grid_toggled(pressed: bool) -> void:
	if config == null:
		return
	config.set_grid_visible(pressed)


## Writes a toggle change to the snap-enabled preference.
##
## Connected to `snap_enabled_button.toggled` in editor_dock.tscn. No-op when the
## dock holds no config reference.
func _on_snap_enabled_toggled(pressed: bool) -> void:
	if config == null:
		return
	config.set_snap_enabled(pressed)


## Writes a toggle change to the show-preview preference.
##
## Connected to `show_preview_button.toggled` in editor_dock.tscn. No-op when the
## dock holds no config reference.
func _on_show_preview_visible_toggled(pressed: bool) -> void:
	if config == null:
		return
	config.set_preview_visible(pressed)


## Return `true` if the Brush tool is currently the active tool.
func _is_brush_tool_active() -> bool:
	if tool_controller == null:
		return false
	return tool_controller.get_active_tool_id() == "brush_tool"


## Return `true` if the Marker tool is currently the active tool.
func _is_marker_tool_active() -> bool:
	if tool_controller == null:
		return false
	return tool_controller.get_active_tool_id() == "marker_tool"


## Return `true` if the Connection tool is currently the active tool.
func _is_connection_tool_active() -> bool:
	if tool_controller == null:
		return false
	return tool_controller.get_active_tool_id() == "connection_tool"


## Handle connection side selection for the next placed connection point.
##
## This picker only drives placement, so it never edits an existing connection.
## It acts while the Connection tool is active; a selection change at any other
## time is a no-op.
func _on_connection_placement_side_selected(index: int) -> void:
	if tool_controller == null or not _is_connection_tool_active():
		return
	var option_button: OptionButton = get_node_or_null(CONNECTION_PLACEMENT_SIDE_PATH)
	if option_button == null:
		return
	var connection_tool: ConnectionTool = (
		tool_controller.get_tool("connection_tool") as ConnectionTool
	)
	if connection_tool != null:
		connection_tool.current_side = ConnectionSideOptions.side_at(option_button, index)


## Handle connection side selection in the Connection Properties editor.
##
## Writes the chosen side to the selected connection via undo/redo. No-op when no
## connection is selected or when fields are being populated programmatically.
func _on_connection_side_selected(index: int) -> void:
	if _populating_connection_fields or _selected_connection == null:
		return
	var option_button: OptionButton = get_node_or_null(CONNECTION_PROPS_SIDE_PATH)
	if option_button == null:
		return
	_apply_connection_property("side", ConnectionSideOptions.side_at(option_button, index))


## Handle connection_id text changes from the LineEdit.
##
## Writes the new value to the selected connection via undo/redo. No-op when no
## connection is selected or when fields are being populated programmatically.
func _on_connection_id_changed(text: String) -> void:
	if _populating_connection_fields or _selected_connection == null:
		return
	_apply_connection_property("connection_id", StringName(text))


## Handle size-x changes from the SpinBox.
##
## Writes the new x value to the selected connection's size via undo/redo.
## No-op when no connection is selected or when fields are being populated.
func _on_connection_size_x_changed(value: float) -> void:
	if _populating_connection_fields or _selected_connection == null:
		return
	var new_size: Vector2i = _selected_connection.size
	new_size.x = int(value)
	_apply_connection_property("size", new_size)
	_populating_connection_fields = true
	var size_y_spin: SpinBox = get_node_or_null(CONNECTION_SIZE_Y_PATH)
	if size_y_spin != null:
		size_y_spin.value = float(_selected_connection.size.y)
	_populating_connection_fields = false


## Handle size-y changes from the SpinBox.
##
## Writes the new y value to the selected connection's size via undo/redo.
## No-op when no connection is selected or when fields are being populated.
func _on_connection_size_y_changed(value: float) -> void:
	if _populating_connection_fields or _selected_connection == null:
		return
	var new_size: Vector2i = _selected_connection.size
	new_size.y = int(value)
	_apply_connection_property("size", new_size)
	_populating_connection_fields = true
	var size_x_spin: SpinBox = get_node_or_null(CONNECTION_SIZE_X_PATH)
	if size_x_spin != null:
		size_x_spin.value = float(_selected_connection.size.x)
	_populating_connection_fields = false


## Populate the brush type OptionButton with registered descriptors.
##
## Item ids are brush types through `BrushTypeOptions`, so the selection handler
## can map an index back to a type without relying on item order.
func _populate_brush_type_options() -> void:
	var option_button: OptionButton = get_node_or_null(BRUSH_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	BrushTypeOptions.populate(option_button)


## Populate the marker type OptionButton with registered marker types.
##
## Item ids are marker types through `MarkerTypeOptions`, so the selection
## handler can map an index back to a type without relying on item order.
func _populate_marker_type_options() -> void:
	var option_button: OptionButton = get_node_or_null(MARKER_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	MarkerTypeOptions.populate(option_button)


## Populate the marker type OptionButton from the Marker tool's current type.
func _populate_marker_type_for_tool() -> void:
	if tool_controller == null:
		return
	var option_button: OptionButton = get_node_or_null(MARKER_TYPE_OPTION_BUTTON_PATH)
	if option_button == null:
		return
	_populate_marker_type_options()
	var marker_tool: MarkerTool = tool_controller.get_tool("marker_tool") as MarkerTool
	if marker_tool != null:
		var item_index: int = MarkerTypeOptions.index_of(
			option_button, marker_tool.current_marker_type
		)
		if item_index >= 0:
			option_button.select(item_index)


## Show or hide the two marker sections and sync them with the current state.
##
## The marker type picker belongs to placement and is shown only while the
## Marker tool is active. The property editor belongs to the selected marker
## and is shown only while a marker is selected, whichever tool selected it.
func _update_marker_sections(is_authoring: bool, active_id: String) -> void:
	# Undo/redo can remove a marker without a tool edit, so drop a reference
	# that no longer points at a live node instead of showing stale fields.
	if _selected_marker != null and not is_instance_valid(_selected_marker):
		_selected_marker = null

	var placement: Control = get_node_or_null(MARKER_PLACEMENT_SECTION_PATH)
	if placement != null:
		if is_authoring and active_id == "marker_tool":
			_populate_marker_type_for_tool()
			placement.show()
		else:
			placement.hide()

	var properties: Control = get_node_or_null(MARKER_PROPS_SECTION_PATH)
	if properties != null:
		if is_authoring and _selected_marker != null:
			_populate_marker_fields()
			properties.show()
		else:
			properties.hide()


## Show or hide the two connection sections and sync them with the current state.
##
## The connection side picker belongs to placement and is shown only while the
## Connection tool is active. The property editor belongs to the selected
## connection point and is shown only while a connection point is selected.
func _update_connection_sections(is_authoring: bool, active_id: String) -> void:
	# Undo/redo can remove a connection without a tool edit, so drop a reference
	# that no longer points at a live node instead of showing stale fields.
	if _selected_connection != null and not is_instance_valid(_selected_connection):
		_selected_connection = null

	var placement: Control = get_node_or_null(CONNECTION_PLACEMENT_SECTION_PATH)
	if placement != null:
		if is_authoring and active_id == "connection_tool":
			_populate_connection_placement_side()
			placement.show()
		else:
			placement.hide()

	var properties: Control = get_node_or_null(CONNECTION_PROPS_SECTION_PATH)
	if properties != null:
		if is_authoring and _selected_connection != null:
			_populate_connection_fields()
			properties.show()
		else:
			properties.hide()


## Populate the connection placement side OptionButton from the Connection tool's
## current side.
func _populate_connection_placement_side() -> void:
	if tool_controller == null:
		return
	var option_button: OptionButton = get_node_or_null(CONNECTION_PLACEMENT_SIDE_PATH)
	if option_button == null:
		return
	ConnectionSideOptions.populate(option_button)
	var connection_tool: ConnectionTool = (
		tool_controller.get_tool("connection_tool") as ConnectionTool
	)
	if connection_tool != null:
		var item_index: int = ConnectionSideOptions.index_of(
			option_button, connection_tool.current_side
		)
		if item_index >= 0:
			option_button.select(item_index)


## Sync tool button states with the active tool and the current editor context.
##
## Tool buttons are disabled when the edited scene is not an authoring room
## (`is_authoring == false`) and mirror the controller's active tool. The brush
## type OptionButton is shown only when the Brush tool is active and selects the
## tool's current brush type. The marker sections follow the Marker tool and the
## selected marker. The connection sections follow the Connection tool and the
## selected connection point.
func _update_tool_button_states() -> void:
	var select_tool_button: CheckButton = get_node_or_null(SELECT_TOOL_BUTTON_PATH)
	var brush_tool_button: CheckButton = get_node_or_null(BRUSH_TOOL_BUTTON_PATH)
	var marker_tool_button: CheckButton = get_node_or_null(MARKER_TOOL_BUTTON_PATH)
	var connection_tool_button: CheckButton = get_node_or_null(CONNECTION_TOOL_BUTTON_PATH)
	var option_button: OptionButton = get_node_or_null(BRUSH_TYPE_OPTION_BUTTON_PATH)

	var is_authoring: bool = false
	if _editor_context != null:
		is_authoring = _editor_context.is_authoring

	var active_id: String = ""
	if tool_controller != null:
		active_id = tool_controller.get_active_tool_id()

	if select_tool_button != null:
		select_tool_button.set_disabled(not is_authoring)
		select_tool_button.set_pressed_no_signal(active_id == "select_tool")
	if brush_tool_button != null:
		brush_tool_button.set_disabled(not is_authoring)
		brush_tool_button.set_pressed_no_signal(active_id == "brush_tool")
	if marker_tool_button != null:
		marker_tool_button.set_disabled(not is_authoring)
		marker_tool_button.set_pressed_no_signal(active_id == "marker_tool")
	if connection_tool_button != null:
		connection_tool_button.set_disabled(not is_authoring)
		connection_tool_button.set_pressed_no_signal(active_id == "connection_tool")

	if option_button != null:
		if is_authoring and active_id == "brush_tool":
			_populate_brush_type_options()
			var brush_tool: BrushTool = tool_controller.get_tool("brush_tool") as BrushTool
			if brush_tool != null:
				var item_index: int = -1
				if brush_tool.current_custom_type_id != "":
					item_index = BrushTypeOptions.index_of_type_id(
						option_button, brush_tool.current_custom_type_id
					)
				else:
					item_index = BrushTypeOptions.index_of(
						option_button, brush_tool.current_brush_type
					)
				if item_index >= 0:
					option_button.select(item_index)
			option_button.show()
		else:
			option_button.hide()

	_update_marker_sections(is_authoring, active_id)
	_update_connection_sections(is_authoring, active_id)

	# Clear the validation display when not in authoring mode.
	if not is_authoring:
		set_validation_issues([])

	# Bake section: visible only when authoring and scene has a path.
	var bake_section: Control = get_node_or_null(BAKE_SECTION_PATH)
	if bake_section != null:
		var has_scene: bool = (
			_editor_context != null and not _editor_context.current_scene_path.is_empty()
		)
		if is_authoring and has_scene:
			bake_section.show()
		else:
			bake_section.hide()

	# Bake button: enabled only when authoring and scene has a path.
	var bake_button: Button = get_node_or_null(BAKE_BUTTON_PATH)
	if bake_button != null:
		var has_scene: bool = (
			_editor_context != null and not _editor_context.current_scene_path.is_empty()
		)
		bake_button.disabled = not (is_authoring and has_scene)
	if not is_authoring:
		set_bake_status("")
		hide_bake_artifacts()


## Builds the status label text from a context, falling back to "No scene".
##
## Static so the text formatting is testable in isolation: an EditorDock can only
## be instantiated by the editor, so it cannot be built in a headless test.
static func status_text(context: EditorContext) -> String:
	if context == null:
		return EditorContext.STATUS_NO_SCENE
	var path: String = context.current_scene_path
	if path.is_empty():
		return context.status
	return "%s — %s" % [context.status, path]
