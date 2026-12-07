# gdlint:ignore=max-public-methods
## BrushRegistry unit tests.
##
## The brush registry is a plain `RefCounted` with no editor-only dependencies,
## so it can be instantiated and tested in headless mode. These tests verify
## registration, lookup, enumeration, validation of rejected inputs, and the
## default fallback for unregistered types.
##
## `BrushRegistry` keeps a static singleton. Each test starts from a fresh
## `init()` and drops the singleton afterwards so test order cannot affect the
## result.
extends GdUnitTestSuite

const CUSTOM_BRUSH_SCRIPT: Script = preload("res://addons/echo_world_editor/brushes/wall_brush.gd")


func before_test() -> void:
	BrushRegistry.init()


func after_test() -> void:
	BrushRegistry.reset()


# --- Initialization ---

## `init()` registers five types and replaces the singleton, so calling it
## twice is clean and still yields exactly five registered types.
func test_init_registers_five_types_and_is_idempotent() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_object(registry).is_not_null()
	assert_int(registry.get_registered_type_count()).is_equal(5)

	BrushRegistry.init()
	registry = BrushRegistry.get_registry()

	assert_int(registry.get_registered_type_count()).is_equal(5)
	assert_str(registry.get_descriptor(SemanticBrush.BrushType.PLATFORM).display_name).is_equal("Platform Brush")


# --- Descriptor lookup by type ---

## After init, PLATFORM returns a descriptor with the expected display name.
func test_get_descriptor_platform_returns_correct_name() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.PLATFORM)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Platform Brush")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_SPATIAL)


## After init, WALL returns a descriptor with the expected display name.
func test_get_descriptor_wall_returns_correct_name() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.WALL)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Wall Brush")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_SPATIAL)


## After init, BACKGROUND returns a descriptor with the expected display name.
func test_get_descriptor_background_returns_correct_name() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.BACKGROUND)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Background Brush")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_SPATIAL)


## After init, MARKER returns a descriptor with the expected display name.
func test_get_descriptor_marker_returns_correct_name() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.MARKER)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Marker Brush")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_MARKER)


## After init, CONNECTION_POINT returns a descriptor with the expected name.
func test_get_descriptor_connection_point_returns_correct_name() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.CONNECTION_POINT)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Connection Point Brush")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_CONNECTION)


# --- UNKNOWN and default fallback ---

## `get_descriptor(UNKNOWN)` returns a non-null default descriptor rather than
## `null`, even though UNKNOWN was never registered.
func test_get_descriptor_unknown_returns_default() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptor: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.UNKNOWN)

	assert_object(descriptor).is_not_null()
	assert_str(descriptor.display_name).is_equal("Unknown")
	assert_str(descriptor.category).is_equal(BrushRegistry.CATEGORY_UNCATEGORIZED)


## The fallback name is capitalised from the enum name, including underscores.
func test_default_descriptor_name_is_capitalized() -> void:
	var registry: BrushRegistry = BrushRegistry.new()

	var platform: BrushDescriptor = registry.get_descriptor(SemanticBrush.BrushType.PLATFORM)
	var connection: BrushDescriptor = registry.get_descriptor(
		SemanticBrush.BrushType.CONNECTION_POINT
	)

	assert_str(platform.display_name).is_equal("Platform")
	assert_str(connection.display_name).is_equal("Connection Point")


# --- Enumeration ---

## After init, `get_all_descriptors()` returns exactly the five registered
## descriptors, each with a display name.
func test_get_all_descriptors_returns_registered_contents() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptors: Array[BrushDescriptor] = registry.get_all_descriptors()
	var types: Array[SemanticBrush.BrushType] = []
	for descriptor in descriptors:
		assert_str(descriptor.display_name).is_not_empty()
		types.append(descriptor.brush_type)

	assert_int(descriptors.size()).is_equal(5)
	assert_bool(types.has(SemanticBrush.BrushType.PLATFORM)).is_true()
	assert_bool(types.has(SemanticBrush.BrushType.WALL)).is_true()
	assert_bool(types.has(SemanticBrush.BrushType.BACKGROUND)).is_true()
	assert_bool(types.has(SemanticBrush.BrushType.MARKER)).is_true()
	assert_bool(types.has(SemanticBrush.BrushType.CONNECTION_POINT)).is_true()


## Mutating the returned array does not change the registry.
func test_get_all_descriptors_returns_array_copy() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	var descriptors: Array[BrushDescriptor] = registry.get_all_descriptors()
	descriptors.clear()

	assert_int(registry.get_registered_type_count()).is_equal(5)


## Descriptors can be filtered by category.
func test_get_descriptors_by_category() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_int(registry.get_descriptors_by_category(BrushRegistry.CATEGORY_SPATIAL).size()).is_equal(3)
	assert_int(registry.get_descriptors_by_category(BrushRegistry.CATEGORY_MARKER).size()).is_equal(1)
	assert_int(registry.get_descriptors_by_category(BrushRegistry.CATEGORY_CONNECTION).size()).is_equal(1)
	assert_int(registry.get_descriptors_by_category("Missing").size()).is_equal(0)


