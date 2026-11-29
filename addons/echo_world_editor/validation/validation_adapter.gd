## Maps Core `BakeIssue`s onto the authoring scene so the validation results
## panel can navigate to the source object of each issue.
##
## Editor-independent: no `EditorInterface` calls. Navigation target resolution
## reads only the scene tree (manual recursion, same pattern as
## `BrushCollector`) and the `SemanticBrush.get_grid_position()` /
## `get_brush_type()` accessors, which read `World.settings.tile_size`.
##
## Matching is grid-position first, with the message's object-kind prefix as a
## secondary confidence hint. Spatial-layer cell issues (PLATFORM/WALL/BACKGROUND)
## and other cell-level issues never resolve to a single brush.
@tool
class_name ValidationAdapter
extends RefCounted


## Convert `issues` into `ValidationIssue`s, resolving each to a source brush
## when one matches. Returns an empty array for a null root.
func adapt_issues(issues: Array[BakeIssue], scene_root: Node) -> Array[ValidationIssue]:
	var result: Array[ValidationIssue] = []
	if scene_root == null or not is_instance_valid(scene_root):
		return result

	var brushes: Array[SemanticBrush] = _collect_brushes(scene_root)

	for issue in issues:
		if issue == null:
			continue
		var validation_issue := ValidationIssue.new(issue)
		var brush := _find_brush(issue, brushes)
		if brush != null and is_instance_valid(brush):
			validation_issue.target_node = brush
			if brush.is_inside_tree():
				validation_issue.target_path = brush.get_path()
			var type_name: String = SemanticBrush.BrushType.keys()[brush.get_brush_type()]
			validation_issue.target_description = (
				"%s brush at (%d, %d)" % [type_name, issue.position.x, issue.position.y]
			)
			validation_issue.is_navigable = true
		else:
			validation_issue.target_description = (
				"semantic cell at (%d, %d) — no single object" % [issue.position.x, issue.position.y]
			)
		result.append(validation_issue)

	return result


## Recursively collect every `SemanticBrush` under `node`.
func _collect_brushes(node: Node) -> Array[SemanticBrush]:
	var brushes: Array[SemanticBrush] = []
	if node == null or not is_instance_valid(node):
		return brushes
	if node is SemanticBrush and is_instance_valid(node):
		brushes.append(node)
	for child in node.get_children():
		brushes.append_array(_collect_brushes(child))
	return brushes


## Find the brush a `BakeIssue` refers to, or null.
##
## Grid position is the primary match. The message prefix narrows the candidate
## set to the object kind it names; spatial-layer prefixes are cell-level issues
## and never resolve to a single brush. When the prefix names a brush type and
## no brush of that type sits on the cell, the issue stays non-navigable rather
## than pointing at an unrelated brush.
func _find_brush(issue: BakeIssue, brushes: Array[SemanticBrush]) -> SemanticBrush:
	var prefix := _message_prefix(issue.message)
	if _is_cell_level_prefix(prefix):
		return null

	var candidates: Array[SemanticBrush] = []
	for brush in brushes:
		if brush == null or not is_instance_valid(brush):
			continue
		if brush.get_grid_position() == issue.position:
			candidates.append(brush)

	if candidates.is_empty():
		return null

	var wanted := _brush_type_for_prefix(prefix, issue.message)
	if wanted == SemanticBrush.BrushType.UNKNOWN:
		return candidates[0]
	for brush in candidates:
		if brush.get_brush_type() == wanted:
			return brush
	return null


## First whitespace-delimited word of the message, uppercased.
func _message_prefix(message: String) -> String:
	var trimmed := message.strip_edges()
	if trimmed.is_empty():
		return ""
	var space := trimmed.find(" ")
	var word := trimmed if space == -1 else trimmed.substr(0, space)
	return word.to_upper()


## Spatial-layer and cell-level issues never map to a single authoring object.
##
## "DUBLICATE" is the spelling `DuplicateCellValidator` emits today; "DUPLICATE"
## is accepted too so the mapping survives a fix to that message.
func _is_cell_level_prefix(prefix: String) -> bool:
	return (
		prefix == "PLATFORM"
		or prefix == "WALL"
		or prefix == "BACKGROUND"
		or prefix == "OVERLAP"
		or prefix == "DUPLICATE"
		or prefix == "DUBLICATE"
	)


## Map a message prefix (and, for BRUSH, the following word) to a brush type.
func _brush_type_for_prefix(prefix: String, message: String) -> SemanticBrush.BrushType:
	if prefix == "MARKER":
		return SemanticBrush.BrushType.MARKER
	if prefix == "CONNECTION":
		return SemanticBrush.BrushType.CONNECTION_POINT
	if prefix == "BRUSH":
		var words := message.strip_edges().split(" ", false)
		if words.size() >= 2:
			var type_key := words[1].to_upper()
			var keys := SemanticBrush.BrushType.keys()
			for i in range(keys.size()):
				if keys[i] == type_key:
					return SemanticBrush.BrushType.values()[i]
	return SemanticBrush.BrushType.UNKNOWN


## Presentation color for a severity: FATAL/ERROR are red, WARNING is amber,
## anything else is gray.
func severity_color(severity: BakeIssue.Severity) -> Color:
	match severity:
		BakeIssue.Severity.FATAL, BakeIssue.Severity.ERROR:
			return Color.RED
		BakeIssue.Severity.WARNING:
			return Color.ORANGE
		_:
			return Color.GRAY


## Human-readable label for a severity.
func severity_label(severity: BakeIssue.Severity) -> String:
	match severity:
		BakeIssue.Severity.FATAL:
			return "Fatal"
		BakeIssue.Severity.ERROR:
			return "Error"
		BakeIssue.Severity.WARNING:
			return "Warning"
		_:
			return "Info"


## True when any issue has severity FATAL.
func has_fatal(issues: Array[ValidationIssue]) -> bool:
	for issue in issues:
		if issue != null and issue.severity == BakeIssue.Severity.FATAL:
			return true
	return false


## True when any issue has severity ERROR or FATAL.
func has_errors(issues: Array[ValidationIssue]) -> bool:
	for issue in issues:
		if issue == null:
			continue
		if issue.severity == BakeIssue.Severity.ERROR or issue.severity == BakeIssue.Severity.FATAL:
			return true
	return false


## True when no ERROR or FATAL issues are present: the author-facing
## "safe to bake" state.
##
## `BakePipeline` itself only stops on FATAL issues, so a room with errors still
## bakes; the panel treats errors as unsafe so the author fixes them first.
func is_safe_to_bake(issues: Array[ValidationIssue]) -> bool:
	return not has_errors(issues)
