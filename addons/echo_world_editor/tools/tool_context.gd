## Shared editor context passed to a `Tool` when it becomes active.
##
## Tools read the edited scene, the editor configuration and, when available,
## the editor interface through this object instead of reaching for globals.
## `editor_interface` may be `null` in headless contexts such as GdUnit4 runs;
## tools must guard against a null interface before calling it.
##
## This is a data holder only: it never calls editor APIs and never mutates
## `editor_context` or `editor_config`. Those objects belong to the plugin.
@tool
class_name ToolContext
extends RefCounted

## Classification of the scene currently open in the editor.
var editor_context: EditorContext = null

## Shared editor preferences and cell size.
var editor_config: EditorConfig = null

## Editor API for tools that need it. May be `null` in headless contexts;
## tools must guard against null before calling it.
var editor_interface: EditorInterface = null

## Root of the scene currently being edited, or `null` when none is open.
##
## Read-only computed view of `editor_context.current_scene_root`.
var edited_scene_root: Node:
	get:
		if editor_context == null:
			return null
		return editor_context.current_scene_root


func _init(
	editor_context: EditorContext,
	editor_config: EditorConfig,
	editor_interface: EditorInterface = null
) -> void:
	self.editor_context = editor_context
	self.editor_config = editor_config
	self.editor_interface = editor_interface
