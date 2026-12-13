# gdlint:ignore=max-public-methods
## EditorValidation unit tests.
##
## Verifies that the validation wrapper correctly invokes the addon validator
## set (the same 7 validators `ValidateStep` uses) and returns the expected
## issues for different brush configurations.
extends GdUnitTestSuite


var _validation: EditorValidation = null


func before_test() -> void:
	ValidatorRegistry.init()
	_validation = EditorValidation.new()


func after_test() -> void:
	ValidatorRegistry.reset()


# --- No brushes ---

## A scene with no brushes returns an empty issues array.
func test_empty_scene_returns_no_issues() -> void:
	var root = auto_free(Node2D.new())

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


## A null root returns an empty issues array without error.
func test_null_root_returns_no_issues() -> void:
	var issues: Array[BakeIssue] = _validation.validate_scene(null)

	assert_int(issues.size()).is_equal(0)


# --- Default validator set ---

## The default validator set matches `ValidateStep`: same 7 validator classes
## in the same order.
func test_default_validators_match_validate_step() -> void:
	var editor_validators := EditorValidation.new().get_validators()
	var step_validators := ValidateStep.new().get_validators()

	assert_int(editor_validators.size()).is_equal(7)
	assert_int(step_validators.size()).is_equal(7)
	assert_object(editor_validators[0]).is_instanceof(DuplicateCellValidator)
	assert_object(editor_validators[1]).is_instanceof(SemanticOverlapValidator)
	assert_object(editor_validators[2]).is_instanceof(TopologyValidator)
	assert_object(editor_validators[3]).is_instanceof(SemanticCellValidator)
	assert_object(editor_validators[4]).is_instanceof(AuthoringBrushValidator)
	assert_object(editor_validators[5]).is_instanceof(MarkerPlacementValidator)
	assert_object(editor_validators[6]).is_instanceof(ConnectionPointValidator)


## The default set is also exposed through get_validators().
func test_get_validators_returns_default_set() -> void:
	var validators := EditorValidation.new().get_validators()

	assert_int(validators.size()).is_equal(7)


## A host validator registered in `ValidatorRegistry` is part of the default set
## and runs during pre-bake validation.
func test_registered_validator_is_included_and_runs() -> void:
	var stub: BakeValidator = mock(BakeValidator)
	ValidatorRegistry.get_registry().register("stub", stub)
	var validation := EditorValidation.new()

	var root = auto_free(_create_room())
	var brush = auto_free(_create_platform_brush())
	brush.position = Vector2(32.0, 32.0)
	root.add_child(brush)
	validation.validate_scene(root)

	assert_bool(validation.get_validators().has(stub)).is_true()
	verify(stub, 1).validate(any())


## Pre-bake validation runs the same built-in processors as `BakePipeline`, so a
## platform overlap is reported before baking, by the processor that emits it at
## bake time.
func test_platform_overlap_is_reported_from_bake_data() -> void:
	var root = auto_free(_create_room())
	var first = auto_free(_create_platform_brush())
	first.position = Vector2(32.0, 32.0)
	first.size = Vector2i(2, 1)
	root.add_child(first)
	var second = auto_free(_create_platform_brush())
	second.position = Vector2(64.0, 32.0)
	root.add_child(second)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("Platform brushes overlap") >= 0).is_true()


# --- Injected validators ---

## A non-empty validator array replaces the built-in set instead of extending
## it: a marker with no content_id is only reported by MarkerPlacementValidator,
## so injecting only AuthoringBrushValidator leaves it unreported.
func test_injected_validators_replace_builtin_set() -> void:
	var root = auto_free(_create_room())
	var marker = auto_free(_create_marker_brush())
	marker.position = Vector2(32.0, 32.0)
	root.add_child(marker)

	var validators: Array[BakeValidator] = [AuthoringBrushValidator.new()]
	var validation := EditorValidation.new(validators)
	var issues: Array[BakeIssue] = validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


