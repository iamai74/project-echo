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
const MARKER_TYPE_OPTION_BUTTON_PATH: String = "VBoxContainer/MarkerPlacement/marker_type_option_button"
const MARKER_PROPS_SECTION_PATH: String = "VBoxContainer/MarkerProperties"
const MARKER_PROPERTY_TYPE_OPTION_BUTTON_PATH: String = (
	"VBoxContainer/MarkerProperties/marker_property_type_option_button"
)
const CONTENT_ID_LINE_EDIT_PATH: String = "VBoxContainer/MarkerProperties/content_id_line_edit"
const MARKER_ID_LINE_EDIT_PATH: String = "VBoxContainer/MarkerProperties/marker_id_line_edit"

const CONNECTION_PLACEMENT_SECTION_PATH: String = "VBoxContainer/ConnectionPlacement"
const CONNECTION_PLACEMENT_SIDE_PATH: String = "VBoxContainer/ConnectionPlacement/connection_side_option_button"
const CONNECTION_PROPS_SECTION_PATH: String = "VBoxContainer/ConnectionProperties"
const CONNECTION_PROPS_SIDE_PATH: String = "VBoxContainer/ConnectionProperties/connection_side_option_button"
const CONNECTION_ID_LINE_EDIT_PATH: String = "VBoxContainer/ConnectionProperties/connection_id_line_edit"
const CONNECTION_SIZE_X_PATH: String = "VBoxContainer/ConnectionProperties/connection_size_x"
const CONNECTION_SIZE_Y_PATH: String = "VBoxContainer/ConnectionProperties/connection_size_y"

const VALIDATION_STATUS_LABEL_PATH: String = "VBoxContainer/validation_status_label"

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


## Resets the dock to the "No scene" state, clearing any scene path.
func clear() -> void:
	set_context(null)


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
		var item_index: int = ConnectionSideOptions.index_of(
			side_option, _selected_connection.side
		)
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
## Errors are shown in red/orange, warnings in yellow/amber. When the array
## is empty the label is hidden.
func set_validation_issues(issues: Array[BakeIssue]) -> void:
	var status_label: Label = get_node_or_null(VALIDATION_STATUS_LABEL_PATH)
	if status_label == null:
		return

	if issues.is_empty():
		status_label.hide()
		return

	var error_count: int = 0
	var warning_count: int = 0
	for issue in issues:
		if issue.severity == BakeIssue.Severity.FATAL:
			error_count += 1
		elif issue.severity == BakeIssue.Severity.ERROR:
			error_count += 1
		else:
			warning_count += 1

	var parts: PackedStringArray = PackedStringArray()
	if error_count > 0:
		parts.append(str(error_count) + " error" + ("s" if error_count > 1 else ""))
	if warning_count > 0:
		parts.append(str(warning_count) + " warning" + ("s" if warning_count > 1 else ""))

	status_label.text = "Validation: " + ", ".join(parts)
	if error_count > 0:
		status_label.add_theme_color_override("font_color", Color.RED)
	elif warning_count > 0:
		status_label.add_theme_color_override("font_color", Color.ORANGE)
	else:
		status_label.remove_theme_color_override("font_color")
	status_label.show()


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
	var brush_type: SemanticBrush.BrushType = BrushTypeOptions.brush_type_at(option_button, index)
	if brush_type == SemanticBrush.BrushType.UNKNOWN:
		return
	var brush_tool: BrushTool = tool_controller.get_tool("brush_tool") as BrushTool
	if brush_tool != null:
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
	var connection_tool: ConnectionTool = tool_controller.get_tool("connection_tool") as ConnectionTool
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
	var connection_tool: ConnectionTool = tool_controller.get_tool("connection_tool") as ConnectionTool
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
				var item_index: int = BrushTypeOptions.index_of(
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
