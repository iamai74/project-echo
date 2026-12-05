## Lightweight validation wrapper for the authoring editor.
##
## Runs the addon `AuthoringBrushValidator`, `MarkerPlacementValidator` and
## `ConnectionPointValidator` on the current scene and reports the issues, so
## the dock can show them while the author designs a room. Full bake
## validation stays in the bake pipeline.
##
## The semantic data the validators read is produced by the addon bake steps
## themselves (`BakeMarkersStep`, `BakeSemanticLayerStep`,
## `BakeConnectionsStep`) on a throwaway context, so the editor never
## re-implements bake logic and sees the same data the pipeline would.
##
## Brush-type-specific rules (for example a marker that must stay 1x1) belong to
## `SemanticBrush.is_valid_brush()` in the addon. This wrapper only turns a failed
## `is_valid_brush()` into a report issue; it never re-implements the rule.
@tool
class_name EditorValidation
extends RefCounted


var _validators: Array[BakeValidator]


## Build the wrapper.
##
## When `validators` is empty, the addon built-in validator set is used
## (`AuthoringBrushValidator`, `MarkerPlacementValidator`,
## `ConnectionPointValidator`). Pass a non-empty array to inject host validators.
func _init(validators: Array[BakeValidator] = []) -> void:
	if validators.is_empty():
		_validators = [
			AuthoringBrushValidator.new(),
			MarkerPlacementValidator.new(),
			ConnectionPointValidator.new(),
		]
	else:
		_validators = validators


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
	context.semantic_data = SemanticRoomData.new()
	context.room_bounds = _get_room_bounds(root)

	BakeMarkersStep.new().run(context)
	BakeSemanticLayerStep.new(_create_registry()).run(context)
	BakeConnectionsStep.new().run(context)

	for validator in _validators:
		validator.validate(context)
	_report_invalid_brushes(all_brushes, context)

	return _flatten_issues(context.report)


## Resolve the addon processor registry.
##
## Only the wall processor is registered. This preserves the editor wrapper's
## previous behavior: it baked wall cells only, while the bake pipeline bakes
## the full processor set. Register another processor here only if the pre-bake
## editor checks are meant to produce different results.
func _create_registry() -> BakeProcessorRegistry:
	var registry: BakeProcessorRegistry = BakeProcessorRegistry.new()
	registry.register(SemanticBrush.BrushType.WALL, WallBakeProcessor.new())
	return registry


## Report brushes whose addon `is_valid_brush()` check fails.
##
## `AuthoringBrushValidator` already reports grid misalignment,
## `MarkerPlacementValidator` already reports a marker that is not 1x1 and
## `ConnectionPointValidator` already reports connection point orientation.
## This pass reports the remaining brush-specific failures that the addon exposes
## through `is_valid_brush()` but does not report on its own, without
## double-reporting the covered rules.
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
		if brush.get_brush_type() == SemanticBrush.BrushType.MARKER:
			# Marker size is already reported by MarkerPlacementValidator.
			continue
		if brush.get_brush_type() == SemanticBrush.BrushType.CONNECTION_POINT:
			# Orientation is already reported by ConnectionPointValidator.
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


## Resolve room bounds from the scene root.
##
## Returns the `room_bounds` from a `RoomAuthoring` root, or an empty `Rect2i`
## when the root does not carry that script.
func _get_room_bounds(root: Node) -> Rect2i:
	if root is RoomAuthoring:
		return (root as RoomAuthoring).room_bounds
	return Rect2i()


func _flatten_issues(report: BakeReport) -> Array[BakeIssue]:
	var issues: Array[BakeIssue] = []
	var by_type: Dictionary = report.get_all_issues()
	for key in by_type.keys():
		var group: Array = by_type[key]
		for i in range(group.size()):
			var issue: BakeIssue = group[i]
			issues.append(issue)
	return issues
