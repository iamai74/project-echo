## EditorConfig unit tests.
##
## EditorConfig is the single configuration access point for the Echo World
## Editor addon: it exposes the authoritative world cell size from the
## WorldSettings instance the plugin injects, and wraps Godot's editor-only
## EditorSettings for three user-local preferences (show_grid, snap_enabled,
## show_preview).
##
## Outside a running editor (the headless GdUnit4 runtime, where
## Engine.is_editor_hint() is false) the preferences are stored in an in-memory
## fallback, so defaults, invalid data and round-trips are all testable here.
## Inside the editor the same tests exercise EditorSettings; before_test() and
## after_test() snapshot and restore the user's saved values.
extends GdUnitTestSuite

const PREFERENCE_KEYS := [
	EditorConfig.SHOW_GRID_KEY,
	EditorConfig.SNAP_ENABLED_KEY,
	EditorConfig.SHOW_PREVIEW_KEY,
]

var _settings_snapshot: Dictionary = {}


## Snapshots the three preferences before each test so a preference test that
## runs in an editor context cannot leave the user's EditorSettings changed.
func before_test() -> void:
	if not Engine.is_editor_hint():
		return
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	for key in PREFERENCE_KEYS:
		_settings_snapshot[key] = [settings.has_setting(key), settings.get_setting(key)]


func after_test() -> void:
	if _settings_snapshot.is_empty():
		return
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	for key in _settings_snapshot:
		var entry: Array = _settings_snapshot[key]
		if entry[0]:
			settings.set_setting(key, entry[1])
		else:
			settings.erase(key)
	_settings_snapshot.clear()


# --- Cell size (headless-testable) -----------------------------------
#
## The class instantiates headless and is a RefCounted value object; this also
## proves the addon's @tool EditorConfig script compiles and loads in a runtime
## (headless) context.
func test_config_instantiates_as_refcounted() -> void:
	var config = auto_free(EditorConfig.new())

	assert_object(config).is_not_null()
	assert_bool(config is EditorConfig).is_true()
	assert_bool(config is RefCounted).is_true()


## get_cell_size() reads the WorldSettings instance the plugin injects, not a
## global or a second editor-local setting.
func test_get_cell_size_reads_injected_world_settings() -> void:
	var settings = auto_free(WorldSettings.new())
	settings.tile_size = 16
	var config = auto_free(EditorConfig.new(settings))

	assert_int(config.get_cell_size()).is_equal(16)


## The plugin injects World.settings, the single authoritative source.
func test_get_cell_size_matches_world_tile_size() -> void:
	var config = auto_free(EditorConfig.new(World.settings))

	assert_int(config.get_cell_size()).is_equal(World.settings.tile_size)


## With no WorldSettings injected, get_cell_size() falls back to the
## WorldSettings default instead of a hardcoded literal.
func test_get_cell_size_falls_back_to_world_settings_default() -> void:
	var default_settings = auto_free(WorldSettings.new())
	var config = auto_free(EditorConfig.new())

	assert_int(config.get_cell_size()).is_equal(default_settings.tile_size)


# --- Editor preferences ----------------------------------------------

## When no preference value is saved, each getter returns its `true` default.
func test_default_getters_return_true() -> void:
	var config = auto_free(EditorConfig.new(World.settings))

	assert_bool(config.is_grid_visible()).is_true()
	assert_bool(config.is_snap_enabled()).is_true()
	assert_bool(config.is_preview_visible()).is_true()


## A wrong-typed stored value falls back to the default instead of throwing.
func test_invalid_type_falls_back_to_default() -> void:
	var config = auto_free(EditorConfig.new(World.settings))
	if Engine.is_editor_hint():
		var settings: EditorSettings = EditorInterface.get_editor_settings()
		settings.set_setting(EditorConfig.SHOW_GRID_KEY, "not_a_bool")
	else:
		config._fallback_settings[EditorConfig.SHOW_GRID_KEY] = "not_a_bool"

	assert_bool(config.is_grid_visible()).is_true()


## Setting a preference persists: a subsequent getter returns the written value.
func test_preference_round_trip_persists() -> void:
	var config = auto_free(EditorConfig.new(World.settings))

	config.set_grid_visible(false)
	assert_bool(config.is_grid_visible()).is_false()

	config.set_snap_enabled(true)
	assert_bool(config.is_snap_enabled()).is_true()

	config.set_preview_visible(false)
	assert_bool(config.is_preview_visible()).is_false()
