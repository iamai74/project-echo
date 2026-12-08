## Host bootstrapper for the Echo World Editor addon.
##
## Configures the addon after it is enabled: injects the project cell size
## into `EditorConfig`, supplies the host theme applyer and default theme
## path, and provides a registration point for custom extensions.
##
## This plugin must be enabled *after* `addons/echo_world_editor/plugin.cfg`
## in `[editor_plugins]` so the addon's `EchoWorldEditorPlugin` is already
## available when this runs.
@tool
extends EditorPlugin

const ThemeStepConfigScript = preload(
	"res://addons/echo_world_editor/configuration/theme_step_config.gd"
)
const WORLD_SETTINGS_PATH := "res://resources/world/world_settings.tres"
const DEFAULT_THEME_PATH := "res://resources/themes/default/default_theme.tres"

var _echo_plugin: EchoWorldEditorPlugin = null


func _enter_tree() -> void:
	# Defer configuration until the scene tree has settled and all editor
	# plugins are fully initialised. In headless editor mode plugins may not
	# be discoverable immediately on `_enter_tree`.
	_configure_deferred.call_deferred()


func _configure_deferred() -> void:
	_echo_plugin = _find_echo_plugin()
	if _echo_plugin == null:
		push_warning(
			"EchoWorldEditorBootstrap: EchoWorldEditorPlugin not found. "
			+ "Make sure echo_world_editor is enabled before this plugin."
		)
		return

	# 1. Inject project cell size into the addon's EditorConfig.
	_inject_cell_size()

	# 2. Configure the default theme step with host applyer and theme path.
	_configure_theme_step()

	# 3. Register Project Echo custom extensions (no-op placeholder).
	_register_custom_extensions()


func _exit_tree() -> void:
	# Drop the host callable and path so a disabled bootstrapper cannot leave a
	# stale applyer behind for a still-enabled addon.
	_clear_theme_step_config()
	_echo_plugin = null


## Find the running EchoWorldEditorPlugin among enabled editor plugins.
##
## Godot adds every enabled `EditorPlugin` as a child of the editor's
## `EditorNode`, which is neither `get_base_control()` nor a direct child of
## the tree root. Walk the tree from the root so the depth does not matter.
func _find_echo_plugin() -> EchoWorldEditorPlugin:
	var base := get_editor_interface().get_base_control()
	if base == null:
		return null
	return _find_echo_plugin_in(base.get_tree().root)


func _find_echo_plugin_in(node: Node) -> EchoWorldEditorPlugin:
	for child in node.get_children():
		if child is EchoWorldEditorPlugin:
			return child as EchoWorldEditorPlugin
		var found := _find_echo_plugin_in(child)
		if found != null:
			return found
	return null


## Set the addon's cell size from the host project's World settings.
func _inject_cell_size() -> void:
	if _echo_plugin == null or _echo_plugin.config == null:
		return
	var world_settings := load(WORLD_SETTINGS_PATH) as WorldSettings
	if world_settings == null:
		push_warning("EchoWorldEditorBootstrap: cannot load " + WORLD_SETTINGS_PATH)
		return
	_echo_plugin.config.set_cell_size(world_settings.tile_size)
	# The dock formats the cell size once in `set_config()`; re-apply the shared
	# config so the dock shows the injected value, not the addon default.
	if _echo_plugin.dock != null:
		_echo_plugin.dock.set_config(_echo_plugin.config)


## Configure the static theme step config so baked rooms receive the host theme.
func _configure_theme_step() -> void:
	ThemeStepConfigScript.theme_applyer = _apply_host_theme
	ThemeStepConfigScript.default_theme_path = DEFAULT_THEME_PATH


func _clear_theme_step_config() -> void:
	ThemeStepConfigScript.theme_applyer = Callable()
	ThemeStepConfigScript.default_theme_path = ""


## Host theme application hook injected into the addon theme step.
##
## The addon expects `(room: Node, theme_path: String, room_data: RoomData) -> void`
## but `ThemeApplyer.apply` takes a loaded `ThemeInfo`. This wrapper bridges the gap.
func _apply_host_theme(room: Node, theme_path: String, room_data: RoomData) -> void:
	var theme := load(theme_path) as ThemeInfo
	if theme == null:
		push_error("EchoWorldEditorBootstrap: cannot load theme from " + theme_path)
		return
	ThemeApplyer.new().apply(room, theme, room_data)


## Registration point for Project Echo custom brushes, validators, steps and
## processors. Currently no custom extensions exist; this serves as the
## documented place to add them when they do.
func _register_custom_extensions() -> void:
	# No custom extensions to register yet.
	# When custom brushes, validators, bake steps or processors are added,
	# register them here via their respective addon registries:
	#   - BrushRegistry.get_registry().register_brush_type(...)
	#   - BrushRegistry.get_registry().register_custom_brush(...)
	#   - ValidatorRegistry.get_registry().register(...)
	#   - BakeStepRegistry.get_registry().register(...)
	pass
