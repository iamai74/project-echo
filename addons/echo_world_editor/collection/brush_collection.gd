class_name BrushCollection
extends RefCounted

var _brushes: Dictionary = {}
var _custom_brushes: Dictionary[String, Array] = {}
var _all_brushes: Array[SemanticBrush] = []


func add_brush(brush: SemanticBrush) -> void:
	_all_brushes.append(brush)
	var custom_type_id := brush.get_custom_type_id()
	if custom_type_id != "":
		_append_brush(_custom_brushes, custom_type_id, brush)
		return
	var type := brush.get_brush_type()
	if type == SemanticBrush.BrushType.UNKNOWN or type == SemanticBrush.BrushType.CUSTOM:
		return
	_append_brush(_brushes, type, brush)


func _append_brush(storage: Dictionary, key: Variant, brush: SemanticBrush) -> void:
	if !storage.has(key):
		var empty_brushes: Array[SemanticBrush] = []
		storage[key] = empty_brushes
	storage[key].append(brush)


func get_brushes(type: SemanticBrush.BrushType) -> Array[SemanticBrush]:
	var empty_brushes: Array[SemanticBrush] = []
	return _brushes.get(type, empty_brushes)


func get_custom_brushes(type_id: String) -> Array[SemanticBrush]:
	var empty_brushes: Array[SemanticBrush] = []
	return _custom_brushes.get(type_id.strip_edges(), empty_brushes)


func get_all_brushes() -> Array[SemanticBrush]:
	var all_brushes: Array[SemanticBrush] = []
	all_brushes.assign(_all_brushes)
	return all_brushes
