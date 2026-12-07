class_name BakeSemanticLayerStep
extends BakeStep

var _registry: BakeProcessorRegistry
var _current_context: RoomBakeContext


func _init(registry: BakeProcessorRegistry) -> void:
	_registry = registry


func get_id() -> StringName:
	return &"bake_semantic_layer"


func get_display_name() -> String:
	return "BakeSemanticLayerStep"


func run(context: RoomBakeContext) -> RoomBakeContext:
	_current_context = context
	var brushes_by_key: Dictionary = {}
	for brush in context.brushes.get_all_brushes():
		var key := _get_effective_key(brush)
		if !brushes_by_key.has(key):
			brushes_by_key[key] = []
		brushes_by_key[key].append(brush)
	for key in brushes_by_key:
		var brushes: Array[SemanticBrush] = []
		brushes.assign(brushes_by_key[key])
		var processor := _registry.get_processor_for_brush(brushes[0])
		if processor == null:
			continue
		processor.issue_found.connect(_on_processor_issue)
		processor.execute(brushes, context.semantic_data)
		processor.issue_found.disconnect(_on_processor_issue)
	return context


func _get_effective_key(brush: SemanticBrush) -> Variant:
	var custom_type_id := brush.get_custom_type_id()
	if custom_type_id != "":
		return custom_type_id
	return brush.get_brush_type()


func _on_processor_issue(issue: BakeIssue) -> void:
	_current_context.report.add_issue(issue)
