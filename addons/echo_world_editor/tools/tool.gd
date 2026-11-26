## Base class for Echo World Editor tools.
##
## A `Tool` is a plain, headless-testable `RefCounted` object with a small
## virtual interface and safe no-op defaults. The Echo World Editor hosts
## multiple independent editing tools (selection, brush placement, markers,
## connection points, …) behind this abstraction; a `ToolController` owns the
## instances, decides which tool is active, and routes editor input, viewport
## drawing, and scene-change notifications to the active tool.
##
## Subclasses override only the methods they need; every method has a safe
## default, so a bare `Tool` is fully functional. The base class carries no
## editor-only dependency and creates no scene nodes.
@tool
class_name Tool
extends RefCounted

## Emitted when the tool completes an edit that modifies the scene.
##
## The plugin connects to this signal so it can run validation and update
## the dock after every brush creation, move, or deletion.
signal edited

## Emitted when the selection changes.
##
## `marker` is the newly selected `MarkerBrush`, or `null` when the selection
## is cleared or the selected brush is not a marker. The plugin forwards this
## to the dock so it can show or hide the marker property editor.
signal selection_changed(marker: MarkerBrush)

## Stable identifier for the base `Tool`.
##
## GDScript does not let a subclass redeclare an inherited constant, so a
## concrete subclass customizes its id by overriding `get_id()` (returning a
## unique, non-empty string literal rather than a scanned path). A
## `ToolController` uses that id to index and switch tools deterministically.
const TOOL_ID: String = "tool"


## Returns this tool's id.
##
## The base returns `TOOL_ID`; subclasses override this method to return a
## unique id (GDScript does not allow redeclaring the parent constant).
func get_id() -> String:
	return TOOL_ID


## Returns a human-readable name for this tool (used by UI).
##
## The default returns the class's global name; subclasses override to expose a
## friendlier label.
func get_name() -> String:
	return get_script().get_global_name()


## Emit `edited` so the plugin can react to a completed scene modification.
##
## Subclasses call this after the change is committed. The controller forwards
## the signal, so a single connection in the plugin covers every tool.
func notify_edited() -> void:
	edited.emit()


## Called when this tool becomes active.
##
## `context` is the shared `ToolContext` passed by the controller. The base
## implementation is a safe no-op; subclasses override to set up transient
## state on activation.
func enter(_context: ToolContext) -> void:
	pass


## Called when this tool is deactivated.
##
## The base implementation is a safe no-op; subclasses override to tear down
## or reset transient state. The controller calls it before switching away
## from this tool and on plugin disable.
func exit() -> void:
	pass


## Handles an editor input event and reports whether it was consumed.
##
## Returns `false` by default (not consumed). Subclasses override to handle
## editor input and return `true` when they consume the event.
func process_input(_event: InputEvent) -> bool:
	return false


## Draws an overlay onto the 2D viewport.
##
## `viewport_control` is the editor's 2D viewport control supplied by Godot
## during `_forward_canvas_draw_over_viewport()`. The base implementation is a
## safe no-op; subclasses override to render a preview or selection overlay.
func draw_over_viewport(_viewport_control: Control) -> void:
	pass


## Notifies the tool that the edited scene changed.
##
## The base implementation is a safe no-op; subclasses override to react to a
## scene change (for example, clear a selection whose target scene closed).
func scene_changed() -> void:
	pass


## Optional guard consulted before activation.
##
## Returns `true` by default. Subclasses override to refuse activation when
## their preconditions are not met; the controller leaves the previous tool
## active when this returns `false`.
func _can_enter() -> bool:
	return true
