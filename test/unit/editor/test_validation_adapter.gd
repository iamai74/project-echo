# gdlint:ignore=max-public-methods
## ValidationAdapter unit tests.
##
## Verifies that `adapt_issues` converts each `BakeIssue` into a `ValidationIssue`
## with correct target resolution, that cell-level issues and unmatched positions
## remain non-navigable, and that null or dead nodes are handled safely.
extends GdUnitTestSuite


var _adapter: ValidationAdapter = null


func before_test() -> void:
	_adapter = ValidationAdapter.new()


# --- Empty input ---

## Empty issues array returns empty result.
func test_empty_issues_returns_empty() -> void:
	var root = auto_free(Node2D.new())
	var result: Array[ValidationIssue] = _adapter.adapt_issues([], root)

	assert_int(result.size()).is_equal(0)


# --- Null scene root ---

## Null scene root returns empty array without error.
func test_null_scene_root_returns_empty() -> void:
	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.WARNING,
			"some message",
			Vector2i(0, 0)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, null)

	assert_int(result.size()).is_equal(0)


# --- Null issue handling ---

## A null issue in the array is skipped and the remaining issues are adapted.
func test_null_issue_in_array_is_skipped() -> void:
	var root = auto_free(Node2D.new())

	var issues: Array[BakeIssue] = [
		null,
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		),
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	assert_str(result[0].message).is_equal("BRUSH PLATFORM is not grid aligned at (1, 2)")
	assert_bool(result[0].is_navigable).is_false()


# --- Multiple issues ---

## Each input issue produces exactly one output ValidationIssue.
func test_multiple_issues_produce_matching_count() -> void:
	var root = auto_free(Node2D.new())

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not a valid brush",
			Vector2i(1, 2)
		),
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"Overlap cells of types PLATFORM and WALL",
			Vector2i(3, 4)
		),
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(2)


# --- Brush target resolution ---

## A BRUSH-prefixed issue matching a PlatformBrush grid position resolves to it.
func test_brush_issue_resolves_to_platform_brush() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 64.0)  # grid (1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_equal(brush)
	assert_bool(v.is_navigable).is_true()
	assert_bool(v.target_description.is_empty()).is_false()
	assert_bool(v.target_description.find("(1, 2)") >= 0).is_true()


## A MARKER-prefixed issue resolves to a MarkerBrush at matching position.
func test_marker_issue_resolves_to_marker_brush() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(MarkerBrush.new())
	brush.position = Vector2(64.0, 32.0)  # grid (2, 1)
	brush.content_id = &"slime"
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.SEMANTIC_CONFLICT,
			BakeIssue.Severity.ERROR,
			"MARKER has duplicate type and position",
			Vector2i(2, 1)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_equal(brush)
	assert_bool(v.is_navigable).is_true()


## A CONNECTION-prefixed issue resolves to a ConnectionPointBrush.
func test_connection_issue_resolves_to_connection_brush() -> void:
	var root = auto_free(Node2D.new())
	var brush: ConnectionPointBrush = auto_free(ConnectionPointBrush.new())
	brush.position = Vector2(0.0, 0.0)  # grid (0, 0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(2, 1)
	brush.connection_id = &"exit"
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.SEMANTIC_CONFLICT,
			BakeIssue.Severity.ERROR,
			"CONNECTION has a duplicate id",
			Vector2i(0, 0)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_equal(brush)
	assert_bool(v.is_navigable).is_true()


## A brush that is inside the scene tree gets its node path recorded on the
## ValidationIssue; a brush outside the tree leaves the path empty.
func test_brush_in_tree_records_target_path() -> void:
	var root = auto_free(Node2D.new())
	add_child(root)
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 64.0)  # grid (1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_equal(brush)
	assert_bool(v.is_navigable).is_true()
	assert_bool(v.target_path == brush.get_path()).is_true()


## A brush outside the scene tree resolves with an empty target path.
func test_brush_outside_tree_leaves_target_path_empty() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 64.0)  # grid (1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_equal(brush)
	assert_bool(v.is_navigable).is_true()
	assert_bool(v.target_path.is_empty()).is_true()


# --- Cell-level issues ---

## A PLATFORM cell issue never resolves to a target even when a brush exists
## at that position.
func test_platform_cell_issue_has_no_target() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"PLATFORM cell is duplicated",
			Vector2i(1, 1)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_null()
	assert_bool(v.is_navigable).is_false()


## Duplicate-cell issues are cell-level under both the current "Dublicate"
## spelling and the corrected "Duplicate" spelling.
func test_duplicate_cell_prefix_has_no_target() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"Dublicate cell type PLATFORM",
			Vector2i(1, 1)
		),
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"Duplicate cell type PLATFORM",
			Vector2i(1, 1)
		),
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(2)
	for issue in result:
		assert_object(issue.target_node).is_null()
		assert_bool(issue.is_navigable).is_false()


