## BakeResult unit tests.
##
## The class is a plain `RefCounted` with no editor-only dependencies, so it
## can be instantiated and tested in headless mode. These tests verify field
## copying and the derived `has_artifacts` flag.
extends GdUnitTestSuite


# --- Field copying ---

## `_init` copies success, report, paths and message.
func test_init_copies_fields() -> void:
	var report: BakeReport = BakeReport.new()
	var result := BakeResult.new(
		true, report, "res://scenes/rooms/test_room_data.tres",
		"res://scenes/rooms/test_runtime.tscn", "Bake complete"
	)

	assert_bool(result.success).is_equal(true)
	assert_object(result.report).is_equal(report)
	assert_str(result.room_data_path).is_equal("res://scenes/rooms/test_room_data.tres")
	assert_str(result.runtime_path).is_equal("res://scenes/rooms/test_runtime.tscn")
	assert_str(result.message).is_equal("Bake complete")


## `_init` stores success=false.
func test_init_copies_failure_fields() -> void:
	var report: BakeReport = BakeReport.new()
	var result: BakeResult = BakeResult.new(false, report, "", "", "Bake failed")

	assert_bool(result.success).is_equal(false)
	assert_str(result.message).is_equal("Bake failed")


# --- has_artifacts derivation ---

## `has_artifacts` is true when both paths are non-empty.
func test_has_artifacts_true_when_both_paths_non_empty() -> void:
	var result: BakeResult = BakeResult.new(true, BakeReport.new(), "res://a.tres", "res://b.tscn", "")

	assert_bool(result.has_artifacts).is_equal(true)


## `has_artifacts` is false when either path is empty.
func test_has_artifacts_false_when_either_path_empty() -> void:
	var only_room_data: BakeResult = BakeResult.new(true, BakeReport.new(), "res://a.tres", "", "")
	var only_runtime: BakeResult = BakeResult.new(true, BakeReport.new(), "", "res://b.tscn", "")
	var neither: BakeResult = BakeResult.new(true, BakeReport.new(), "", "", "")

	assert_bool(only_room_data.has_artifacts).is_equal(false)
	assert_bool(only_runtime.has_artifacts).is_equal(false)
	assert_bool(neither.has_artifacts).is_equal(false)
