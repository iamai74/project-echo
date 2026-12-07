## Central registry for named validators used by the Echo World Editor.
##
## The registry maps a validator name to a `BakeValidator`. It is a plain
## `RefCounted` object with no editor-only dependencies, so it can be
## instantiated and tested in headless mode.
##
## `ValidateStep` and `EditorValidation` both run the seven built-in validators
## followed by everything registered here, so a host validator reaches bake-time
## and pre-bake validation without an addon change. Host validators run after
## the built-ins; within the registered set the order is registration order.
@tool
class_name ValidatorRegistry
extends RefCounted


## Singleton registry instance managed by `init()` and `get_registry()`.
static var _instance: ValidatorRegistry = null

## Internal storage of explicitly registered validators, keyed by validator name.
var _validators: Dictionary[String, BakeValidator] = {}


## Register a validator under the given name.
##
## Surrounding whitespace is trimmed from `name` so registration and lookup use
## the same key. Returns immediately if `validator` is `null` or `name` is
## empty. If a validator is already registered under `name`, the existing one is
## overwritten with a warning (last registration wins).
func register(name: String, validator: BakeValidator) -> void:
	if validator == null:
		push_error("ValidatorRegistry: cannot register a null validator")
		return
	name = name.strip_edges()
	if name.is_empty():
		push_error("ValidatorRegistry: cannot register a validator with an empty name")
		return
	if _validators.has(name):
		push_warning(
			"ValidatorRegistry: validator '%s' is already registered; overwriting" % name
		)
	_validators[name] = validator


## Return the validator registered under the given name.
##
## Returns `null` when no validator is registered under `name`.
##
## Named `get_validator` rather than `get`: `Object.get(StringName) -> Variant`
## is a built-in method and cannot be overridden with an incompatible signature.
func get_validator(name: String) -> BakeValidator:
	return _validators.get(name, null)


## Return all explicitly registered validators.
##
## The returned array is a copy and may be freely modified by the caller. The
## validator objects themselves are shared with the registry.
func get_all() -> Array[BakeValidator]:
	return _validators.values()


## Initialise the validator registry.
##
## This replaces the current singleton instance with an empty one. The registry
## is created lazily by `get_registry()`, so this is mainly a test helper.
static func init() -> void:
	_instance = ValidatorRegistry.new()


## Return the singleton registry instance.
##
## The plugin and editor tools use this to query validators without needing to
## manage their own `ValidatorRegistry` instance. Before `init()` is called
## this returns an empty registry.
static func get_registry() -> ValidatorRegistry:
	if _instance == null:
		_instance = ValidatorRegistry.new()
	return _instance


## Drop the singleton instance.
##
## Tests call this between cases so one case cannot observe another case's
## registrations. The plugin does not reset the registry when it is disabled: a
## host bootstrapper registers its validators once and is not re-entered by an
## addon toggle, so keeping the registrations preserves the host's extension set.
static func reset() -> void:
	_instance = null
