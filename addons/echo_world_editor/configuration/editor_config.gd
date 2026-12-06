## Single configuration access point for the Echo editor addon.
##
## Wraps Godot's `EditorSettings` for the addon's user-local editor preferences
## and exposes the authoritative world cell size as an integer. The host injects
## its project value with `set_cell_size()`; the addon never reads host settings
## itself and falls back to `DEFAULT_TILE_SIZE` when no value is injected. Editor
## components receive one shared `EditorConfig` instance instead of reaching for
## `EditorSettings` on their own.
@tool
class_name EditorConfig
extends RefCounted

const PREFERENCES_PREFIX: String = "echo_world_editor/preferences/"
const SHOW_GRID_KEY: String = PREFERENCES_PREFIX + "show_grid"
const SNAP_ENABLED_KEY: String = PREFERENCES_PREFIX + "snap_enabled"
const SHOW_PREVIEW_KEY: String = PREFERENCES_PREFIX + "show_preview"

## Cell size used when the host injects no value. Kept as a named constant so
## fallback call sites do not repeat the literal.
const DEFAULT_TILE_SIZE: int = 32

var _tile_size: int = DEFAULT_TILE_SIZE

## Internal fallback storage for boolean preferences when `EditorSettings`
## is unavailable (headless or test runtimes). Keys map to their values.
var _fallback_settings: Dictionary = {}


func _init(tile_size: int = DEFAULT_TILE_SIZE) -> void:
	_tile_size = tile_size


func get_cell_size() -> int:
	return _tile_size


## Override the cell size after construction.
##
## The host calls this once the plugin has created its `EditorConfig`, so the
## addon can honour the project's tile size without referencing host settings.
## Non-positive values are ignored and the current cell size stays in effect.
func set_cell_size(value: int) -> void:
	if value <= 0:
		push_warning("EditorConfig: ignoring non-positive cell size %d" % value)
		return
	_tile_size = value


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
