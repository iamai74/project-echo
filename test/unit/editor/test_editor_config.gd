## EditorConfig unit tests.
##
## EditorConfig is the single configuration access point for the Echo World
## Editor addon: it exposes the authoritative world cell size from the
## WorldSettings instance the plugin injects, and wraps Godot's editor-only
## EditorSettings for three user-local preferences (show_grid, snap_enabled,
## show_preview).
##
## The cell-size resolution is headless-testable: the injected WorldSettings and
## the null-settings fallback are plain values. The boolean preferences are
## stored in EditorSettings through EditorInterface.get_editor_settings(); that
## call is unavailable in the headless GdUnit4 runtime — verified:
## Engine.is_editor_hint() is false and EditorInterface.get_editor_settings()
## raises a SCRIPT ERROR ("Nonexistent function"). Calling any preference getter
## or setter therefore errors in a headless run, so the default-value,
## invalid-data fallback and set/get round-trip assertions cannot execute here.
## They are kept as skipped tests using the project's @TestCase(_do_skip)
## convention (see test/unit/brush/test_brushes.gd) and are covered by the
## Editor Configuration plan's manual Editor verification (Task 08), following
## the headless-test convention in test/unit/editor/test_editor_context.gd.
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


# --- Editor preferences (manual / EditorSettings) --------------------
#
## The three boolean preferences live in EditorSettings via
## EditorInterface.get_editor_settings(), which is editor-only and unavailable
## in the headless GdUnit4 runtime. Each assertion below is the intended
## behaviour, kept and skipped for manual Editor verification (Task 08).
## before_test()/after_test() snapshot and restore the user's values.


## When no preference value is saved, each getter returns its `true` default.
func test_default_getters_return_true(
	_do_skip := true,
	_skip_reason := (
		"EditorConfig's boolean getters read EditorSettings via EditorInterface.get_editor_settings(), "
		+ "which is unavailable in the headless GdUnit4 runtime (Engine.is_editor_hint() is false; "
		+ "the call raises a SCRIPT ERROR). Verify in the Editor GUI with no saved value, per Task 08."
	),
) -> void:
	var config = auto_free(EditorConfig.new(World.settings))

	assert_bool(config.is_grid_visible()).is_true()
	assert_bool(config.is_snap_enabled()).is_true()
	assert_bool(config.is_preview_visible()).is_true()


## A wrong-typed stored value falls back to the default instead of throwing.
func test_invalid_type_falls_back_to_default(
	_do_skip := true,
	_skip_reason := (
		"Storing a wrong-typed preference requires EditorSettings.set_setting, "
		+ "unavailable in the headless GdUnit4 runtime. Verify in the Editor GUI that a non-bool "
		+ "value makes the getter return its default, per Task 08."
	),
) -> void:
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	settings.set_setting(EditorConfig.SHOW_GRID_KEY, "not_a_bool")

	var config = auto_free(EditorConfig.new(World.settings))

	assert_bool(config.is_grid_visible()).is_true()


## Setting a preference persists: a subsequent getter returns the written value.
func test_preference_round_trip_persists(
	_do_skip := true,
	_skip_reason := (
		"EditorSettings set/get round-trip is unavailable in the headless GdUnit4 runtime. "
		+ "Verify in the Editor GUI that toggling a preference and reading it back reflects the "
		+ "new value, per Task 08."
	),
) -> void:
	var config = auto_free(EditorConfig.new(World.settings))

	config.set_grid_visible(false)
	assert_bool(config.is_grid_visible()).is_false()

	config.set_snap_enabled(true)
	assert_bool(config.is_snap_enabled()).is_true()

	config.set_preview_visible(false)
	assert_bool(config.is_preview_visible()).is_false()
