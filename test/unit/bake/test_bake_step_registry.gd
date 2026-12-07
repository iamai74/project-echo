## BakeStepRegistry unit tests.
## Covers: register, get_step, ordered steps by after/before constraints and
## registration order, duplicate registration overwrite, invalid input rejection
## and reset.
##
## The registry is a static singleton. Each test starts from a fresh `init()`
## and drops the singleton afterwards so test order cannot affect the result.
extends GdUnitTestSuite


class MockBakeStep:
	extends BakeStep
	var id: StringName = &""

	func get_id() -> StringName:
		return id


	func _init(step_id: StringName) -> void:
		id = step_id


func before_test() -> void:
	BakeStepRegistry.init()


func after_test() -> void:
	BakeStepRegistry.reset()


func _make_step(step_id: StringName) -> MockBakeStep:
	return MockBakeStep.new(step_id)


func _ids(steps: Array) -> Array:
	var ids: Array = []
	for step in steps:
		ids.append(step.get_id())
	return ids


# --- Registration and lookup ---

func test_register_and_get_step() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	var step := _make_step(&"my_step")

	registry.register(&"my_step", step)

	assert_object(registry.get_step(&"my_step")).is_not_null()
	assert_bool(registry.get_step(&"my_step") == step).is_true()


func test_get_step_returns_null_for_unknown_id() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()

	assert_object(registry.get_step(&"missing")).is_null()


func test_register_rejects_null_step() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()

	await assert_error(func() -> void: registry.register(&"my_step", null)) \
		.is_push_error("BakeStepRegistry: cannot register a null step")
	assert_object(registry.get_step(&"my_step")).is_null()


func test_register_rejects_empty_id() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()

	await assert_error(func() -> void: registry.register(&"", _make_step(&""))) \
		.is_push_error("BakeStepRegistry: cannot register a step with an empty id")
	assert_int(registry.get_ordered_steps().size()).is_zero()


# --- Ordering ---

func test_get_ordered_steps_uses_registration_order_without_constraints() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"))
	registry.register(&"b", _make_step(&"b"))
	registry.register(&"c", _make_step(&"c"))

	assert_array(_ids(registry.get_ordered_steps())).is_equal([&"a", &"b", &"c"])


func test_get_ordered_steps_respects_after_constraint() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"))
	registry.register(&"b", _make_step(&"b"))
	registry.register(&"c", _make_step(&"c"), &"a")

	assert_array(_ids(registry.get_ordered_steps())).is_equal([&"a", &"b", &"c"])


func test_get_ordered_steps_respects_before_constraint() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"c", _make_step(&"c"))
	registry.register(&"b", _make_step(&"b"), &"", &"c")

	assert_array(_ids(registry.get_ordered_steps())).is_equal([&"b", &"c"])


func test_get_ordered_steps_respects_after_and_before_constraints_together() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"z", _make_step(&"z"), &"a", &"m")
	registry.register(&"m", _make_step(&"m"))
	registry.register(&"a", _make_step(&"a"))

	assert_array(_ids(registry.get_ordered_steps())).is_equal([&"a", &"z", &"m"])


func test_get_ordered_steps_reports_unknown_after_constraint() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"), &"missing")

	# Arrays are shared with the lambda, so the resolved order escapes the call.
	var captured: Array = []
	var order := func() -> void: captured.append_array(_ids(registry.get_ordered_steps()))
	await assert_error(order).is_push_warning(
		(
			"BakeStepRegistry: step 'a' declares after = 'missing', which is not a registered "
			+ "step id; the constraint is ignored"
		)
	)

	assert_array(captured).is_equal([&"a"])


func test_get_ordered_steps_reports_unknown_before_constraint() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"), &"", &"missing")

	var captured: Array = []
	var order := func() -> void: captured.append_array(_ids(registry.get_ordered_steps()))
	await assert_error(order).is_push_warning(
		(
			"BakeStepRegistry: step 'a' declares before = 'missing', which is not a registered "
			+ "step id; the constraint is ignored"
		)
	)

	assert_array(captured).is_equal([&"a"])


# --- Cycles ---

func test_constraint_cycle_falls_back_to_registration_order() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"), &"b")
	registry.register(&"b", _make_step(&"b"), &"a")

	assert_array(_ids(registry.get_ordered_steps())).is_equal([&"a", &"b"])


# --- Duplicate registration ---

func test_duplicate_registration_warns_and_overwrites() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	var first := _make_step(&"s")
	var second := _make_step(&"s")

	registry.register(&"s", first)

	await assert_error(func() -> void: registry.register(&"s", second)) \
		.is_push_warning("BakeStepRegistry: step 's' is already registered; overwriting")
	assert_bool(registry.get_step(&"s") == second).is_true()


# --- Reset ---

func test_reset_clears_registrations() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"))

	BakeStepRegistry.reset()

	assert_int(BakeStepRegistry.get_registry().get_ordered_steps().size()).is_zero()
	assert_object(BakeStepRegistry.get_registry().get_step(&"a")).is_null()


func test_init_replaces_singleton_instance() -> void:
	var registry: BakeStepRegistry = BakeStepRegistry.get_registry()
	registry.register(&"a", _make_step(&"a"))

	BakeStepRegistry.init()

	assert_int(BakeStepRegistry.get_registry().get_ordered_steps().size()).is_zero()
