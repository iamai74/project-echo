## ThemeAssetsLoadStep unit tests.
## Covers: step metadata, slice name parsing, tile type matching,
## variant extraction, category extraction, and error paths.
extends GdUnitTestSuite


const ASSET_THEMES_DIR := "res://assets/sprites/themes/"
const FIXTURES_DIR := "res://test/fixtures/theme_assets/"


var step: ThemeAssetsLoadStep
var _staged_themes: Array[String] = []


func before_test() -> void:
	step = ThemeAssetsLoadStep.new()


func after_test() -> void:
	for theme_name in _staged_themes:
		_remove_dir(ASSET_THEMES_DIR + theme_name)
	_staged_themes.clear()


# --- Step metadata ---

func test_get_id_returns_theme_assets_load() -> void:
	assert_str(step.get_id()).is_equal(&"theme_assets_load")


func test_get_display_name_returns_string() -> void:
	assert_str(step.get_display_name()).is_not_empty()


# --- _parse_slice_name: table-driven parameterized tests ---

func test_parse_slice_name(
	initial_slice_name: String,
	expected_category: String,
	expected_tile_type: String,
	expected_variant: String,
	_test_parameters := [
		["platform_single_0", "platform", "single", "0"],
		["walls_top_left_1", "walls", "top_left", "1"],
		["background_0", "background", "", "0"],
		["platform_full_2", "platform", "full", "2"],
		["platform_single_top_0", "platform", "single_top", "0"],
		["unknown_single_0", "", "", ""],
		["platform_unknowntype_0", "", "", ""],
		["platform_single", "", "", ""],
		["", "", "", ""]
	]
) -> void:
	var result = step._parse_slice_name(initial_slice_name)
	assert_str(result.get("category", "")).is_equal(expected_category)
	assert_str(result.get("tile_type", "")).is_equal(expected_tile_type)
	assert_str(result.get("variant", "")).is_equal(expected_variant)


# --- _extract_variant: table-driven parameterized tests ---

func test_extract_variant(
	initial_input: String,
	expected_variant: String,
	_test_parameters := [
		["platform_single_0", "0"],
		["walls_full_42", "42"],
		["no_number_here", ""],
		["", ""],
		["single_99", "99"]
	]
) -> void:
	var variant = step._extract_variant(initial_input)
	assert_str(variant).is_equal(expected_variant)


# --- _extract_category: table-driven parameterized tests ---

func test_extract_category(
	initial_input: String,
	expected_category: String,
	_test_parameters := [
		["platform_single", "platform"],
		["walls_top", "walls"],
		["background", "background"],
		["unknown_type", ""],
		["", ""]
	]
) -> void:
	var cat = step._extract_category(initial_input)
	assert_str(cat).is_equal(expected_category)


# --- _match_tile_type: table-driven parameterized tests ---

func test_match_tile_type(
	initial_input: String,
	expected_tile_type: String,
	_test_parameters := [
		["single", "single"],
		["full", "full"],
		["single_bottom", "single_bottom"],
		["unknown_tile", ""],
		["", ""],
		["single_top", "single_top"]
	]
) -> void:
	var matched = step._match_tile_type(initial_input)
	assert_str(matched).is_equal(expected_tile_type)


# --- Error paths ---

func test_run_file_not_found_produces_fatal_issue() -> void:
	var context = ThemeBuildContext.new()
	context.theme_name = "nonexistent_theme_xyz"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_true()


func test_run_missing_file_issue_type_is_file_not_found() -> void:
	var context = ThemeBuildContext.new()
	context.theme_name = "nonexistent_theme_xyz"
	context.report = ThemeBuildReport.new()

	step.run(context)

	var all_issues = context.report.get_all_issues()
	assert_bool(all_issues.has(ThemeBuildIssue.IssueType.FILE_NOT_FOUND)).is_true()


# --- run(): asset-load branches (missing asset pack, missing tile assets,
# fallback tile ID handling, and error/warning branches) ---
#
# The step reads a fixed res://assets/sprites/themes/<theme>/<theme>.json path,
# so each case stages the fixture JSON into that location, runs the step, and
# after_test() removes the staged directory to keep the working tree clean.

func test_run_invalid_json_reports_fatal_parse_error() -> void:
	_stage_fixture("test_fixture_invalid_json", "invalid_json.json")
	var context = ThemeBuildContext.new()
	context.theme_name = "test_fixture_invalid_json"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_true()
	assert_bool(context.report.get_all_issues().has(ThemeBuildIssue.IssueType.JSON_PARSE_ERROR)).is_true()
	assert_bool(context.theme_tile_assets == null).is_true()


func test_run_missing_meta_reports_fatal_invalid_structure() -> void:
	_stage_fixture("test_fixture_no_meta", "no_meta.json")
	var context = ThemeBuildContext.new()
	context.theme_name = "test_fixture_no_meta"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_true()
	assert_bool(context.report.get_all_issues().has(ThemeBuildIssue.IssueType.INVALID_JSON_STRUCTURE)).is_true()
	assert_bool(context.theme_tile_assets == null).is_true()


func test_run_null_json_reports_fatal_invalid_structure() -> void:
	_stage_fixture("test_fixture_null_json", "null_json.json")
	var context = ThemeBuildContext.new()
	context.theme_name = "test_fixture_null_json"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_true()
	assert_bool(context.report.get_all_issues().has(ThemeBuildIssue.IssueType.INVALID_JSON_STRUCTURE)).is_true()
	assert_bool(context.theme_tile_assets == null).is_true()


func test_run_invalid_slice_name_reports_warning() -> void:
	_stage_fixture("test_fixture_bad_slice", "bad_slice.json")
	var context = ThemeBuildContext.new()
	context.theme_name = "test_fixture_bad_slice"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_false()
	assert_bool(context.report.get_all_issues().has(ThemeBuildIssue.IssueType.INVALID_SLICE_NAME)).is_true()
	assert_bool(context.theme_tile_assets != null).is_true()


func test_run_mixed_slices_still_builds_assets() -> void:
	_stage_fixture("test_fixture_bad_slice", "good_and_bad_slice.json")
	var context = ThemeBuildContext.new()
	context.theme_name = "test_fixture_bad_slice"
	context.report = ThemeBuildReport.new()

	step.run(context)

	assert_bool(context.report.has_fatal()).is_false()
	assert_bool(context.report.get_all_issues().has(ThemeBuildIssue.IssueType.INVALID_SLICE_NAME)).is_true()
	assert_bool(context.theme_tile_assets != null).is_true()
	assert_bool(context.theme_tile_assets.platforms.single.has("0")).is_true()


func _stage_fixture(theme_name: String, fixture_file: String) -> void:
	var theme_dir := ASSET_THEMES_DIR + theme_name
	DirAccess.make_dir_recursive_absolute(theme_dir)
	var src := FileAccess.open(FIXTURES_DIR + fixture_file, FileAccess.READ)
	var text := src.get_as_text()
	src.close()
	var dst := FileAccess.open(theme_dir + "/" + theme_name + ".json", FileAccess.WRITE)
	dst.store_string(text)
	dst.close()
	_staged_themes.append(theme_name)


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
