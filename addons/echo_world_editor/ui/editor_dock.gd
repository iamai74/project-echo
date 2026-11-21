## Minimal EditorDock for the Echo World Editor.
##
## Displays the addon title and the current editor context status. It holds no
## dependency on EditorPlugin: the editor context is passed in through
## set_context(), so the dock can be instantiated and inspected in isolation.
##
## The dock also shows the authoritative cell size and reads and writes three
## editor preferences (show grid, snap to grid, show preview) through the shared
## EditorConfig: the check buttons store the values in EditorSettings and are
## synced from it on set_config(). Grid rendering, snapping, and preview are
## later milestones; the buttons hold the preferences only.
##
## Marked `@tool` so the script runs in the editor: the plugin instantiates this
## dock and calls its methods from a tool context, which requires a tool script
## (otherwise the methods run on a placeholder instance).
@tool
class_name EchoWorldEditorDock
extends EditorDock

const TITLE: String = "Echo World Editor"

const TITLE_LABEL_PATH: String = "VBoxContainer/title_label"
const STATUS_LABEL_PATH: String = "VBoxContainer/status_label"

const SHOW_GRID_BUTTON_PATH: String = "VBoxContainer/show_grid_button"
const SNAP_ENABLED_BUTTON_PATH: String = "VBoxContainer/snap_enabled_button"
const SHOW_PREVIEW_BUTTON_PATH: String = "VBoxContainer/show_preview_button"
const CELL_SIZE_LABEL_PATH: String = "VBoxContainer/cell_size_label"

## Holds the shared editor configuration the plugin passes in.
##
## The dock reads the three editor preferences from this config on set_config()
## and writes toggle changes back through it. A null reference is stored as-is
## and handled safely by the toggle handlers.
var config: EditorConfig = null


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