## An injected validator still runs: a misaligned brush is reported by the
## injected AuthoringBrushValidator.
func test_injected_validator_runs() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(_create_platform_brush())
	brush.position = Vector2(10.0, 10.0)
	root.add_child(brush)

	var validators: Array[BakeValidator] = [AuthoringBrushValidator.new()]
	var validation := EditorValidation.new(validators)
	var issues: Array[BakeIssue] = validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_bool(issues[0].message.find("grid") >= 0).is_true()


# --- Valid brushes ---

## A grid-aligned PlatformBrush passes validation with no issues.
func test_grid_aligned_platform_brush_has_no_issues() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(_create_platform_brush())
	brush.position = Vector2(32.0, 32.0)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


## Multiple grid-aligned brushes of different types pass validation.
func test_multiple_valid_brushes_have_no_issues() -> void:
	var root = auto_free(Node2D.new())
	var platform = auto_free(_create_platform_brush())
	platform.position = Vector2(32.0, 32.0)
	root.add_child(platform)

	var wall = auto_free(_create_wall_brush())
	wall.position = Vector2(64.0, 0.0)
	root.add_child(wall)

	var background = auto_free(_create_background_brush())
	background.position = Vector2(0.0, 64.0)
	root.add_child(background)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


# --- Grid alignment errors ---

## An unaligned brush is reported as a grid-alignment error.
func test_unaligned_brush_reports_grid_alignment_error() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(_create_platform_brush())
	brush.position = Vector2(10.0, 10.0)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	var issue: BakeIssue = issues[0]
	assert_int(issue.severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issue.message.to_lower().find("grid") >= 0).is_true()


## Only the unaligned brush is reported, not the valid ones.
func test_only_unaligned_brush_is_reported() -> void:
	var root = auto_free(Node2D.new())
	var valid = auto_free(_create_platform_brush())
	valid.position = Vector2(32.0, 32.0)
	root.add_child(valid)

	var invalid = auto_free(_create_wall_brush())
	invalid.position = Vector2(15.0, 47.0)
	root.add_child(invalid)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)


# --- Marker placement validation ---

## A MarkerBrush with size 2x2 is reported once by MarkerPlacementValidator.
func test_marker_brush_wrong_size_reports_error() -> void:
	var root = auto_free(_create_room())
	var brush = auto_free(_create_marker_brush())
	brush.position = Vector2(32.0, 32.0)
	brush.size = Vector2i(2, 2)
	brush.content_id = &"slime"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("not 1x1") >= 0).is_true()


## A marker without a content_id is reported after placement.
func test_marker_without_content_id_reports_error() -> void:
	var root = auto_free(_create_room())
	var brush = auto_free(_create_marker_brush())
	brush.position = Vector2(32.0, 32.0)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_bool(issues[0].message.find("content_id") >= 0).is_true()


## A marker inside a wall cell is reported using the wall data the bake
## processor produces.
func test_marker_inside_wall_reports_error() -> void:
	var root = auto_free(_create_room())
	var wall = auto_free(_create_wall_brush())
	wall.position = Vector2(32.0, 32.0)
	root.add_child(wall)
	var marker = auto_free(_create_marker_brush())
	marker.position = Vector2(32.0, 32.0)
	marker.content_id = &"slime"
	root.add_child(marker)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_bool(issues[0].message.find("inside a wall") >= 0).is_true()


## Two markers of the same type on the same cell are reported.
func test_duplicate_marker_type_and_position_reports_error() -> void:
	var root = auto_free(_create_room())
	var first = auto_free(_create_marker_brush())
	first.position = Vector2(32.0, 32.0)
	first.content_id = &"slime"
	root.add_child(first)
	var second = auto_free(_create_marker_brush())
	second.position = Vector2(32.0, 32.0)
	second.content_id = &"bat"
	root.add_child(second)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_bool(issues[0].message.find("duplicate type and position") >= 0).is_true()