## An OVERLAP cell issue has no navigable target.
func test_overlap_cell_issue_has_no_target() -> void:
	var root = auto_free(Node2D.new())

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"Overlap cells of types PLATFORM and WALL",
			Vector2i(5, 5)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_null()
	assert_bool(v.is_navigable).is_false()


# --- Unmatched issue ---

## A MARKER issue on a cell that only holds another brush type stays
## non-navigable instead of selecting the unrelated brush.
func test_marker_issue_does_not_fall_back_to_other_brush() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.SEMANTIC_CONFLICT,
			BakeIssue.Severity.ERROR,
			"MARKER Enemy at (1, 1) has empty content_id",
			Vector2i(1, 1)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	assert_object(result[0].target_node).is_null()
	assert_bool(result[0].is_navigable).is_false()


## An issue whose position does not match any brush gets null target.
func test_unmatched_position_has_null_target() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not a valid brush",
			Vector2i(9, 9)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	var v: ValidationIssue = result[0]
	assert_object(v.target_node).is_null()
	assert_bool(v.is_navigable).is_false()


# --- Dead node handling ---

## If a brush is freed between two calls, the second call produces a
## non-navigable ValidationIssue for that position instead of resolving it.
func test_dead_brush_dropped_on_readapt() -> void:
	var root = auto_free(Node2D.new())
	var brush: SemanticBrush = PlatformBrush.new()
	brush.position = Vector2(32.0, 64.0)  # grid (1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		)
	]

	var first: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)
	assert_int(first.size()).is_equal(1)
	assert_bool(first[0].is_navigable).is_true()

	brush.queue_free()
	await get_tree().process_frame

	var second: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)
	assert_int(second.size()).is_equal(1)
	assert_object(second[0].target_node).is_null()
	assert_bool(second[0].is_navigable).is_false()


# --- Private helpers ---

## _collect_brushes returns an empty array for a null node.
func test_collect_brushes_null_node_returns_empty() -> void:
	assert_int(_adapter._collect_brushes(null).size()).is_equal(0)


## _find_brush skips null brushes in the candidate list and returns the
## matching brush.
func test_find_brush_skips_null_brushes() -> void:
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)

	var issue = BakeIssue.new(
		BakeIssue.IssueType.BRUSH_INVALID,
		BakeIssue.Severity.ERROR,
		"BRUSH PLATFORM is not grid aligned at (1, 1)",
		Vector2i(1, 1)
	)

	var found: SemanticBrush = _adapter._find_brush(issue, [null, brush])
	assert_object(found).is_equal(brush)


## _message_prefix returns an empty string for empty and whitespace messages.
func test_message_prefix_empty_and_whitespace() -> void:
	assert_str(_adapter._message_prefix("")).is_empty()
	assert_str(_adapter._message_prefix("   ")).is_empty()
	assert_str(_adapter._message_prefix("\t\n")).is_empty()


## _message_prefix returns the uppercased first word of the message.
func test_message_prefix_first_word_uppercased() -> void:
	assert_str(_adapter._message_prefix("BRUSH PLATFORM is not aligned")).is_equal("BRUSH")
	assert_str(_adapter._message_prefix("  marker has a bad id  ")).is_equal("MARKER")


## _is_cell_level_prefix recognizes every cell-level prefix.
func test_is_cell_level_prefix_for_each_cell_level_prefix() -> void:
	for prefix in ["PLATFORM", "WALL", "BACKGROUND", "OVERLAP", "DUPLICATE", "DUBLICATE"]:
		assert_bool(_adapter._is_cell_level_prefix(prefix)).is_true()


## _is_cell_level_prefix returns false for brush-level prefixes.
func test_is_cell_level_prefix_false_for_brush_prefixes() -> void:
	for prefix in ["MARKER", "CONNECTION", "BRUSH", "UNKNOWN", ""]:
		assert_bool(_adapter._is_cell_level_prefix(prefix)).is_false()


## _brush_type_for_prefix returns UNKNOWN for unrecognized prefixes.
func test_brush_type_for_prefix_unknown() -> void:
	assert_int(_adapter._brush_type_for_prefix("SOMETHING", "SOMETHING at (1, 1)")).is_equal(SemanticBrush.BrushType.UNKNOWN)


## _brush_type_for_prefix returns UNKNOWN for a BRUSH prefix without a type word.
func test_brush_type_for_prefix_brush_without_type_word() -> void:
	assert_int(_adapter._brush_type_for_prefix("BRUSH", "BRUSH")).is_equal(SemanticBrush.BrushType.UNKNOWN)


