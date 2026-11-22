## Metadata record for a single brush type.
##
## A `BrushDescriptor` is a plain data class: it holds the display name,
## category, icon path, capabilities and optional validator names for one
## brush type. The registry uses these when enumerating supported brushes
## or when the editor UI needs type metadata.
@tool
class_name BrushDescriptor
extends RefCounted

## The brush type this descriptor describes.
var brush_type: SemanticBrush.BrushType

## Human-readable name shown in the editor UI.
var display_name: String

## Logical grouping (e.g. "Spatial", "Marker", "Connection").
var category: String

## Optional path to an editor icon resource; empty string when no icon.
var icon: String = ""

## Whether the editor may create new brushes of this type.
var can_create: bool = true

## Optional list of validator names associated with this brush type.
var validators: Array[String] = []


func _init(
	brush_type: SemanticBrush.BrushType,
	display_name: String,
	category: String,
) -> void:
	self.brush_type = brush_type
	self.display_name = display_name
	self.category = category
