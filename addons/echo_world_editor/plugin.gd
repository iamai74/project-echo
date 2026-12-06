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
const EditorValidationScript = preload(
	"res://addons/echo_world_editor/validation/editor_validation.gd"
)
const ValidationAdapterScript = preload(
	"res://addons/echo_world_editor/validation/validation_adapter.gd"
)
const EditorBakeOrchestratorScript = preload(
	"res://addons/echo_world_editor/bake/editor_bake_orchestrator.gd"
)

var context: EditorContext = null
var config: EditorConfig = null
var dock: EchoWorldEditorDock = null
var tool_controller: ToolController = null
var _validation: EditorValidation = null
var _validation_adapter: ValidationAdapter = null
var _last_adapted_issues: Array[ValidationIssue] = []
var _orchestrator: EditorBakeOrchestrator = null
var _is_baking: bool = false


func _enter_tree() -> void:
	# Register the five built-in brush types first so descriptors are available
	# to the dock and to any tool that queries them during setup.
	BrushRegistryScript.init()

	context = EditorContext.new()
	# The addon must not read host settings. A host bootstrapper injects its tile
	# size with `config.set_cell_size(...)`; without one the addon default (32)
	# keeps the editor usable in a clean project.
	config = EditorConfig.new()

	tool_controller = ToolController.new()
	var tool_context := ToolContext.new(context, config, get_editor_interface())
	tool_controller.set_context(tool_context)

	tool_controller.register_tool(SelectToolScript.new())
	tool_controller.register_tool(BrushToolScript.new())
	tool_controller.register_tool(MarkerToolScript.new())
	tool_controller.register_tool(ConnectionToolScript.new())

	_validation = EditorValidationScript.new()
	_validation_adapter = ValidationAdapterScript.new()
	_orchestrator = EditorBakeOrchestratorScript.new(get_editor_interface())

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
	dock.bake_requested.connect(_on_bake_requested)
	dock.bake_overwrite_confirmed.connect(_on_bake_overwrite_confirmed)
	dock.bake_scene_open_requested.connect(_on_bake_scene_open_requested)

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
		if dock.bake_requested.is_connected(_on_bake_requested):
			dock.bake_requested.disconnect(_on_bake_requested)
		if dock.bake_overwrite_confirmed.is_connected(_on_bake_overwrite_confirmed):
			dock.bake_overwrite_confirmed.disconnect(_on_bake_overwrite_confirmed)
		if dock.bake_scene_open_requested.is_connected(_on_bake_scene_open_requested):
			dock.bake_scene_open_requested.disconnect(_on_bake_scene_open_requested)
		remove_dock(dock)
		dock.queue_free()

	dock = null
	_orchestrator = null
	_is_baking = false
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
	# change never shows stale issues, a stale bake gate, stale bake artifacts
	# or a stale overwrite dialog.
	_is_baking = false
	_last_adapted_issues = []
	dock.set_validation_issues([])
	dock.hide_bake_artifacts()
	dock.set_bake_status("")
	dock.hide_overwrite_dialog()
	var has_scene: bool = not context.current_scene_path.is_empty()
	dock.set_bake_enabled(context.is_authoring and has_scene)
	_run_validation.call_deferred()


func _refresh_from_editor() -> void:
	if context == null or dock == null:
		return
	context.refresh(get_editor_interface())
	if tool_controller != null:
		tool_controller.notify_scene_changed()
	dock.set_context(context)
	# Drop the previous scene's results before the deferred run so a scene
	# change never shows stale issues, a stale bake gate, stale bake artifacts
	# or a stale overwrite dialog.
	_is_baking = false
	_last_adapted_issues = []
	dock.set_validation_issues([])
	dock.hide_bake_artifacts()
	dock.set_bake_status("")
	dock.hide_overwrite_dialog()
	var has_scene: bool = not context.current_scene_path.is_empty()
	dock.set_bake_enabled(context.is_authoring and has_scene)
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


