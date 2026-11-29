## Entry point for the Echo World Editor addon.
##
## Godot instantiates this `EditorPlugin` when the addon is enabled and calls
## `_enter_tree()` / `_exit_tree()` for lifecycle management. The plugin is a
## thin wrapper: it owns an `EditorContext`, an `EditorConfig`, the tool
## controller with its editing tools, and an `EchoWorldEditorDock`, registers
## the dock, refreshes the context when the edited scene changes, routes editor
## input to the active tool, and releases everything on disable. Scene changes
## made by the tools go through `EditorUndoRedoManager`.
@tool
class_name EchoWorldEditorPlugin
extends EditorPlugin

const EditorDockScene: PackedScene = preload("res://addons/echo_world_editor/ui/editor_dock.tscn")
const ToolControllerScript = preload("res://addons/echo_world_editor/tools/tool_controller.gd")
const ToolContextScript = preload("res://addons/echo_world_editor/tools/tool_context.gd")
const BrushRegistryScript = preload("res://addons/echo_world_editor/brush_registry.gd")
const SelectToolScript = preload("res://addons/echo_world_editor/tools/select_tool.gd")
const BrushToolScript = preload("res://addons/echo_world_editor/tools/brush_tool.gd")
const MarkerToolScript = preload("res://addons/echo_world_editor/tools/marker_tool.gd")
const ConnectionToolScript = preload("res://addons/echo_world_editor/tools/connection_tool.gd")
const EditorValidationScript = preload("res://addons/echo_world_editor/validation/editor_validation.gd")
const ValidationAdapterScript = preload("res://addons/echo_world_editor/validation/validation_adapter.gd")

var context: EditorContext = null
var config: EditorConfig = null
var dock: EchoWorldEditorDock = null
var tool_controller: ToolController = null
var _validation: EditorValidation = null
var _validation_adapter: ValidationAdapter = null
var _last_adapted_issues: Array[ValidationIssue] = []


func _enter_tree() -> void:
	# Register the five built-in brush types first so descriptors are available
	# to the dock and to any tool that queries them during setup.
	BrushRegistryScript.init()

	context = EditorContext.new()
	config = EditorConfig.new(World.settings)

	tool_controller = ToolController.new()
	var tool_context := ToolContext.new(context, config, get_editor_interface())
	tool_controller.set_context(tool_context)

	tool_controller.register_tool(SelectToolScript.new())
	tool_controller.register_tool(BrushToolScript.new())
	tool_controller.register_tool(MarkerToolScript.new())
	tool_controller.register_tool(ConnectionToolScript.new())

	_validation = EditorValidationScript.new()
	_validation_adapter = ValidationAdapterScript.new()

	# Run validation whenever a tool finishes an edit.
	tool_controller.edited.connect(_on_tool_edited)

	# Route selection changes from the active tool to the dock.
	tool_controller.selection_changed.connect(_on_tool_selection_changed)

	dock = EditorDockScene.instantiate() as EchoWorldEditorDock
	dock.title = EchoWorldEditorDock.TITLE
	dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL

	add_dock(dock)

	# A dock property edit happens without a tool edit, so the dock reports it
	# directly; re-run validation so the issue list reflects the new value.
	dock.marker_edited.connect(_on_tool_edited)
	dock.connection_edited.connect(_on_tool_edited)
	dock.revalidate_requested.connect(_run_validation)

	# Scene changes arrive through EditorPlugin signals, not a virtual callback:
	# `scene_changed` for the scene that just became active and `scene_closed`
	# for a closed one.
	scene_changed.connect(_on_scene_changed)
	scene_closed.connect(_on_scene_closed)

	# Classify the scene that is open at enable time so the dock shows the
	# initial status immediately.
	context.refresh(get_editor_interface())
	tool_controller.notify_scene_changed()
	dock.set_tool_controller(tool_controller)
	dock.set_context(context)
	dock.set_config(config)
	dock.set_editor_interface(get_editor_interface())


