class_name BakeProcessorRegistry
extends RefCounted

var _processors: Dictionary[SemanticBrush.BrushType, BakeProcessor]
var _custom_processors: Dictionary[String, BakeProcessor] = {}


func register(brush_type: SemanticBrush.BrushType, processor: BakeProcessor) -> void:
	_processors[brush_type] = processor


func register_by_type_id(type_id: String, processor: BakeProcessor) -> void:
	var trimmed_id := type_id.strip_edges()
	if trimmed_id.is_empty():
		push_error("BakeProcessorRegistry: cannot register a processor with an empty type_id")
		return
	if processor == null:
		push_error("BakeProcessorRegistry: cannot register a null processor")
		return
	if _custom_processors.has(trimmed_id):
		push_warning(
			"BakeProcessorRegistry: custom processor '%s' is already registered; overwriting"
			% trimmed_id
		)
	_custom_processors[trimmed_id] = processor


func get_types() -> Array[SemanticBrush.BrushType]:
	return _processors.keys()


func get_processor(brush_type: SemanticBrush.BrushType) -> BakeProcessor:
	return _processors.get(brush_type)


func get_processor_by_type_id(type_id: String) -> BakeProcessor:
	return _custom_processors.get(type_id.strip_edges(), null)


func get_processor_for_brush(brush: SemanticBrush) -> BakeProcessor:
	var custom_type_id := brush.get_custom_type_id()
	if custom_type_id != "":
		return _custom_processors.get(custom_type_id)
	return _processors.get(brush.get_brush_type())


## Build a registry with the three built-in processors registered.
##
## `BakePipeline` and `EditorValidation` both use this factory, so the pre-bake
## validation produces the same semantic layers the bake pipeline would and the
## "safe to bake" gate cannot drift from bake-time validation.
static func create_default() -> BakeProcessorRegistry:
	var registry := BakeProcessorRegistry.new()
	registry.register(SemanticBrush.BrushType.PLATFORM, PlatformBakeProcessor.new())
	registry.register(SemanticBrush.BrushType.WALL, WallBakeProcessor.new())
	registry.register(SemanticBrush.BrushType.BACKGROUND, BackgroundBakeProcessor.new())
	return registry