## An issue whose message names no known brush type resolves to the first
## candidate on the cell instead of staying non-navigable.
func test_unknown_prefix_resolves_to_candidate() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 32.0)  # grid (1, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"SOMETHING unexpected at (1, 1)",
			Vector2i(1, 1)
		)
	]

	var result: Array[ValidationIssue] = _adapter.adapt_issues(issues, root)

	assert_int(result.size()).is_equal(1)
	assert_object(result[0].target_node).is_equal(brush)
	assert_bool(result[0].is_navigable).is_true()


# --- Severity helpers ---

## severity_color returns RED for FATAL and ERROR.
func test_severity_color_red_for_fatal() -> void:
	assert_object(_adapter.severity_color(BakeIssue.Severity.FATAL)).is_equal(Color.RED)


func test_severity_color_red_for_error() -> void:
	assert_object(_adapter.severity_color(BakeIssue.Severity.ERROR)).is_equal(Color.RED)


## severity_color returns ORANGE for WARNING.
func test_severity_color_orange_for_warning() -> void:
	assert_object(_adapter.severity_color(BakeIssue.Severity.WARNING)).is_equal(Color.ORANGE)


## severity_label returns the correct human-readable label.
func test_severity_label_fatal() -> void:
	assert_str(_adapter.severity_label(BakeIssue.Severity.FATAL)).is_equal("Fatal")


func test_severity_label_error() -> void:
	assert_str(_adapter.severity_label(BakeIssue.Severity.ERROR)).is_equal("Error")


func test_severity_label_warning() -> void:
	assert_str(_adapter.severity_label(BakeIssue.Severity.WARNING)).is_equal("Warning")


## is_safe_to_bake is false when fatal issues are present.
func test_is_safe_to_bake_false_on_fatal() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BAKE_FAILED,
				BakeIssue.Severity.FATAL,
				"Bake failed irrecoverably",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.is_safe_to_bake(issues)).is_false()


## is_safe_to_bake is true when only warnings are present.
func test_is_safe_to_bake_true_on_warnings() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.UNKNOWN,
				BakeIssue.Severity.WARNING,
				"Some minor concern",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.is_safe_to_bake(issues)).is_true()


## is_safe_to_bake is true for an empty issues array.
func test_is_safe_to_bake_true_on_empty() -> void:
	assert_bool(_adapter.is_safe_to_bake([])).is_true()


## is_safe_to_bake is false when errors are present: the author-facing gate
## treats errors as unsafe even though the bake pipeline only stops on fatal.
func test_is_safe_to_bake_false_on_error() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Brush error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.is_safe_to_bake(issues)).is_false()


## has_fatal returns true when any issue is FATAL.
func test_has_fatal_returns_true() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BAKE_FAILED,
				BakeIssue.Severity.FATAL,
				"Fatal error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_fatal(issues)).is_true()


## has_fatal returns false when no issue is FATAL.
func test_has_fatal_returns_false_on_errors() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Brush error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_fatal(issues)).is_false()


## has_errors returns true when any issue is ERROR or FATAL.
func test_has_errors_returns_true_on_error() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Brush error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_errors(issues)).is_true()


func test_has_errors_returns_true_on_fatal() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BAKE_FAILED,
				BakeIssue.Severity.FATAL,
				"Fatal error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_errors(issues)).is_true()


## has_errors returns false when only warnings are present.
func test_has_errors_returns_false_on_warnings() -> void:
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.UNKNOWN,
				BakeIssue.Severity.WARNING,
				"Minor warning",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_errors(issues)).is_false()


## severity_color returns GRAY for severities outside the known set.
func test_severity_color_gray_for_unknown_severity() -> void:
	assert_object(_adapter.severity_color(3)).is_equal(Color.GRAY)


## severity_label returns Info for severities outside the known set.
func test_severity_label_info_for_unknown_severity() -> void:
	assert_str(_adapter.severity_label(3)).is_equal("Info")


## has_fatal skips null issues in the array.
func test_has_fatal_skips_null_issues() -> void:
	assert_bool(_adapter.has_fatal([null])).is_false()


## has_errors skips null issues in the array.
func test_has_errors_skips_null_issues() -> void:
	assert_bool(_adapter.has_errors([null])).is_false()


## has_errors skips null issues and still detects real errors.
func test_has_errors_skips_null_and_finds_errors() -> void:
	var issues: Array[ValidationIssue] = [
		null,
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Brush error",
				Vector2i(0, 0)
			)
		)
	]

	assert_bool(_adapter.has_errors(issues)).is_true()


## is_safe_to_bake ignores null issues in the array.
func test_is_safe_to_bake_ignores_null_issues() -> void:
	assert_bool(_adapter.is_safe_to_bake([null])).is_true()
