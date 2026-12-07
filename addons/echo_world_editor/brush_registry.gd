## Central registry for brush type metadata used by the Echo World Editor.
##
## The registry maps each `SemanticBrush.BrushType` to a `BrushDescriptor`.
## It is a plain `RefCounted` object with no editor-only dependencies, so it
## can be instantiated and tested in headless mode.
##
## Built-in brush types are keyed by `SemanticBrush.BrushType`. Host projects
## register additional brush types by a stable string `type_id` through
## `register_custom_brush()`; those brushes report `BrushType.CUSTOM` and carry
## the id on `SemanticBrush.custom_type_id`, so collection and baking can key
## them without changing the enum.
@tool
class_name BrushRegistry
extends RefCounted

## Category used for brushes that affect room topology.
const CATEGORY_SPATIAL := "Spatial"

## Category used for point and socket markers.
const CATEGORY_MARKER := "Marker"

## Category used for connection point brushes.
const CATEGORY_CONNECTION := "Connection"

## Category used for unregistered or future brush types.
const CATEGORY_UNCATEGORIZED := "Uncategorized"

## Singleton registry instance managed by `init()` and `get_registry()`.
static var _instance: BrushRegistry = null

## Internal storage of explicitly registered descriptors, keyed by brush type.
var _descriptors: Dictionary[SemanticBrush.BrushType, BrushDescriptor] = {}

## Internal storage of custom brush descriptors, keyed by trimmed type_id.
var _custom_descriptors: Dictionary[String, BrushDescriptor] = {}


## Register a descriptor for the given brush type.
##
## Returns immediately if `descriptor` is `null`, `type` is `UNKNOWN`, or the
## descriptor's own `brush_type` does not match `type`. If a descriptor is
## already registered for `type`, the existing one is overwritten with a
## warning (last registration wins).
func register_brush_type(type: SemanticBrush.BrushType, descriptor: BrushDescriptor) -> void:
	if descriptor == null:
		push_error("BrushRegistry: cannot register a null descriptor")
		return
	if type == SemanticBrush.BrushType.UNKNOWN:
		push_error("BrushRegistry: cannot register UNKNOWN brush type")
		return
	if descriptor.brush_type != type:
		push_error(
			"BrushRegistry: descriptor type '%s' does not match registration key '%s'"
			% [_type_name(descriptor.brush_type), _type_name(type)]
		)
		return
	if _descriptors.has(type):
		push_warning(
			"BrushRegistry: brush type '%s' is already registered; overwriting"
			% _type_name(type)
		)
	_descriptors[type] = descriptor


## Return the descriptor for the given brush type.
##
## If an explicit descriptor was registered it is returned. Otherwise a default
## descriptor is constructed from the enum name so the caller never receives
## `null` for a known brush type.
func get_descriptor(type: SemanticBrush.BrushType) -> BrushDescriptor:
	if _descriptors.has(type):
		return _descriptors[type]
	return _make_default_descriptor(type)


## Return `true` when an explicit descriptor is registered for the given type.
##
## This does not count the default fallback, only types passed to
## `register_brush_type()`.
func has_descriptor(type: SemanticBrush.BrushType) -> bool:
	return type in _descriptors


## Return all explicitly registered built-in descriptors.
##
## Custom descriptors registered by `type_id` are not included; use
## `get_all_custom_descriptors()` for those. The returned array is a copy and
## may be freely modified by the caller. The descriptor objects themselves are
## shared with the registry.
func get_all_descriptors() -> Array[BrushDescriptor]:
	return _descriptors.values()


## Return all explicitly registered descriptors in the given category.
##
## Descriptors that fall back to the default are not included because they are
## not registered.
func get_descriptors_by_category(category: String) -> Array[BrushDescriptor]:
	var matches: Array[BrushDescriptor] = []
	for descriptor in _descriptors.values():
		if descriptor.category == category:
			matches.append(descriptor)
	return matches


## Return the number of brush types that have been explicitly registered.
##
## This only counts descriptors passed to `register_brush_type()` and does not
## include types that would fall back to the default descriptor.
func get_registered_type_count() -> int:
	return _descriptors.size()


