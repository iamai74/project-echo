## EditorBakeOrchestrator unit tests.
##
## The orchestrator builds a RoomBakeContext, runs the default BakePipeline and
## returns a BakeResult. These tests use the shared fixture scene (loaded from
## res://test/fixtures/test_room_scene.tscn, so scene_file_path is set) and a
## plain Node2D (no scene_file_path) for the unsaved-room path. Artifacts
## produced by the bake are cleaned up after each test.
extends GdUnitTestSuite


const FIXTURE_SCENE := "res://test/fixtures/test_room_scene.tscn"
const ARTIFACT_DIR := "res://scenes/rooms/test_room_scene"


func before_test() -> void:
	_remove_dir(ARTIFACT_DIR)


func after_test() -> void:
	_remove_dir(ARTIFACT_DIR)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if entry != "." and entry != "..":
				var entry_path := path.path_join(entry)
				if dir.current_is_dir():
					_remove_dir(entry_path)
				else:
					DirAccess.remove_absolute(entry_path)
			entry = dir.get_next()
		dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _make_room() -> Node:
	return auto_free(load(FIXTURE_SCENE).instantiate())


# --- Construction ---

func test_instantiates_as_ref_counted() -> void:
	var orchestrator = EditorBakeOrchestrator.new()

	assert_object(orchestrator).is_instanceof(RefCounted)
	assert_bool(orchestrator.is_baking).is_false()


# --- get_expected_output_paths ---

func test_get_expected_output_paths_matches_convention() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()

	var paths := orchestrator.get_expected_output_paths(room)

	assert_str(paths["room_data"]).is_equal("res://scenes/rooms/test_room_scene/test_room_scene_room_data.tres")
	assert_str(paths["runtime"]).is_equal("res://scenes/rooms/test_room_scene/test_room_scene_runtime.tscn")


func test_get_expected_output_paths_empty_for_unsaved_room() -> void:
	var room: Node2D = auto_free(Node2D.new())
	var orchestrator = EditorBakeOrchestrator.new()

	var paths := orchestrator.get_expected_output_paths(room)

	assert_str(paths["room_data"]).is_empty()
	assert_str(paths["runtime"]).is_empty()


# --- check_existing_artifacts ---

func test_check_existing_artifacts_empty_when_nothing_saved() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()

	assert_array(orchestrator.check_existing_artifacts(room)).is_empty()


func test_check_existing_artifacts_detects_existing_files() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()
	var paths := orchestrator.get_expected_output_paths(room)

	DirAccess.make_dir_recursive_absolute(ARTIFACT_DIR)
	var file := FileAccess.open(paths["room_data"], FileAccess.WRITE)
	file.store_string("test")
	file.close()

	var existing := orchestrator.check_existing_artifacts(room)

	assert_array(existing).contains([paths["room_data"]])
	assert_array(existing).not_contains([paths["runtime"]])


# --- bake_current_room ---

func test_bake_current_room_success_on_fixture_room() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()
	var report := BakeReport.new()

	var result := orchestrator.bake_current_room(room, report)

	assert_bool(result.success).is_true()
	assert_str(result.message).is_equal("Bake complete")
	assert_str(result.room_data_path).is_equal("res://scenes/rooms/test_room_scene/test_room_scene_room_data.tres")
	assert_str(result.runtime_path).is_equal("res://scenes/rooms/test_room_scene/test_room_scene_runtime.tscn")
	assert_object(result.report).is_equal(report)
	assert_bool(orchestrator.is_baking).is_false()


## The default pipeline runs with the room/report context and writes both artifacts.
func test_bake_current_room_writes_expected_artifacts() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()
	var report := BakeReport.new()

	var result := orchestrator.bake_current_room(room, report)

	assert_bool(FileAccess.file_exists(result.room_data_path)).is_true()
	assert_bool(FileAccess.file_exists(result.runtime_path)).is_true()
	assert_bool(report.is_has_fatal()).is_false()


func test_bake_current_room_success_derived_from_fatal_report() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()
	var report := BakeReport.new()
	report.add_error(BakeIssue.new(
		BakeIssue.IssueType.BAKE_FAILED,
		BakeIssue.Severity.FATAL,
		"Injected fatal",
		Vector2i.ZERO
	))

	var result := orchestrator.bake_current_room(room, report)

	assert_bool(result.success).is_false()
	assert_str(result.message).is_equal("Bake failed")
	assert_bool(orchestrator.is_baking).is_false()


