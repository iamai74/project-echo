## ValidatorRegistry unit tests.
##
## The validator registry is a plain `RefCounted` with no editor-only
## dependencies, so it can be instantiated and tested in headless mode. These
## tests verify registration, lookup, enumeration, validation of rejected
## inputs, duplicate handling and the singleton lifecycle.
##
## `ValidatorRegistry` keeps a static singleton. Each test starts from a fresh
## `init()` and drops the singleton afterwards so test order cannot affect the
## result.
extends GdUnitTestSuite


func before_test() -> void:
	ValidatorRegistry.init()


func after_test() -> void:
	ValidatorRegistry.reset()


# --- Initialization ---

## `init()` creates a fresh singleton instance.
func test_init_creates_empty_registry() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()

	assert_object(registry).is_not_null()
	assert_int(registry.get_all().size()).is_equal(0)


## `init()` replaces the singleton, so calling it twice yields an empty registry.
func test_init_is_idempotent() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()
	registry.register("first", BakeValidator.new())

	ValidatorRegistry.init()
	registry = ValidatorRegistry.get_registry()

	assert_int(registry.get_all().size()).is_equal(0)


# --- Registration and lookup ---

## A registered validator can be retrieved by name.
func test_register_and_get() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()
	var validator := BakeValidator.new()

	registry.register("test_validator", validator)

	assert_object(registry.get_validator("test_validator")).is_equal(validator)


## `get_validator()` returns `null` for an unregistered name.
func test_get_unknown_returns_null() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()

	assert_object(registry.get_validator("missing")).is_null()


# --- Enumeration ---

## `get_all()` returns every registered validator.
func test_get_all_returns_registered_validators() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()
	var first := BakeValidator.new()
	var second := BakeValidator.new()

	registry.register("first", first)
	registry.register("second", second)

	var all: Array[BakeValidator] = registry.get_all()
	assert_int(all.size()).is_equal(2)
	assert_bool(all.has(first)).is_true()
	assert_bool(all.has(second)).is_true()


## Mutating the returned array does not change the registry.
func test_get_all_returns_array_copy() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()
	registry.register("first", BakeValidator.new())

	var all: Array[BakeValidator] = registry.get_all()
	all.clear()

	assert_int(registry.get_all().size()).is_equal(1)


# --- Registration validation ---

## Registering a `null` validator is rejected.
func test_register_rejects_null_validator() -> void:
	var registry := ValidatorRegistry.new()

	registry.register("bad", null)

	assert_int(registry.get_all().size()).is_equal(0)
	assert_object(registry.get_validator("bad")).is_null()


## Registering an empty name is rejected.
func test_register_rejects_empty_name() -> void:
	var registry := ValidatorRegistry.new()

	registry.register("", BakeValidator.new())

	assert_int(registry.get_all().size()).is_equal(0)


## Registering a whitespace-only name is rejected.
func test_register_rejects_whitespace_name() -> void:
	var registry := ValidatorRegistry.new()

	registry.register("   ", BakeValidator.new())

	assert_int(registry.get_all().size()).is_equal(0)


## Surrounding whitespace is trimmed so registration and lookup use the same key.
func test_register_trims_surrounding_whitespace() -> void:
	var registry := ValidatorRegistry.new()
	var validator := BakeValidator.new()

	registry.register("  trimmed  ", validator)

	assert_object(registry.get_validator("trimmed")).is_equal(validator)
	assert_object(registry.get_validator("  trimmed  ")).is_null()


## Re-registering a name keeps the last validator (last registration wins).
func test_duplicate_registration_last_wins() -> void:
	var registry := ValidatorRegistry.new()
	var first := BakeValidator.new()
	var second := BakeValidator.new()

	registry.register("dup", first)
	registry.register("dup", second)

	assert_object(registry.get_validator("dup")).is_equal(second)
	assert_int(registry.get_all().size()).is_equal(1)


# --- Singleton lifecycle ---

## `get_registry()` creates an empty instance when the singleton was reset.
func test_get_registry_after_reset_returns_empty_instance() -> void:
	ValidatorRegistry.reset()

	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()

	assert_object(registry).is_not_null()
	assert_int(registry.get_all().size()).is_equal(0)


## `reset()` drops the singleton so a later `get_registry()` returns a fresh instance.
func test_reset_clears_singleton() -> void:
	var registry: ValidatorRegistry = ValidatorRegistry.get_registry()
	registry.register("first", BakeValidator.new())

	ValidatorRegistry.reset()
	var fresh: ValidatorRegistry = ValidatorRegistry.get_registry()

	assert_int(fresh.get_all().size()).is_equal(0)
	assert_bool(fresh != registry).is_true()