## Flatten a `BakeReport`'s dictionary of issues into a single array.
##
## `BakeReport.get_all_issues()` returns a Dictionary keyed by `IssueType`;
## this helper collects all values into one `Array[BakeIssue]` so the caller
## can pass them to `_adapt_issues`. Mirrors `EditorValidation._flatten_issues`.
func _flatten_report_issues(report: BakeReport) -> Array[BakeIssue]:
	var issues: Array[BakeIssue] = []
	var by_type: Dictionary = report.get_all_issues()
	for key in by_type.keys():
		var group: Array = by_type[key]
		for i in range(group.size()):
			issues.append(group[i] as BakeIssue)
	return issues


## Adapt an array of raw `BakeIssue`s into `ValidationIssue`s for the dock.
##
## Returns an empty array when the adapter or scene root is unavailable.
func _adapt_issues(raw_issues: Array[BakeIssue]) -> Array[ValidationIssue]:
	if _validation_adapter == null or context == null:
		return []
	return _validation_adapter.adapt_issues(raw_issues, context.current_scene_root)


## Called when the user presses the Bake button in the dock.
##
## Applies the bake guard, checks the authoring context, runs the pre-bake
## validation gate, checks for existing artifacts, and starts the bake or
## waits for overwrite confirmation.
func _on_bake_requested() -> void:
	if _is_baking or _orchestrator == null or dock == null:
		return
	if context == null or not context.is_authoring or context.current_scene_path.is_empty():
		dock.set_bake_status("No authoring room to bake")
		return
	if not is_validation_safe_to_bake():
		dock.set_bake_status("Fix validation errors before baking")
		dock.set_validation_issues(_last_adapted_issues)
		return
	var existing: Array[String] = _orchestrator.check_existing_artifacts(context.current_scene_root)
	if not existing.is_empty():
		dock.show_overwrite_confirmation(existing)
		return
	_start_bake()


## Called when the user confirms the overwrite dialog.
func _on_bake_overwrite_confirmed() -> void:
	if _is_baking:
		return
	_start_bake()


## Start a bake: run the orchestrator and present the result.
##
## Sets `_is_baking` for the duration of the bake; always resets it on return.
func _start_bake() -> void:
	if context == null or dock == null or _orchestrator == null:
		return
	_is_baking = true
	dock.set_bake_enabled(false)
	dock.set_bake_status("Baking…")
	dock.hide_bake_artifacts()
	var result := _orchestrator.bake_current_room(context.current_scene_root, BakeReport.new())
	_is_baking = false
	dock.set_bake_enabled(true)
	_present_bake_result(result)


## Present bake results in the dock.
##
## On success: show artifacts and open-scene button.
## On failure: show the failure message; the issues stay in the validation panel.
##
## Bake-time issues from `result.report` are forwarded to the validation panel
## in every case, so the user can inspect warnings even when the bake succeeds.
func _present_bake_result(result: BakeResult) -> void:
	var all_issues: Array[BakeIssue] = _flatten_report_issues(result.report)
	dock.set_validation_issues(_adapt_issues(all_issues))

	if not result.success:
		dock.set_bake_status(result.message)
		return

	# `success` only means no FATAL issue stopped the pipeline; warnings and
	# errors still deserve a distinct status even though artifacts were saved.
	if result.report.is_has_issues():
		dock.set_bake_status("Bake completed with issues")
	else:
		dock.set_bake_status("Bake complete")
	if result.has_artifacts:
		dock.show_bake_artifacts(result.room_data_path, result.runtime_path)


## Called when the user presses "Open generated scene" in the dock.
##
## Loads the runtime scene and asks the editor to display it. Guards against a
## null editor interface for headless safety.
func _on_bake_scene_open_requested(runtime_path: String) -> void:
	if runtime_path.is_empty() or not ResourceLoader.exists(runtime_path):
		dock.set_bake_status("Could not load generated scene")
		return
	var scene := load(runtime_path) as PackedScene
	if scene == null:
		dock.set_bake_status("Could not load generated scene")
		return
	var ei := get_editor_interface()
	if ei != null:
		ei.edit_resource(scene)
