## Owns `Tool` instances, manages the single active tool, and routes editor
## input, viewport drawing, and scene-change notifications to the active tool.
##
## A plain `RefCounted` with no scene-tree dependency. It is created and owned
## by `EchoWorldEditorPlugin`; it does not depend on `EditorPlugin` or
## `EditorDock` itself.
##
## Tools are retained across switches (not recreated). A tool that wants a
## fresh start should reset its state in `enter()`.
@tool
class_name ToolController
extends RefCounted

## Emitted when the active tool completes an edit that modifies the scene.
##
## Forwarded from the active tool's `edited` signal so the plugin can
## connect once instead of tracking tool switches.
signal edited

## Emitted when the active tool's selection changes.
##
## Forwarded from the active tool's `selection_changed` signal so the plugin
## can connect once instead of tracking tool switches.
signal selection_changed(marker: MarkerBrush)

## Registered tool instances, keyed by id.
var _tools: Dictionary[String, Tool] = {}

## Id of the currently active tool, or empty string when none is active.
var _active_id: String = ""

## Id of the tool to restore when an authoring scene becomes active again.
var _last_active_id: String = ""

## Currently active tool instance, or null when none is active.
var _active: Tool = null

## Shared context passed to tools on activation and scene change.
var _context: ToolContext = null


## Register a tool instance so the controller can manage it.
##
## Rejects a null tool, an empty id, or a duplicate id (logged via `push_error`).
func register_tool(tool: Tool) -> void:
	if tool == null:
		push_error("ToolController: cannot register a null tool")
		return
	var id := tool.get_id()
	if id.is_empty():
		push_error("ToolController: cannot register a tool with an empty id")
		return
	if id in _tools:
		push_error("ToolController: tool id '%s' is already registered" % id)
		return
	_tools[id] = tool


## Return the registered tool with the given id, or `null` if not found.
func get_tool(id: String) -> Tool:
	return _tools.get(id, null)


## Return a list of all registered tool ids.
func get_tool_ids() -> Array[String]:
	return _tools.keys()


## Activate the tool with the given id.
##
## Returns `true` on success, `false` if the tool is not found, cannot enter,
## or activation fails. Switching to the same active tool is a no-op that
## returns `true` without calling exit/enter.
func set_active_tool(id: String) -> bool:
	var tool = _tools.get(id, null)
	if tool == null:
		return false

	if id == _active_id:
		return true

	# Check the guard before tearing down the active tool. A refusal must leave
	# the previous tool active instead of exiting it without a replacement.
	if not tool._can_enter():
		return false

	if _active != null:
		_active.exit()
		_disconnect_edited(_active)
		_disconnect_selection_changed(_active)

	tool.enter(_context)
	_connect_edited(tool)
	_connect_selection_changed(tool)
	_active_id = id
	_active = tool
	_last_active_id = id

	# The previous tool's selection belonged to that tool. Announce an empty
	# selection so the dock does not keep editing a marker the new tool does
	# not track.
	selection_changed.emit(null)
	return true


## Return the currently active tool instance, or `null` if none is active.
func get_active_tool() -> Tool:
	return _active


## Return the id of the currently active tool, or an empty string if none is active.
func get_active_tool_id() -> String:
	return _active_id


## Update the shared context used when tools are activated.
##
## If a tool is currently active, it receives a `scene_changed` notification
## immediately so it can react to the updated context.
func set_context(context: ToolContext) -> void:
	_context = context
	if _active != null:
		_active.scene_changed()


## Return the current shared context.
func get_context() -> ToolContext:
	return _context


## Forward an input event to the active tool, if one is active.
##
## Returns `true` if the active tool consumed the event, `false` otherwise.
func process_input(event: InputEvent) -> bool:
	if _active != null:
		return _active.process_input(event)
	return false


## Forward a viewport draw request to the active tool, if one is active.
func draw_over_viewport(viewport_control: Control) -> void:
	if _active != null:
		_active.draw_over_viewport(viewport_control)


## Notify the active tool of a scene change.
##
## If the new scene is not an authoring scene (`is_authoring == false`), the
## active tool is deactivated and its id is remembered. When an authoring scene
## becomes active again, that tool is reactivated so the user keeps their tool
## across scene switches. The plugin is responsible for refreshing
## `EditorContext` before calling this.
func notify_scene_changed() -> void:
	if _context == null or _context.editor_context == null:
		return

	if _context.editor_context.is_authoring:
		if _active == null:
			if not _last_active_id.is_empty():
				set_active_tool(_last_active_id)
		else:
			_active.scene_changed()
		return

	if _active != null:
		_active.scene_changed()
		_last_active_id = _active_id
		_active.exit()
		_disconnect_edited(_active)
		_disconnect_selection_changed(_active)
		_active = null
		_active_id = ""
		selection_changed.emit(null)


## Clean up the controller state.
##
## Deactivates the active tool and clears all internal references. Called by
## the plugin on `_exit_tree()`.
func cleanup() -> void:
	if _active != null:
		_active.exit()
		_disconnect_edited(_active)
		_disconnect_selection_changed(_active)
	_active = null
	_active_id = ""
	_last_active_id = ""
	_context = null


## Connect the `edited` signal from a tool to this controller's forwarding.
func _connect_edited(tool: Tool) -> void:
	if tool.edited.is_connected(_forward_edited):
		return
	tool.edited.connect(_forward_edited)


## Disconnect the `edited` signal from a tool.
func _disconnect_edited(tool: Tool) -> void:
	if tool.edited.is_connected(_forward_edited):
		tool.edited.disconnect(_forward_edited)


## Forward the active tool's `edited` signal.
func _forward_edited() -> void:
	edited.emit()


## Connect the `selection_changed` signal from a tool to this controller's forwarding.
func _connect_selection_changed(tool: Tool) -> void:
	if tool.selection_changed.is_connected(_forward_selection_changed):
		return
	tool.selection_changed.connect(_forward_selection_changed)


## Disconnect the `selection_changed` signal from a tool.
func _disconnect_selection_changed(tool: Tool) -> void:
	if tool.selection_changed.is_connected(_forward_selection_changed):
		tool.selection_changed.disconnect(_forward_selection_changed)


## Forward the active tool's `selection_changed` signal.
func _forward_selection_changed(marker: MarkerBrush) -> void:
	selection_changed.emit(marker)
