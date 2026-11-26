## EditorValidation unit tests.
##
## Verifies that the validation wrapper correctly invokes the Core
## `AuthoringBrushValidator` and `MarkerPlacementValidator` and returns the
## expected issues for different brush configurations. Topology and connection
## validation stay in the bake pipeline and are covered by the bake tests.
extends GdUnitTestSuite

const PlatformBrushScript: Script = preload(
	"res://scripts/world/authoring/brushes/spatial_brushes/platform_brush.gd"
)
const WallBrushScript: Script = preload(
	"res://scripts/world/authoring/brushes/spatial_brushes/wall_brush.gd"
)
const BackgroundBrushScript: Script = preload(
	"res://scripts/world/authoring/brushes/spatial_brushes/background_brush.gd"
)
const MarkerBrushScript: Script = preload(
	"res://scripts/world/authoring/brushes/marker_brushes/marker_brush.gd"
)
const ConnectionPointBrushScript: Script = preload(
	"res://scripts/world/authoring/brushes/connection_brushes/connection_point_brush.gd"
)


var _validation: EditorValidation = null


func before_test() -> void:
	_validation = EditorValidation.new()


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


## A ConnectionPointBrush whose size contradicts its side is reported through
## the Core `is_valid_brush()` check instead of a duplicated editor rule.
func test_connection_point_wrong_orientation_reports_error() -> void:
	var root = auto_free(Node2D.new())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(32.0, 32.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(1, 2)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_greater_equal(1)
	var has_invalid_brush_error: bool = false
	for issue in issues:
		if issue.severity == BakeIssue.Severity.ERROR and "not a valid brush" in issue.message:
			has_invalid_brush_error = true
			break
	assert_bool(has_invalid_brush_error).is_true()


## A correctly oriented ConnectionPointBrush passes validation.
func test_connection_point_valid_orientation_has_no_issues() -> void:
	var root = auto_free(Node2D.new())
	var brush: ConnectionPointBrush = auto_free(_create_connection_point_brush())
	brush.position = Vector2(32.0, 32.0)
	brush.side = ConnectionSide.Value.TOP
	brush.size = Vector2i(2, 1)
	root.add_child(brush)

	var issues: Array[BakeIssue] = _validation.validate_scene(root)

	assert_int(issues.size()).is_equal(0)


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


# --- Helpers ---

## Build a room root with bounds large enough for the test brushes.
func _create_room() -> RoomAuthoring:
	var root := RoomAuthoring.new()
	root.room_bounds = Rect2i(0, 0, 8, 8)
	return root


func _create_platform_brush() -> SemanticBrush:
	return PlatformBrushScript.new()


func _create_wall_brush() -> SemanticBrush:
	return WallBrushScript.new()


func _create_background_brush() -> SemanticBrush:
	return BackgroundBrushScript.new()


func _create_marker_brush() -> SemanticBrush:
	return MarkerBrushScript.new()


func _create_connection_point_brush() -> ConnectionPointBrush:
	return ConnectionPointBrushScript.new()
