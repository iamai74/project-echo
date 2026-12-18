# gdlint:ignore=max-file-lines,max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
## EditorConfig unit tests.
##
## EditorConfig is the single configuration access point for the Echo World
## Editor addon: it exposes the authoritative world cell size as an integer
## (default 32, overridden by the host), and wraps Godot's editor-only
## EditorSettings for three user-local preferences (show_grid, snap_enabled,
## show_preview).
##
## Outside a running editor (the headless GdUnit4 runtime, where
## Engine.is_editor_hint() is false) the preferences are stored in an in-memory
## fallback, so defaults, invalid data and round-trips are all testable here.
## Inside the editor the same tests exercise EditorSettings; before_test() and
## after_test() snapshot and restore the user's saved values.
##
## The EditorSettings-backed branches of `_get_bool()`/`_set_bool()` are only
## reachable when `Engine.is_editor_hint()` is true, which the headless coverage
## runner never is. To exercise them headlessly, a test-only copy of the real
## editor_config.gd source is compiled with its editor dependencies stubbed:
## `_has_editor_settings()` reports the stubbed context and
## `EditorInterface.get_editor_settings()` returns an in-memory fake. The copy
## runs the same statements as production, including the CoverageRecorder calls
## the coverage runner inserts into the source. This follows the pattern in
## `test_plugin.gd`.
extends GdUnitTestSuite

const PREFERENCE_KEYS := [
	EditorConfig.SHOW_GRID_KEY,
	EditorConfig.SNAP_ENABLED_KEY,
	EditorConfig.SHOW_PREVIEW_KEY,
]

const CONFIG_SCRIPT_PATH: String = "res://addons/echo_world_editor/configuration/editor_config.gd"

const EDITOR_STUBS: String = """
class StubEditorSettings extends RefCounted:
	var _values: Dictionary = {}

	func has_setting(key: String) -> bool:
		return _values.has(key)

	func get_setting(key: String) -> Variant:
		return _values.get(key)

	func set_setting(key: String, value: Variant) -> void:
		_values[key] = value

	func erase(key: String) -> void:
		_values.erase(key)


var force_editor_settings: bool = false
var stub_editor_settings: Variant = null


func stub_new_settings() -> Variant:
	return StubEditorSettings.new()


func _stub_has_editor_settings() -> bool:
	return force_editor_settings


func _stub_get_editor_settings() -> Variant:
	return stub_editor_settings
"""

var _settings_snapshot: Dictionary = {}
var _config_script: GDScript = null


## Snapshots the three preferences before each test so a preference test that
## runs in an editor context cannot leave the user's EditorSettings changed.
## Also compiles the headless harness used by the EditorSettings branch tests.
func before_test() -> void:
	_config_script = _build_headless_config_script()
	if not Engine.is_editor_hint():
		return
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	for key in PREFERENCE_KEYS:
		_settings_snapshot[key] = [settings.has_setting(key), settings.get_setting(key)]


func after_test() -> void:
	_config_script = null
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


## get_cell_size() reads the cell size the config was constructed with, not a
## global or a second editor-local setting.
func test_get_cell_size_reads_constructed_cell_size() -> void:
	var config = auto_free(EditorConfig.new(16))

	assert_int(config.get_cell_size()).is_equal(16)


## The host may pass World.settings.tile_size to keep the addon in sync with the
## project; the addon itself never reads host settings.
func test_host_can_pass_world_tile_size() -> void:
	var config = auto_free(EditorConfig.new(World.settings.tile_size))

	assert_int(config.get_cell_size()).is_equal(World.settings.tile_size)


## With no cell size injected, get_cell_size() falls back to the default.
func test_get_cell_size_falls_back_to_default() -> void:
	var config = auto_free(EditorConfig.new())

	assert_int(config.get_cell_size()).is_equal(32)


## A host bootstrapper can override the cell size after the plugin created its
## shared EditorConfig instance.
func test_set_cell_size_overrides_value() -> void:
	var config = auto_free(EditorConfig.new())
	config.set_cell_size(48)

	assert_int(config.get_cell_size()).is_equal(48)


## A non-positive cell size is ignored so a bad host value cannot break the
## grid conversion; the previous value stays in effect.
func test_set_cell_size_ignores_non_positive_values() -> void:
	var config = auto_free(EditorConfig.new(16))
	config.set_cell_size(0)
	config.set_cell_size(-32)

	assert_int(config.get_cell_size()).is_equal(16)


# --- Editor preferences ----------------------------------------------

## When no preference value is saved, each getter returns its `true` default.
func test_default_getters_return_true() -> void:
	var config = auto_free(EditorConfig.new(World.settings.tile_size))

	assert_bool(config.is_grid_visible()).is_true()
	assert_bool(config.is_snap_enabled()).is_true()
	assert_bool(config.is_preview_visible()).is_true()


## A wrong-typed stored value falls back to the default instead of throwing.
func test_invalid_type_falls_back_to_default() -> void:
	var config = auto_free(EditorConfig.new(World.settings.tile_size))
	if Engine.is_editor_hint():
		var settings: EditorSettings = EditorInterface.get_editor_settings()
		settings.set_setting(EditorConfig.SHOW_GRID_KEY, "not_a_bool")
	else:
		config._fallback_settings[EditorConfig.SHOW_GRID_KEY] = "not_a_bool"

	assert_bool(config.is_grid_visible()).is_true()