## A ConnectionPointBrush whose size contradicts its side is reported by the
## Core `ConnectionPointValidator`, not by a duplicated editor rule.
func test_connection_point_wrong_orientation_reports_error() -> void:
	var root = auto_free(Node2D.new())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(32.0, 32.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_greater_equal(1)
	var has_orientation_error: bool = false
	var has_generic_brush_error: bool = false
	for issue in issues:
		if issue.severity == BakeIssue.Severity.ERROR and "invalid orientation" in issue.message:
			has_orientation_error = true
		if issue.severity == BakeIssue.Severity.ERROR and "not a valid brush" in issue.message:
			has_generic_brush_error = true
	assert_bool(has_orientation_error).is_true()
	assert_bool(has_generic_brush_error).is_false()


## A correctly oriented ConnectionPointBrush passes validation.
func test_connection_point_valid_orientation_has_no_issues() -> void:
	var root = auto_free(_create_room())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(0.0, 0.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(2, 1)
	brush.connection_id = &"exit"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


# --- Connection point validation (Stage 7 regression) ---

## Stage 7 wires `ConnectionPointValidator` into `EditorValidation`. These
## cases confirm the Core connection rules surface through the editor wrapper.

## A ConnectionPointBrush past the room edge is reported as outside bounds.
func test_connection_point_outside_bounds_reports_error() -> void:
	var root = auto_free(_create_room())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	# Grid (0, 8) is one row past the 8x8 room bounds.
	brush.position = Vector2(0.0, 256.0)
	brush.side = ConnectionSide.Value.BOTTOM
	brush.size = Vector2i(2, 1)
	brush.connection_id = &"escape"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("outside logical room bounds") >= 0).is_true()


## Two connection points sharing an id are reported as a duplicate id.
func test_connection_point_duplicate_id_reports_error() -> void:
	var root = auto_free(_create_room())
	var first: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	first.position = Vector2(0.0, 0.0)
	first.side = ConnectionSide.Value.TOP
	first.size = Vector2i(2, 1)
	first.connection_id = &"shared"
	root.add_child(first)
	var second: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	second.position = Vector2(64.0, 0.0)
	second.side = ConnectionSide.Value.TOP
	second.size = Vector2i(2, 1)
	second.connection_id = &"shared"
	root.add_child(second)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("duplicate id") >= 0).is_true()


## A connection point whose size contradicts its side reports exactly the
## orientation error, without the generic brush or bounds noise.
func test_connection_point_wrong_orientation_reports_single_error() -> void:
	var root = auto_free(_create_room())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(0.0, 0.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(2, 2)
	brush.connection_id = &"exit"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("invalid orientation") >= 0).is_true()
	assert_bool(issues[0].message.find("not a valid brush") >= 0).is_false()


## Two overlapping connection points are reported as a pairwise overlap.
func test_connection_point_overlap_reports_error() -> void:
	var root = auto_free(_create_room())
	var first: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	first.position = Vector2(0.0, 0.0)
	first.side = ConnectionSide.Value.TOP
	first.size = Vector2i(3, 1)
	first.connection_id = &"top_a"
	root.add_child(first)
	var second: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	second.position = Vector2(32.0, 0.0)
	second.side = ConnectionSide.Value.TOP
	second.size = Vector2i(2, 1)
	second.connection_id = &"top_b"
	root.add_child(second)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("overlaps connection") >= 0).is_true()


## A grid-misaligned connection point is reported exactly once, by
## `AuthoringBrushValidator`; `EditorValidation` must not add a second
## grid-alignment report for the same brush.
func test_unaligned_connection_point_reports_single_grid_error() -> void:
	var root = auto_free(_create_room())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(10.0, 10.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(1, 1)
	brush.connection_id = &"off_grid"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issues[0].message.find("grid") >= 0).is_true()


# --- UNKNOWN brush type warnings ---