func _exit_tree() -> void:
	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	if scene_closed.is_connected(_on_scene_closed):
		scene_closed.disconnect(_on_scene_closed)

	if tool_controller != null:
		if tool_controller.edited.is_connected(_on_tool_edited):
			tool_controller.edited.disconnect(_on_tool_edited)
		if tool_controller.selection_changed.is_connected(_on_tool_selection_changed):
			tool_controller.selection_changed.disconnect(_on_tool_selection_changed)
		tool_controller.cleanup()
		tool_controller = null

	# `remove_dock()` only unregisters the dock; freeing it stays with the plugin.
	if dock != null:
		if dock.marker_edited.is_connected(_on_tool_edited):
			dock.marker_edited.disconnect(_on_tool_edited)
		if dock.connection_edited.is_connected(_on_tool_edited):
			dock.connection_edited.disconnect(_on_tool_edited)
		if dock.revalidate_requested.is_connected(_run_validation):
			dock.revalidate_requested.disconnect(_run_validation)
		remove_dock(dock)
		dock.queue_free()

	dock = null
	_validation_adapter = null
	_last_adapted_issues = []
	_validation = null
	context = null
	config = null

	# The registry is editor metadata with no scene nodes; dropping it keeps a
	# disable/enable cycle from carrying stale registrations.
	BrushRegistryScript.reset()


func _on_scene_changed(scene_root: Node) -> void:
	if scene_root != null:
		_apply_scene_root(scene_root)
		return
	# A new empty scene reports a null root; read the editor once the change has
	# settled so the root that actually opened is classified.
	_refresh_from_editor.call_deferred()


func _on_scene_closed(_filepath: String) -> void:
	# Another scene may become active, or none; read the editor after the close
	# has settled instead of assuming either outcome.
	_refresh_from_editor.call_deferred()


func _apply_scene_root(root: Node) -> void:
	if context == null or dock == null:
		return
	context.apply_edited_scene_root(root)
	if tool_controller != null:
		tool_controller.notify_scene_changed()
	dock.set_context(context)
	# Drop the previous scene's results before the deferred run so a scene
	# change never shows stale issues or a stale bake gate.
	_last_adapted_issues = []
	dock.set_validation_issues([])
	_run_validation.call_deferred()


func _refresh_from_editor() -> void:
	if context == null or dock == null:
		return
	context.refresh(get_editor_interface())
	if tool_controller != null:
		tool_controller.notify_scene_changed()
	dock.set_context(context)
	_last_adapted_issues = []
	dock.set_validation_issues([])
	_run_validation.call_deferred()


func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if tool_controller == null:
		return false
	var handled: bool = tool_controller.process_input(event)
	# The overlay only repaints on request; mouse motion and handled input both
	# change what the active tool wants to draw.
	if handled or event is InputEventMouseMotion:
		update_overlays()
	return handled


func _forward_canvas_draw_over_viewport(viewport_control: Control) -> void:
	if tool_controller != null:
		tool_controller.draw_over_viewport(viewport_control)


## Called when a tool emits its `edited` signal after modifying the scene.
##
## Runs validation on the current edited scene and updates the dock with
## any issues found.
func _on_tool_edited() -> void:
	_run_validation()


## Forward a selection change from the active tool to the dock.
##
## A `MarkerBrush` populates the dock's Marker Properties section and a
## `ConnectionPointBrush` populates its Connection Properties section; any
## other brush or a null selection clears both.
func _on_tool_selection_changed(brush: SemanticBrush) -> void:
	if dock == null:
		return
	if brush is MarkerBrush:
		dock.set_selected_marker(brush as MarkerBrush)
	else:
		dock.set_selected_marker(null)
	if brush is ConnectionPointBrush:
		dock.set_selected_connection(brush as ConnectionPointBrush)
	else:
		dock.set_selected_connection(null)


## Called when the scene changes; runs validation on the new scene.
##
## Defers so the scene tree has time to settle after the change.
func _run_validation() -> void:
	if _validation == null or _validation_adapter == null or dock == null or context == null:
		return
	if not context.is_authoring:
		_last_adapted_issues = []
		dock.set_validation_issues([])
		return
	var raw_issues: Array[BakeIssue] = _validation.validate_scene(context.current_scene_root)
	var adapted: Array[ValidationIssue] = _validation_adapter.adapt_issues(
		raw_issues, context.current_scene_root
	)
	_last_adapted_issues = adapted
	dock.set_validation_issues(adapted)


## Return true when the last validation run produced no ERROR or FATAL issues.
##
## This is the author-facing bake gate for Stage 9: a room with errors is not
## safe to bake even though `BakePipeline` itself only stops on FATAL issues.
## Returns true when no validation has run yet or no adapter is available, so a
## missing adapter never blocks the bake in unexpected circumstances. Callers
## should run validation before gating on this value.
func is_validation_safe_to_bake() -> bool:
	if _validation_adapter == null:
		return true
	return _validation_adapter.is_safe_to_bake(_last_adapted_issues)