## Register a custom brush descriptor keyed by `type_id`.
##
## The `type_id` is trimmed of surrounding whitespace before storage and lookup,
## and becomes the descriptor's canonical `type_id`. An empty `type_id`, a null
## descriptor, or a descriptor whose own `type_id` disagrees with the key logs
## an error via `push_error` and is rejected. If a descriptor is already
## registered for the `type_id`, the existing one is overwritten with a warning
## (last registration wins).
func register_custom_brush(type_id: String, descriptor: BrushDescriptor) -> void:
	var trimmed_id := type_id.strip_edges()
	if trimmed_id.is_empty():
		push_error("BrushRegistry: cannot register a custom brush with an empty type_id")
		return
	if descriptor == null:
		push_error("BrushRegistry: cannot register a null descriptor")
		return
	var descriptor_id := descriptor.type_id.strip_edges()
	if descriptor_id != "" and descriptor_id != trimmed_id:
		push_error(
			"BrushRegistry: descriptor type_id '%s' does not match registration key '%s'"
			% [descriptor_id, trimmed_id]
		)
		return
	if _custom_descriptors.has(trimmed_id):
		push_warning(
			"BrushRegistry: custom brush '%s' is already registered; overwriting" % trimmed_id
		)
	# The registry key is authoritative: give the descriptor its canonical id so
	# consumers that enumerate descriptors can tell custom entries apart.
	descriptor.type_id = trimmed_id
	_custom_descriptors[trimmed_id] = descriptor


## Return the custom descriptor registered for the given `type_id`.
##
## The `type_id` is trimmed of surrounding whitespace before lookup. Returns
## `null` when no descriptor is registered (or the `type_id` is empty).
func get_descriptor_by_type_id(type_id: String) -> BrushDescriptor:
	var trimmed_id := type_id.strip_edges()
	if trimmed_id.is_empty():
		return null
	return _custom_descriptors.get(trimmed_id, null)


## Return all custom descriptors registered via `register_custom_brush()`.
##
## The returned array is a copy and may be freely modified by the caller. The
## descriptor objects themselves are shared with the registry.
func get_all_custom_descriptors() -> Array[BrushDescriptor]:
	return _custom_descriptors.values()


## Construct a default descriptor from the brush type enum name.
##
## The display name is derived by capitalising the enum name (e.g. `"PLATFORM"`
## becomes `"Platform"` and `"CONNECTION_POINT"` becomes `"Connection Point"`).
## Category is set to `"Uncategorized"`, and all optional fields receive their
## default values.
func _make_default_descriptor(type: SemanticBrush.BrushType) -> BrushDescriptor:
	var display_name: String = _type_name(type).capitalize()
	return BrushDescriptor.new(type, display_name, CATEGORY_UNCATEGORIZED)


## Return a readable name for a brush type, including invalid numeric values.
func _type_name(type: SemanticBrush.BrushType) -> String:
	var keys: Array = SemanticBrush.BrushType.keys()
	if type < 0 or type >= keys.size():
		return "INVALID(%d)" % type
	return keys[type]


## Initialise the brush registry with the built-in brush types.
##
## This replaces the current singleton instance, registers the five existing
## brush types defined in `SemanticBrush.BrushType`, and is safe to call more
## than once. It is intended to be called once when the Echo World Editor
## plugin starts up (from `_enter_tree()`).
static func init() -> void:
	_instance = BrushRegistry.new()
	_instance._register_builtin_types()


## Return the singleton registry instance.
##
## The plugin and editor tools use this to query descriptors without needing to
## manage their own `BrushRegistry` instance. Before `init()` is called this
## returns an empty registry whose lookups fall back to default descriptors.
static func get_registry() -> BrushRegistry:
	if _instance == null:
		_instance = BrushRegistry.new()
	return _instance


## Drop the singleton instance.
##
## The plugin calls this when it shuts down, and tests call it between cases so
## one case cannot observe another case's registrations.
static func reset() -> void:
	if _instance != null:
		_instance._custom_descriptors.clear()
	_instance = null


## Register the built-in brush types and their editor metadata.
func _register_builtin_types() -> void:
	register_brush_type(
		SemanticBrush.BrushType.PLATFORM,
		BrushDescriptor.new(SemanticBrush.BrushType.PLATFORM, "Platform Brush", CATEGORY_SPATIAL)
	)
	register_brush_type(
		SemanticBrush.BrushType.WALL,
		BrushDescriptor.new(SemanticBrush.BrushType.WALL, "Wall Brush", CATEGORY_SPATIAL)
	)
	register_brush_type(
		SemanticBrush.BrushType.BACKGROUND,
		BrushDescriptor.new(SemanticBrush.BrushType.BACKGROUND, "Background Brush", CATEGORY_SPATIAL)
	)
	register_brush_type(
		SemanticBrush.BrushType.MARKER,
		BrushDescriptor.new(SemanticBrush.BrushType.MARKER, "Marker Brush", CATEGORY_MARKER)
	)
	register_brush_type(
		SemanticBrush.BrushType.CONNECTION_POINT,
		BrushDescriptor.new(
			SemanticBrush.BrushType.CONNECTION_POINT,
			"Connection Point Brush",
			CATEGORY_CONNECTION
		)
	)
