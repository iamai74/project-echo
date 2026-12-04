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

## Optional script used to instantiate this brush.
##
## When set, the addon can create brushes of this type without a host-side
## `preload()`. Built-in brushes registered in `BrushRegistry` leave this null.
##
## Named `brush_script` rather than `script` because `script` is a native
## `RefCounted` member that cannot be redefined in GDScript.
var brush_script: Script = null

## Stable string identifier for custom brushes.
##
## Identifies brushes outside the closed `SemanticBrush.BrushType` enum, so
## addon tools can resolve and instantiate custom brush types by name. Empty
## string for built-in brushes.
var type_id: String = ""


func _init(
	brush_type: SemanticBrush.BrushType,
	display_name: String,
	category: String,
	brush_script: Script = null,
	type_id: String = "",
) -> void:
	self.brush_type = brush_type
	self.display_name = display_name
	self.category = category
	self.brush_script = brush_script
	self.type_id = type_id
