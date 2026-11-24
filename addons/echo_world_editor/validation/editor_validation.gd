## Lightweight validation wrapper for the authoring editor.
##
## Runs the Core `AuthoringBrushValidator` on the current scene and reports the
## issues it produces, so the dock can show them while the author designs a
## room. Full bake validation stays in the bake pipeline.
##
## Brush-type-specific rules (for example a marker that must stay 1x1) belong to
## `SemanticBrush.is_valid_brush()` in Core. This wrapper only turns a failed
## `is_valid_brush()` into a report issue; it never re-implements the rule.
@tool
class_name EditorValidation
extends RefCounted


## Validate every brush under `root` and return the resulting issues.
##
## Returns an empty array for a null root or a scene without brushes.
func validate_scene(root: Node) -> Array[BakeIssue]:
	if root == null:
		return []

	var collection: BrushCollection = BrushCollector.new().collect(root)
	var all_brushes: Array[SemanticBrush] = collection.get_all_brushes()

	if all_brushes.is_empty():
		return []

	var context: RoomBakeContext = RoomBakeContext.new()
	context.brushes = collection
	context.report = BakeReport.new()

	AuthoringBrushValidator.new().validate(context)
	_report_invalid_brushes(all_brushes, context)

	return _flatten_issues(context.report)


## Report brushes whose Core `is_valid_brush()` check fails.
##
## `AuthoringBrushValidator` already reports grid misalignment. This pass adds
## the brush-specific failures (marker size, connection point orientation) that
## Core exposes through `is_valid_brush()` but does not report on its own.
func _report_invalid_brushes(
	brushes: Array[SemanticBrush], context: RoomBakeContext
) -> void:
	for brush in brushes:
		if brush == null or not brush.enabled:
			continue
		if brush.is_valid_brush():
			continue
		if not brush.is_grid_aligned():
			# Already reported by AuthoringBrushValidator; do not double-report.
			continue

		var type_name: String = SemanticBrush.BrushType.keys()[brush.get_brush_type()]
		var position: Vector2i = brush.get_grid_position()
		var message: String = (
			"BRUSH " + type_name + " is not a valid brush: size "
			+ str(brush.size.x) + "x" + str(brush.size.y)
			+ " at (" + str(position.x) + ", " + str(position.y) + ")"
		)
		context.report.add_error(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				message,
				position
			)
		)


func _flatten_issues(report: BakeReport) -> Array[BakeIssue]:
	var issues: Array[BakeIssue] = []
	var by_type: Dictionary = report.get_all_issues()
	for key in by_type.keys():
		var group: Array = by_type[key]
		for i in range(group.size()):
			var issue: BakeIssue = group[i]
			issues.append(issue)
	return issues
