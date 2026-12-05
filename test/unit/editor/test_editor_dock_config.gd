## EchoWorldEditorDock configuration-wiring tests.
##
## The dock stores three user-local editor preferences (show grid, snap to grid,
## show preview) through a shared EditorConfig: its check buttons read the values
## on set_config() and write toggles back through the config's setters.
##
## An EchoWorldEditorDock can only be instantiated by the editor: it extends the
## editor-only EditorDock, which Godot reports as a virtual class, so
## EchoWorldEditorDock.new() raises "Can't inherit from a virtual class" in the
## headless GdUnit4 runtime. The live-dock behaviour — calling set_config(null)
## without crashing and syncing the buttons from the config — is therefore covered
## by the Editor Configuration plan's manual Editor verification (Task 08), kept
## here as skipped tests following the project's @TestCase(_do_skip) convention
## (see test/unit/editor/test_editor_config.gd).
##
## Headless, the config wiring can still be checked through the authored dock
## scene and the dock's default status: the scene authoring proves the three
## check buttons and their toggle connections exist with the correct
## `button_pressed` defaults, the cell-size label exists, and the status label's
## default proves the "No scene" starting state.
extends GdUnitTestSuite

const DOCK_SCENE_PATH: String = "res://addons/echo_world_editor/ui/editor_dock.tscn"

# --- Dock scene config authoring (headless-testable) ------------------


## The three config check buttons are authored in the dock scene: each is a
## CheckButton wired to its toggle handler, so the wiring exists to be exercised
## by set_config() and the toggled signals. The button paths are read from the
## dock's own constants so the test stays in sync with the wiring.
func test_dock_scene_defines_three_config_check_buttons() -> void:
	var scene_text := _load_scene_text()
	for entry in _config_button_cases():
		var path: String = entry[0]
		var declaration := _node_declaration(path)
		(
			assert_bool(scene_text.contains(declaration))
			. override_failure_message("scene missing %s" % declaration)
			. is_true()
		)


## Each config check button defaults to `button_pressed = true`, matching the
## `true` default of the corresponding EditorConfig getter (is_grid_visible,
## is_snap_enabled, is_preview_visible), so the dock opens with every preference
## enabled before a value is persisted. The assertion requires the exact
## property line so `button_pressed = true` cannot pass as `pressed = true`.
func test_config_check_buttons_default_to_button_pressed_true() -> void:
	var scene_text := _load_scene_text()
	for entry in _config_button_cases():
		var path: String = entry[0]
		(
			assert_bool(
				_node_block(scene_text, path.get_file()).contains("\nbutton_pressed = true")
			)
			. override_failure_message("%s does not default to button_pressed = true" % path)
			. is_true()
		)


## The dock scene authors a cell-size label that set_config() fills from
## EditorConfig.get_cell_size(), so the authoritative WorldSettings value is
## visible in the dock instead of being an unused API.
func test_dock_scene_defines_cell_size_label() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="cell_size_label" type="Label" parent="VBoxContainer"]'
	(
		assert_bool(scene_text.contains(declaration))
		. override_failure_message("scene missing %s" % declaration)
		. is_true()
	)


## Each config check button's `toggled` signal is wired to its matching handler,
## so a user toggle reaches the config setter instead of being dropped.
func test_config_toggle_signals_wired_to_handlers() -> void:
	var scene_text := _load_scene_text()
	for entry in _config_button_cases():
		var path: String = entry[0]
		var handler: String = entry[1]
		var connection := _toggled_connection(path, handler)
		(
			assert_bool(scene_text.contains(connection))
			. override_failure_message("scene missing %s" % connection)
			. is_true()
		)


## The status label opens with the no-scene text, the default state the dock
## shows before a context is applied.
func test_status_label_defaults_to_no_scene() -> void:
	var block := _node_block(_load_scene_text(), "status_label")
	(
		assert_bool(block.contains('text = "%s"' % EditorContext.STATUS_NO_SCENE))
		. override_failure_message("status_label does not default to no-scene text")
		. is_true()
	)


# --- Live dock config behaviour (manual / EditorSettings) --------------
#
## set_config() and the toggle handlers run on a live EchoWorldEditorDock, which
## extends the editor-only EditorDock and cannot be constructed headless. Both
## assertions below are the intended behaviour, kept and skipped for manual
## Editor verification (Task 08).


## set_config(null) stores the null reference and returns early, without calling
## any getter or touching the buttons, so a dock with no config never crashes.
func test_set_config_null_does_not_crash(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) and cannot be "
		+ "constructed headless ('Can't inherit from a virtual class'); set_config(null) null-safety "
		+ "is verified manually in Task 08."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())

	dock.set_config(null)

	assert_object(dock.config).is_null()


## After set_config() with a real config, the cell-size label and each check
## button's `button_pressed` state mirror the corresponding config getter, so
## the dock reflects the authoritative cell size and persisted preferences.
func test_set_config_syncs_button_states_from_config(
	_do_skip := true,
	_skip_reason := (
		"Syncing the buttons needs a live EchoWorldEditorDock (editor-only virtual class, "
		+ "unconstructable headless) and EditorConfig's EditorSettings getters, both unavailable "
		+ "in the headless GdUnit4 runtime. Verified manually in Task 08."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var config = auto_free(EditorConfig.new(World.settings.tile_size))

	dock.set_config(config)

	var cell_size_label: Label = dock.get_node_or_null(EchoWorldEditorDock.CELL_SIZE_LABEL_PATH)
	var show_grid_button: CheckButton = dock.get_node_or_null(
		EchoWorldEditorDock.SHOW_GRID_BUTTON_PATH
	)
	var snap_enabled_button: CheckButton = dock.get_node_or_null(
		EchoWorldEditorDock.SNAP_ENABLED_BUTTON_PATH
	)
	var show_preview_button: CheckButton = dock.get_node_or_null(
		EchoWorldEditorDock.SHOW_PREVIEW_BUTTON_PATH
	)
	assert_str(cell_size_label.text).is_equal("Cell size: %d px" % config.get_cell_size())
	assert_bool(show_grid_button.is_pressed()).is_equal(config.is_grid_visible())
	assert_bool(snap_enabled_button.is_pressed()).is_equal(config.is_snap_enabled())
	assert_bool(show_preview_button.is_pressed()).is_equal(config.is_preview_visible())


# --- Helpers ----------------------------------------------------------


func _load_scene_text() -> String:
	return FileAccess.get_file_as_string(DOCK_SCENE_PATH)


## The three config check buttons in scene order: each entry pairs the scene
## path the dock syncs and reads through EditorConfig with the handler the
## button's `toggled` signal is wired to.
func _config_button_cases() -> Array:
	return [
		[EchoWorldEditorDock.SHOW_GRID_BUTTON_PATH, "_on_show_grid_toggled"],
		[EchoWorldEditorDock.SNAP_ENABLED_BUTTON_PATH, "_on_snap_enabled_toggled"],
		[EchoWorldEditorDock.SHOW_PREVIEW_BUTTON_PATH, "_on_show_preview_visible_toggled"],
	]


## Builds the scene node-declaration line for a button scene path.
func _node_declaration(path: String) -> String:
	return (
		'[node name="%s" type="CheckButton" parent="%s"]' % [path.get_file(), path.get_base_dir()]
	)


## Builds the scene connection line that wires a button's `toggled` signal to a
## handler.
func _toggled_connection(path: String, handler: String) -> String:
	return '[connection signal="toggled" from="%s" to="." method="%s"]' % [path, handler]


## Returns the scene text block that declares `node_name`, from its `[node ...]`
## line up to the next top-level section marker (a line starting with `[`).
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