# --- has_descriptor ---

## Registered types report `true`; UNKNOWN was never registered, so it reports
## `false` even though `get_descriptor()` would return a default fallback.
func test_has_descriptor_reports_registration() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.PLATFORM)).is_true()
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.WALL)).is_true()
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.BACKGROUND)).is_true()
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.MARKER)).is_true()
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.CONNECTION_POINT)).is_true()
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.UNKNOWN)).is_false()


# --- Descriptor defaults ---

## A descriptor created with only the required fields uses the documented
## defaults for the optional ones.
func test_descriptor_defaults() -> void:
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Wall Brush",
		BrushRegistry.CATEGORY_SPATIAL
	)

	assert_str(descriptor.icon).is_equal("")
	assert_bool(descriptor.can_create).is_true()
	assert_array(descriptor.validators).is_empty()


# --- Script and type_id fields ---

## A descriptor created with only the required fields leaves `brush_script` null and
## `type_id` empty.
func test_descriptor_script_and_type_id_defaults() -> void:
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Wall Brush",
		BrushRegistry.CATEGORY_SPATIAL
	)

	assert_object(descriptor.brush_script).is_null()
	assert_str(descriptor.type_id).is_equal("")


## `brush_script` and `type_id` can be passed through the constructor and read back.
func test_descriptor_script_and_type_id_via_constructor() -> void:
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Wall Brush",
		BrushRegistry.CATEGORY_SPATIAL,
		CUSTOM_BRUSH_SCRIPT,
		"custom-wall"
	)

	assert_object(descriptor.brush_script).is_not_null()
	assert_str(descriptor.type_id).is_equal("custom-wall")


## `brush_script` and `type_id` can be assigned after construction.
func test_descriptor_script_and_type_id_assignable_after_construction() -> void:
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Wall Brush",
		BrushRegistry.CATEGORY_SPATIAL
	)

	descriptor.brush_script = CUSTOM_BRUSH_SCRIPT
	descriptor.type_id = "custom-wall"

	assert_object(descriptor.brush_script).is_not_null()
	assert_str(descriptor.type_id).is_equal("custom-wall")


# --- Registration validation ---

## Registering a `null` descriptor logs an error via `push_error` and does not
## store the descriptor. A fresh instance is used so that the count is known.
func test_register_brush_type_rejects_null() -> void:
	var registry := BrushRegistry.new()

	registry.register_brush_type(SemanticBrush.BrushType.PLATFORM, null)

	assert_int(registry.get_registered_type_count()).is_equal(0)
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.PLATFORM)).is_false()


## Registering a descriptor for `UNKNOWN` is rejected. `push_error` is called
## and the descriptor is not stored. A fresh instance is used for isolation.
func test_register_brush_type_rejects_unknown() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.UNKNOWN,
		"Bad",
		BrushRegistry.CATEGORY_UNCATEGORIZED
	)

	registry.register_brush_type(SemanticBrush.BrushType.UNKNOWN, descriptor)

	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.UNKNOWN)).is_false()


## A descriptor whose own `brush_type` differs from the registration key is
## rejected so lookups cannot return a descriptor for another type.
func test_register_brush_type_rejects_mismatched_type() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Wall Brush",
		BrushRegistry.CATEGORY_SPATIAL
	)

	registry.register_brush_type(SemanticBrush.BrushType.PLATFORM, descriptor)

	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.PLATFORM)).is_false()
	assert_int(registry.get_registered_type_count()).is_equal(0)


## Re-registering a type keeps the last descriptor and warns.
func test_duplicate_registration_last_wins() -> void:
	var registry := BrushRegistry.new()
	var first := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"First Wall",
		BrushRegistry.CATEGORY_SPATIAL
	)
	var second := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Second Wall",
		BrushRegistry.CATEGORY_SPATIAL
	)

	registry.register_brush_type(SemanticBrush.BrushType.WALL, first)
	registry.register_brush_type(SemanticBrush.BrushType.WALL, second)

	assert_str(registry.get_descriptor(SemanticBrush.BrushType.WALL).display_name).is_equal("Second Wall")
	assert_int(registry.get_registered_type_count()).is_equal(1)


# --- Singleton lifecycle ---

## `get_registry()` creates an empty instance when the singleton was reset.
func test_get_registry_after_reset_returns_empty_instance() -> void:
	BrushRegistry.reset()

	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_object(registry).is_not_null()
	assert_int(registry.get_registered_type_count()).is_equal(0)


# --- Custom brush registration by type_id ---

