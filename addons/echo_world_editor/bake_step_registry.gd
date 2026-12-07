## Central registry for additive, ordered bake step registration.
##
## The registry maps a stable step id to a `BakeStep`. Steps are ordered by
## `after`/`before` constraints, then by registration order. It is a plain
## `RefCounted` object with no editor-only dependencies, so it can be
## instantiated and tested in headless mode.
##
## The registry is additive: `BakePipeline` appends the registered steps after
## its built-in steps, so a registered step runs after `SaveRoomDataStep` and
## cannot change the saved artifacts. A host step that must run inside the
## built-in sequence needs an explicit `BakePipeline.new(custom_steps)`.
## Constraints can only reference steps registered here; the built-in step ids
## (`collect_brushes`, `validate`, `save_room_data`, ...) are not registered and
## are reported as unknown.
@tool
class_name BakeStepRegistry
extends RefCounted

## Singleton registry instance managed by `init()` and `get_registry()`.
static var _instance: BakeStepRegistry = null

## Internal storage of explicitly registered steps, keyed by step id.
var _steps: Dictionary[StringName, BakeStep] = {}

## Internal storage of the registration order, oldest first.
var _registration_order: Array[StringName] = []

## Internal storage of the `after` constraint per step id.
var _after: Dictionary[StringName, StringName] = {}

## Internal storage of the `before` constraint per step id.
var _before: Dictionary[StringName, StringName] = {}


## Register a step under the given id.
##
## `after` and `before` constrain the step's position relative to other
## registered steps: a step registered with `after = X` is placed after the
## step registered under `X`, and a step registered with `before = Y` is
## placed before the step registered under `Y`. Only ids registered here can be
## referenced; a constraint that points at an unknown id is ignored and
## reported with a warning when `get_ordered_steps()` resolves the order
## (registration order is not guaranteed, so the check cannot run here).
##
## If a step is already registered under `id`, the existing one is overwritten
## with a warning (last registration wins) and the step moves to the end of the
## registration order.
func register(
	id: StringName,
	step: BakeStep,
	after: StringName = &"",
	before: StringName = &""
) -> void:
	if step == null:
		push_error("BakeStepRegistry: cannot register a null step")
		return
	if id == &"":
		push_error("BakeStepRegistry: cannot register a step with an empty id")
		return
	if _steps.has(id):
		push_warning(
			"BakeStepRegistry: step '%s' is already registered; overwriting" % id
		)
		_registration_order.erase(id)
	_steps[id] = step
	_registration_order.append(id)
	_after[id] = after
	_before[id] = before


## Return the step registered under the given id.
##
## Returns `null` when no step is registered under `id`.
func get_step(id: StringName) -> BakeStep:
	return _steps.get(id, null)


## Return all registered steps in pipeline order.
##
## Ordering is determined by `after`/`before` constraints first, then by
## registration order. Steps involved in a constraint cycle are placed in
## registration order to avoid deadlocking the sort.
func get_ordered_steps() -> Array[BakeStep]:
	var ids := _registration_order.duplicate()
	var in_degree: Dictionary = {}
	var dependents: Dictionary = {}
	for id in ids:
		in_degree[id] = 0
		dependents[id] = []
	for id in ids:
		var after := _after.get(id, &"")
		var before := _before.get(id, &"")
		if after != &"" and after != id:
			if _steps.has(after):
				dependents[after].append(id)
				in_degree[id] += 1
			else:
				_warn_unknown_constraint(id, &"after", after)
		if before != &"" and before != id:
			if _steps.has(before):
				dependents[id].append(before)
				in_degree[before] += 1
			else:
				_warn_unknown_constraint(id, &"before", before)
	var remaining := ids.duplicate()
	var result: Array[BakeStep] = []
	while not remaining.is_empty():
		var next := &""
		for id in remaining:
			if in_degree[id] == 0:
				next = id
				break
		if next == &"":
			# Cycle: break by taking the oldest remaining step.
			next = remaining[0]
		result.append(_steps[next])
		remaining.erase(next)
		for dependent in dependents[next]:
			in_degree[dependent] -= 1
	return result


## Warn about a constraint that points at a step id this registry does not know.
func _warn_unknown_constraint(id: StringName, kind: StringName, target: StringName) -> void:
	push_warning(
		(
			"BakeStepRegistry: step '%s' declares %s = '%s', which is not a registered step id; "
			+ "the constraint is ignored"
		)
		% [id, kind, target]
	)


## Initialise the bake step registry.
##
## This replaces the current singleton instance with an empty one. The registry
## is created lazily by `get_registry()`, so this is mainly a test helper; it is
## safe to call more than once.
static func init() -> void:
	_instance = BakeStepRegistry.new()


## Return the singleton registry instance.
##
## The plugin and editor tools use this to query steps without needing to
## manage their own `BakeStepRegistry` instance. Before `init()` is called
## this returns an empty registry.
static func get_registry() -> BakeStepRegistry:
	if _instance == null:
		_instance = BakeStepRegistry.new()
	return _instance


## Drop the singleton instance.
##
## Tests call this between cases so one case cannot observe another case's
## registrations. The plugin does not reset the registry when it is disabled: a
## host bootstrapper registers its steps once and is not re-entered by an addon
## toggle, so keeping the registrations preserves the host's extension set.
static func reset() -> void:
	_instance = null
