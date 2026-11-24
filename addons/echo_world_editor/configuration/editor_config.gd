## Single configuration access point for the Echo World Editor addon.
##
## Wraps Godot's `EditorSettings` for the addon's user-local editor preferences
## and exposes the authoritative world cell size from the `WorldSettings`
## instance the plugin injects. Editor components receive one shared
## `EditorConfig` instance instead of reaching for `EditorSettings` or
## `World` on their own.
@tool
class_name EditorConfig
extends RefCounted

const PREFERENCES_PREFIX: String = "echo_world_editor/preferences/"
const SHOW_GRID_KEY: String = PREFERENCES_PREFIX + "show_grid"
const SNAP_ENABLED_KEY: String = PREFERENCES_PREFIX + "snap_enabled"
const SHOW_PREVIEW_KEY: String = PREFERENCES_PREFIX + "show_preview"

var _world_settings: WorldSettings = null

## Internal fallback storage for boolean preferences when `EditorSettings`
## is unavailable (headless or test runtimes). Keys map to their values.
var _fallback_settings: Dictionary = {}


func _init(world_settings: WorldSettings = null) -> void:
	_world_settings = world_settings


func get_cell_size() -> int:
	if _world_settings == null:
		push_warning(
			"EditorConfig: WorldSettings unavailable; using the WorldSettings default cell size."
		)
		return WorldSettings.new().tile_size
	return _world_settings.tile_size


func is_grid_visible() -> bool:
	return _get_bool(SHOW_GRID_KEY, true)


func set_grid_visible(value: bool) -> void:
	_set_bool(SHOW_GRID_KEY, value)


func is_snap_enabled() -> bool:
	return _get_bool(SNAP_ENABLED_KEY, true)


func set_snap_enabled(value: bool) -> void:
	_set_bool(SNAP_ENABLED_KEY, value)


func is_preview_visible() -> bool:
	return _get_bool(SHOW_PREVIEW_KEY, true)


func set_preview_visible(value: bool) -> void:
	_set_bool(SHOW_PREVIEW_KEY, value)


func _get_bool(key: String, default: bool) -> bool:
	if not _has_editor_settings():
		if key in _fallback_settings:
			var value: Variant = _fallback_settings[key]
			if typeof(value) == TYPE_BOOL:
				return value as bool
		return default
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	if settings == null:
		return default
	if not settings.has_setting(key):
		return default
	var value: Variant = settings.get_setting(key)
	if typeof(value) != TYPE_BOOL:
		return default
	return value


func _set_bool(key: String, value: bool) -> void:
	if not _has_editor_settings():
		_fallback_settings[key] = value
		return
	var settings: EditorSettings = EditorInterface.get_editor_settings()
	if settings != null:
		settings.set_setting(key, value)


## Return `true` when `EditorSettings` can be read and written.
##
## `EditorSettings` is only reachable from a running editor, so headless runs
## (including the GdUnit4 test runner) store preferences in the in-memory
## fallback instead.
func _has_editor_settings() -> bool:
	return Engine.is_editor_hint()