## A base SemanticBrush (which returns UNKNOWN type) is reported as a warning.
func test_base_semantic_brush_reports_unknown_type_warning() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(32.0, 32.0)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_greater_equal(1)
	var has_warning: bool = false
	for issue in issues:
		if issue.severity == BakeIssue.Severity.WARNING:
			has_warning = true
			break
	assert_bool(has_warning).is_true()


## Disabled brushes are skipped by the validator.
func test_disabled_brush_is_skipped() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(_create_platform_brush())
	brush.position = Vector2(10.0, 10.0)
	brush.enabled = false
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	# Disabled brushes are skipped, so even an unaligned one passes.
	assert_int(issues.size()).is_equal(0)


## A brush that is both unaligned and UNKNOWN type can produce multiple issues.
func test_unaligned_base_brush_reports_issues() -> void:
	var root = auto_free(Node2D.new())
	var brush = auto_free(SemanticBrush.new())
	brush.position = Vector2(10.0, 10.0)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	# UNKNOWN type returns early from _check_brush, so only the warning is
	# reported (grid alignment is not checked for UNKNOWN).
	assert_int(issues.size()).is_equal(1)
	assert_int(issues[0].severity).is_equal(BakeIssue.Severity.WARNING)


# --- Invalid custom brush reporting ---

## A grid-aligned custom brush whose `is_valid_brush()` fails is reported by
## `EditorValidation` as a `BRUSH_INVALID` error. No built-in validator owns
## this rule (grid alignment, marker size and connection orientation are each
## reported elsewhere), so only the final `_report_invalid_brushes` pass emits
## it.
func test_invalid_custom_brush_reports_brush_invalid_error() -> void:
	var root = auto_free(_create_room())
	var brush = auto_free(MockInvalidCustomBrush.new())
	brush.position = Vector2(32.0, 32.0)
	brush.custom_type_id = "my.trap"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	var issue: BakeIssue = issues[0]
	assert_int(issue.type).is_equal(BakeIssue.IssueType.BRUSH_INVALID)
	assert_int(issue.severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issue.message.find("is not a valid brush") >= 0).is_true()


## A custom brush that is invalid and not grid-aligned is reported once, by
## `AuthoringBrushValidator`, as a grid-alignment error (also typed
## `BRUSH_INVALID`). `EditorValidation` must not add a second
## "is not a valid brush" report for the same brush.
func test_unaligned_invalid_custom_brush_reports_single_brush_invalid_error() -> void:
	var root = auto_free(_create_room())
	var brush = auto_free(MockInvalidCustomBrush.new())
	brush.position = Vector2(10.0, 10.0)
	brush.custom_type_id = "my.trap"
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(1)
	var issue: BakeIssue = issues[0]
	assert_int(issue.type).is_equal(BakeIssue.IssueType.BRUSH_INVALID)
	assert_int(issue.severity).is_equal(BakeIssue.Severity.ERROR)
	assert_bool(issue.message.find("is not grid aligned") >= 0).is_true()
	assert_bool(issue.message.find("is not a valid brush") >= 0).is_false()


# --- Helpers ---

## Build a room root with bounds large enough for the test brushes.
func _create_room() -> RoomAuthoring:
	var root := RoomAuthoring.new()
	root.room_bounds = Rect2i(0, 0, 8, 8)
	return root


func _create_platform_brush() -> SemanticBrush:
	return PlatformBrush.new()


func _create_wall_brush() -> SemanticBrush:
	return WallBrush.new()


func _create_background_brush() -> SemanticBrush:
	return BackgroundBrush.new()


func _create_marker_brush() -> SemanticBrush:
	return MarkerBrush.new()


func _create_connection_point_brush() -> ConnectionPointBrush:
	return ConnectionPointBrush.new()


## A custom brush that always reports itself as invalid, used to exercise the
## `BRUSH_INVALID` reporting path in `EditorValidation` for a brush whose
## validity fails for a reason no other validator reports.
class MockInvalidCustomBrush:
	extends SemanticBrush

	func get_brush_type() -> BrushType:
		return BrushType.CUSTOM

	func is_valid_brush() -> bool:
		return false
