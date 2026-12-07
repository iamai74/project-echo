## Plugin-side orchestrator for the Core Bake Pipeline.
##
## Owns a single bake operation: builds a `RoomBakeContext` from the currently
## edited authoring room, runs the configured `BakePipeline`, computes the
## expected artifact paths from the room's scene file path, and returns a
## `BakeResult`. No editor API calls beyond storing the optional
## `EditorInterface` (open-scene is a later task). Headless-testable.
##
## A host may pass a full custom step list via `custom_steps` (a `BakePipeline`
## built from it is used instead of the default), pass an already configured
## `pipeline`, or use `BakeStepRegistry` (S3-4/S3-5) to extend the default. When
## both `custom_steps` and `pipeline` are given, `custom_steps` wins with a
## warning.
@tool
class_name EditorBakeOrchestrator
extends RefCounted


const ROOMS_SUFFIX := "scenes/rooms"


var is_baking: bool = false

var _editor_interface: EditorInterface = null
var _pipeline: BakePipeline


func _init(
		editor_interface: EditorInterface = null,
		pipeline: BakePipeline = null,
		custom_steps: Array[BakeStep] = []
) -> void:
	_editor_interface = editor_interface
	if not custom_steps.is_empty():
		if pipeline != null:
			push_warning(
				"EditorBakeOrchestrator: both a pipeline and custom_steps were provided; "
				+ "custom_steps wins"
			)
		_pipeline = BakePipeline.new(custom_steps)
	elif pipeline != null:
		_pipeline = pipeline
	else:
		_pipeline = BakePipeline.new()


## Build the context, run the configured pipeline, and return the outcome.
##
## Sets `is_baking` for the duration of the run; always resets it on return.
func bake_current_room(room: Node, report: BakeReport) -> BakeResult:
	if is_baking:
		return BakeResult.new(false, report, "", "", "Bake already in progress")
	if room == null:
		return BakeResult.new(false, report, "", "", "No room to bake")

	# Resolve the paths before running. `SaveRoomDataStep` derives its output
	# names from the room's scene file path, so an unsaved room would save the
	# artifacts as `_room_data.tres` / `_runtime.tscn` in the production root.
	# Failing here keeps the pipeline from writing anything for such a room.
	var paths := get_expected_output_paths(room)
	if paths["room_data"].is_empty():
		return BakeResult.new(false, report, "", "", "Cannot determine output paths for an unsaved room")

	is_baking = true

	var context := RoomBakeContext.new()
	context.room = room
	context.report = report

	_pipeline.run(context)

	# The pipeline packs the runtime room into the saved scene; the in-memory
	# node is an intermediate artifact and must not outlive the bake.
	if context.runtime_room != null and is_instance_valid(context.runtime_room):
		context.runtime_room.free()

	var success := !report.is_has_fatal()
	var message := "Bake complete" if success else "Bake failed"
	var result := BakeResult.new(success, report, paths["room_data"], paths["runtime"], message)

	is_baking = false
	return result


## Compute the expected artifact paths without running the pipeline.
## Returns `{"room_data": path, "runtime": path}`; both empty when the room
## has no scene file path.
func get_expected_output_paths(room: Node) -> Dictionary:
	if room == null or room.scene_file_path.is_empty():
		return {"room_data": "", "runtime": ""}

	var basename := room.scene_file_path.get_file().get_basename()
	var dir := "res://%s/%s" % [ROOMS_SUFFIX, basename]
	return {
		"room_data": "%s/%s_room_data.tres" % [dir, basename],
		"runtime": "%s/%s_runtime.tscn" % [dir, basename],
	}


## List of expected artifact paths that already exist on disk.
func check_existing_artifacts(room: Node) -> Array[String]:
	var existing: Array[String] = []
	var paths := get_expected_output_paths(room)
	for key in ["room_data", "runtime"]:
		var path: String = paths[key]
		if not path.is_empty() and FileAccess.file_exists(path):
			existing.append(path)
	return existing
