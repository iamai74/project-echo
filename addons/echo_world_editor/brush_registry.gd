## Central registry for brush type metadata used by the Echo World Editor.
##
## The registry maps each `SemanticBrush.BrushType` to a `BrushDescriptor`.
## It is a plain `RefCounted` object with no editor-only dependencies, so it
## can be instantiated and tested in headless mode.
##
## The registry is editor metadata only. It does not change brush collection,
## validation or baking. Adding a genuinely new brush type still requires the
## matching Core support (`SemanticBrush.BrushType`, collection and bake).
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


## Return all explicitly registered descriptors.
##
## The returned array is a copy and may be freely modified by the caller. The
## descriptor objects themselves are shared with the registry.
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