func test_bake_current_room_fails_when_unsaved_room() -> void:
	var room: Node2D = auto_free(Node2D.new())
	var orchestrator = EditorBakeOrchestrator.new()
	var report := BakeReport.new()

	var result := orchestrator.bake_current_room(room, report)

	assert_bool(result.success).is_false()
	assert_str(result.message).is_equal("Cannot determine output paths for an unsaved room")
	assert_str(result.room_data_path).is_empty()
	assert_str(result.runtime_path).is_empty()
	assert_bool(orchestrator.is_baking).is_false()


## An unsaved room is rejected before the pipeline runs, so no artifact with an
## empty basename is written into the production output root.
func test_bake_current_room_unsaved_writes_no_artifacts() -> void:
	var room: Node2D = auto_free(Node2D.new())
	var orchestrator = EditorBakeOrchestrator.new()

	orchestrator.bake_current_room(room, BakeReport.new())

	assert_bool(FileAccess.file_exists("res://scenes/rooms/_room_data.tres")).is_false()
	assert_bool(FileAccess.file_exists("res://scenes/rooms/_runtime.tscn")).is_false()


func test_bake_current_room_fails_when_room_is_null() -> void:
	var orchestrator = EditorBakeOrchestrator.new()
	var report := BakeReport.new()

	var result := orchestrator.bake_current_room(null, report)

	assert_bool(result.success).is_false()
	assert_str(result.message).is_equal("No room to bake")
	assert_str(result.room_data_path).is_empty()
	assert_str(result.runtime_path).is_empty()
	assert_bool(orchestrator.is_baking).is_false()


func test_bake_current_room_rejects_when_already_baking() -> void:
	var room := _make_room()
	var orchestrator = EditorBakeOrchestrator.new()
	orchestrator.is_baking = true

	var result := orchestrator.bake_current_room(room, BakeReport.new())

	assert_bool(result.success).is_false()
	assert_str(result.message).is_equal("Bake already in progress")
	# The guard does not reset an externally-set flag.
	assert_bool(orchestrator.is_baking).is_true()


# --- Injected pipeline ---

func test_orchestrator_uses_injected_pipeline() -> void:
	var room := _make_room()
	var custom_pipeline := BakePipeline.new([BakeStep.new()])
	var orchestrator = EditorBakeOrchestrator.new(null, custom_pipeline)
	var report := BakeReport.new()

	var result := orchestrator.bake_current_room(room, report)

	assert_bool(result.success).is_true()
	# The injected pipeline has no real steps, so no artifacts are written.
	assert_bool(FileAccess.file_exists(result.room_data_path)).is_false()
	assert_bool(FileAccess.file_exists(result.runtime_path)).is_false()


func test_orchestrator_default_pipeline_is_used_when_none_provided() -> void:
	var orchestrator = EditorBakeOrchestrator.new()

	assert_object(orchestrator._pipeline).is_instanceof(BakePipeline)


# --- Custom steps injection ---

func test_orchestrator_uses_custom_steps() -> void:
	var custom_step := BakeStep.new()
	var orchestrator = EditorBakeOrchestrator.new(null, null, [custom_step])

	assert_object(orchestrator._pipeline).is_instanceof(BakePipeline)
	assert_int(orchestrator._pipeline._steps.size()).is_equal(1)
	assert_bool(orchestrator._pipeline._steps[0] == custom_step).is_true()


func test_orchestrator_custom_steps_override_injected_pipeline() -> void:
	var custom_step := BakeStep.new()
	var injected_pipeline := BakePipeline.new([BakeStep.new()])
	var orchestrator = EditorBakeOrchestrator.new(null, injected_pipeline, [custom_step])

	assert_object(orchestrator._pipeline._steps[0]).is_equal(custom_step)


func test_orchestrator_warns_when_pipeline_and_custom_steps_are_both_given() -> void:
	var custom_step := BakeStep.new()
	var injected_pipeline := BakePipeline.new([BakeStep.new()])
	var build := func() -> void:
		EditorBakeOrchestrator.new(null, injected_pipeline, [custom_step])

	await assert_error(build).is_push_warning(
		(
			"EditorBakeOrchestrator: both a pipeline and custom_steps were provided; "
			+ "custom_steps wins"
		)
	)


func test_orchestrator_default_pipeline_when_custom_steps_empty() -> void:
	var orchestrator = EditorBakeOrchestrator.new(null, null, [])

	assert_object(orchestrator._pipeline).is_instanceof(BakePipeline)
	assert_int(orchestrator._pipeline._steps.size()).is_greater(0)