## Setting a preference persists: a subsequent getter returns the written value.
func test_preference_round_trip_persists() -> void:
	var config = auto_free(EditorConfig.new(World.settings.tile_size))

	config.set_grid_visible(false)
	assert_bool(config.is_grid_visible()).is_false()

	config.set_snap_enabled(true)
	assert_bool(config.is_snap_enabled()).is_true()

	config.set_preview_visible(false)
	assert_bool(config.is_preview_visible()).is_false()


# --- EditorSettings-backed branches (headless harness) -------------------

## With a saved boolean for every preference, each getter returns that value
## from EditorSettings rather than the default. This exercises the full
## has_setting/get_setting/type-check/return path of `_get_bool()`.
func test_editor_settings_getters_return_saved_values() -> void:
	var config: Variant = _new_editor_config_stub()
	var settings: Variant = config.get("stub_editor_settings")
	settings.set_setting(EditorConfig.SHOW_GRID_KEY, false)
	settings.set_setting(EditorConfig.SNAP_ENABLED_KEY, false)
	settings.set_setting(EditorConfig.SHOW_PREVIEW_KEY, true)

	assert_bool(config.call("is_grid_visible")).is_false()
	assert_bool(config.call("is_snap_enabled")).is_false()
	assert_bool(config.call("is_preview_visible")).is_true()


## A preference with no saved setting falls back to the getter default (true)
## even when EditorSettings is available.
func test_editor_settings_getters_default_when_setting_missing() -> void:
	var config: Variant = _new_editor_config_stub()

	assert_bool(config.call("is_grid_visible")).is_true()
	assert_bool(config.call("is_snap_enabled")).is_true()
	assert_bool(config.call("is_preview_visible")).is_true()


## A wrong-typed saved value falls back to the default instead of throwing.
func test_editor_settings_getters_default_on_wrong_type() -> void:
	var config: Variant = _new_editor_config_stub()
	var settings: Variant = config.get("stub_editor_settings")
	settings.set_setting(EditorConfig.SHOW_GRID_KEY, "not_a_bool")
	settings.set_setting(EditorConfig.SNAP_ENABLED_KEY, 7)
	settings.set_setting(EditorConfig.SHOW_PREVIEW_KEY, null)

	assert_bool(config.call("is_grid_visible")).is_true()
	assert_bool(config.call("is_snap_enabled")).is_true()
	assert_bool(config.call("is_preview_visible")).is_true()


## A null EditorSettings object falls back to the default rather than erroring.
func test_editor_settings_getters_default_when_settings_unavailable() -> void:
	var config: Variant = _new_editor_config_without_settings()

	assert_bool(config.call("is_grid_visible")).is_true()
	assert_bool(config.call("is_snap_enabled")).is_true()
	assert_bool(config.call("is_preview_visible")).is_true()


## Each setter persists its value into EditorSettings, so a later read returns
## exactly what was written.
func test_editor_settings_setters_persist_values() -> void:
	var config: Variant = _new_editor_config_stub()
	var settings: Variant = config.get("stub_editor_settings")

	config.call("set_grid_visible", false)
	config.call("set_snap_enabled", true)
	config.call("set_preview_visible", false)

	assert_bool(settings.get_setting(EditorConfig.SHOW_GRID_KEY)).is_false()
	assert_bool(settings.get_setting(EditorConfig.SNAP_ENABLED_KEY)).is_true()
	assert_bool(settings.get_setting(EditorConfig.SHOW_PREVIEW_KEY)).is_false()
	assert_bool(config.call("is_grid_visible")).is_false()
	assert_bool(config.call("is_snap_enabled")).is_true()
	assert_bool(config.call("is_preview_visible")).is_false()


## Setters are a no-op when EditorSettings is unavailable; the in-memory
## fallback is not touched because the config reports an editor context.
func test_editor_settings_setters_noop_when_settings_unavailable() -> void:
	var config: Variant = _new_editor_config_without_settings()

	config.call("set_grid_visible", false)
	config.call("set_snap_enabled", false)
	config.call("set_preview_visible", false)

	assert_bool(config.call("is_grid_visible")).is_true()
	assert_bool(config.call("is_snap_enabled")).is_true()
	assert_bool(config.call("is_preview_visible")).is_true()


# --- Harness helpers -----------------------------------------------------

## Build a headless copy of the real editor_config.gd with editor-only
## dependencies stubbed. String replacements keep line counts identical so the
## instrumented CoverageRecorder calls still refer to the production lines.
func _build_headless_config_script() -> GDScript:
	var source: String = FileAccess.get_file_as_string(CONFIG_SCRIPT_PATH)
	source = source.replace("class_name EditorConfig", "")
	source = source.replace(
		"var settings: EditorSettings = EditorInterface.get_editor_settings()",
		"var settings: Variant = _stub_get_editor_settings()"
	)
	source = source.replace("Engine.is_editor_hint()", "_stub_has_editor_settings()")
	source += "\n\n" + EDITOR_STUBS
	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessEditorConfig.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless EditorConfig harness: %s" % error)
	return script


## A stub config whose `_has_editor_settings()` is true and which owns an
## in-memory EditorSettings fake.
func _new_editor_config_stub() -> Variant:
	var config: Variant = auto_free(_config_script.call("new"))
	config.set("force_editor_settings", true)
	config.set("stub_editor_settings", config.call("stub_new_settings"))
	return config


## A stub config with an editor context but a null EditorSettings object.
func _new_editor_config_without_settings() -> Variant:
	var config: Variant = auto_free(_config_script.call("new"))
	config.set("force_editor_settings", true)
	config.set("stub_editor_settings", null)
	return config
@warning_ignore_restore("inferred_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