## Registering a custom descriptor with a `type_id` and reading it back returns
## the same descriptor.
func test_register_custom_brush_and_get_by_type_id() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)

	registry.register_custom_brush("custom-wall", descriptor)

	var found: BrushDescriptor = registry.get_descriptor_by_type_id("custom-wall")
	assert_object(found).is_not_null()
	assert_object(found).is_equal(descriptor)
	assert_str(found.display_name).is_equal("Custom Wall")


## The `type_id` is trimmed of surrounding whitespace before storage and lookup.
func test_register_custom_brush_trims_type_id() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)

	registry.register_custom_brush("  custom-wall  ", descriptor)

	assert_object(registry.get_descriptor_by_type_id("custom-wall")).is_equal(descriptor)
	assert_object(registry.get_descriptor_by_type_id("  custom-wall  ")).is_equal(descriptor)


## Re-registering the same `type_id` keeps the last descriptor and warns.
func test_register_custom_brush_duplicate_last_wins() -> void:
	var registry := BrushRegistry.new()
	var first := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"First Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)
	var second := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Second Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)

	registry.register_custom_brush("custom-wall", first)
	registry.register_custom_brush("custom-wall", second)

	assert_str(registry.get_descriptor_by_type_id("custom-wall").display_name).is_equal("Second Custom Wall")


## An empty or whitespace-only `type_id` is rejected with `push_error` and not stored.
func test_register_custom_brush_rejects_empty_type_id() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)

	assert_error(func() -> void: registry.register_custom_brush("", descriptor)) \
		.is_push_error("BrushRegistry: cannot register a custom brush with an empty type_id")
	assert_error(func() -> void: registry.register_custom_brush("   ", descriptor)) \
		.is_push_error("BrushRegistry: cannot register a custom brush with an empty type_id")

	assert_object(registry.get_descriptor_by_type_id("")).is_null()
	assert_object(registry.get_descriptor_by_type_id("custom-wall")).is_null()


## A null descriptor is rejected with `push_error` and not stored.
func test_register_custom_brush_rejects_null_descriptor() -> void:
	var registry := BrushRegistry.new()

	assert_error(func() -> void: registry.register_custom_brush("custom-wall", null)) \
		.is_push_error("BrushRegistry: cannot register a null descriptor")

	assert_object(registry.get_descriptor_by_type_id("custom-wall")).is_null()


## Registering with a descriptor whose `type_id` is empty adopts the
## registration key as its canonical id.
func test_register_custom_brush_fills_empty_descriptor_type_id() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.CUSTOM,
		"Trap",
		BrushRegistry.CATEGORY_SPATIAL
	)

	registry.register_custom_brush("my.trap", descriptor)

	assert_str(registry.get_descriptor_by_type_id("my.trap").type_id).is_equal("my.trap")


## A descriptor carrying a different `type_id` is rejected so the registry key
## cannot disagree with the descriptor.
func test_register_custom_brush_rejects_mismatched_descriptor_type_id() -> void:
	var registry := BrushRegistry.new()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.CUSTOM,
		"Trap",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"other.trap"
	)

	assert_error(func() -> void: registry.register_custom_brush("my.trap", descriptor)) \
		.is_push_error(
			"BrushRegistry: descriptor type_id 'other.trap' does not match registration key 'my.trap'"
		)
	assert_object(registry.get_descriptor_by_type_id("my.trap")).is_null()


## `get_all_custom_descriptors()` returns every custom registration.
func test_get_all_custom_descriptors_returns_registered_contents() -> void:
	var registry := BrushRegistry.new()
	var first := BrushDescriptor.new(
		SemanticBrush.BrushType.CUSTOM,
		"Trap",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"my.trap"
	)
	var second := BrushDescriptor.new(
		SemanticBrush.BrushType.CUSTOM,
		"Spike",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"my.spike"
	)

	registry.register_custom_brush("my.trap", first)
	registry.register_custom_brush("my.spike", second)

	var descriptors: Array[BrushDescriptor] = registry.get_all_custom_descriptors()
	assert_int(descriptors.size()).is_equal(2)
	assert_array(descriptors).contains_same_exactly([first, second])
	assert_int(registry.get_all_descriptors().size()).is_zero()


## Looking up an unregistered `type_id` returns `null`.
func test_get_descriptor_by_type_id_unknown_returns_null() -> void:
	var registry := BrushRegistry.new()

	assert_object(registry.get_descriptor_by_type_id("does-not-exist")).is_null()


## `reset()` clears custom registrations so a fresh singleton starts empty.
func test_reset_clears_custom_registrations() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()
	var descriptor := BrushDescriptor.new(
		SemanticBrush.BrushType.WALL,
		"Custom Wall",
		BrushRegistry.CATEGORY_SPATIAL,
		null,
		"custom-wall"
	)
	registry.register_custom_brush("custom-wall", descriptor)
	assert_object(registry.get_descriptor_by_type_id("custom-wall")).is_not_null()

	BrushRegistry.reset()

	var fresh: BrushRegistry = BrushRegistry.get_registry()
	assert_object(fresh.get_descriptor_by_type_id("custom-wall")).is_null()
