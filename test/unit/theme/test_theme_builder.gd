## ThemeBuilder unit tests.
## Covers: default step wiring, fatal-report stopping, and context passthrough.
extends GdUnitTestSuite


class MockBuildStep:
	extends BuildStep
	
	var _id: StringName = &""
	var _can_run_with_errors: bool = true
	var _run_count: int = 0
	var _fatal_message: String = ""
	
	func _init(id: StringName) -> void:
		_id = id
	
	func get_id() -> StringName:
		return _id
	
	func run(context: ThemeBuildContext) -> ThemeBuildContext:
		_run_count += 1
		if not _fatal_message.is_empty():
			context.report.add_error(
				ThemeBuildIssue.new(
					ThemeBuildIssue.IssueType.UNKNOWN,
					ThemeBuildIssue.Severity.FATAL,
					_fatal_message
				)
			)
		return context
	
	func can_run_with_errors() -> bool:
		return _can_run_with_errors
	
	func get_run_count() -> int:
		return _run_count
	
	func set_fatal(message: String) -> void:
		_fatal_message = message
	
	func set_can_run_with_errors(value: bool) -> void:
		_can_run_with_errors = value


func _make_context() -> ThemeBuildContext:
	var context = ThemeBuildContext.new()
	context.theme_name = "test_theme"
	context.report = ThemeBuildReport.new()
	return context


func test_default_constructor_creates_expected_steps_in_order() -> void:
	var builder = ThemeBuilder.new()

	var step_ids: Array[StringName] = []
	for step in builder._steps:
		step_ids.append(step.get_id())

	assert_array(step_ids).contains_exactly([
		&"theme_assets_load",
		&"tileset_build",
		&"theme_save",
	])


func test_fatal_report_prevents_later_steps() -> void:
	var execution_log: Array[StringName] = []
	
	var step1 = MockBuildStep.new(&"step1")
	var step2 = MockBuildStep.new(&"step2")
	var step3 = MockBuildStep.new(&"step3")
	step2.set_fatal("Fatal error")
	
	var steps: Array[BuildStep] = [step1, step2, step3]
	var builder = ThemeBuilder.new()
	builder._steps = steps
	
	var context = _make_context()
	builder.run(context)
	
	assert_int(step1.get_run_count()).is_equal(1)
	assert_int(step2.get_run_count()).is_equal(1)
	assert_int(step3.get_run_count()).is_zero()
	assert_bool(context.report.has_fatal()).is_true()


func test_run_returns_same_context() -> void:
	var step = MockBuildStep.new(&"step")
	
	var steps: Array[BuildStep] = [step]
	var builder = ThemeBuilder.new()
	builder._steps = steps
	
	var context = _make_context()
	var returned = builder.run(context)
	
	assert_object(returned).is_equal(context)


func test_run_prints_errors_and_stops_when_step_cannot_run_with_errors() -> void:
	var step1 = MockBuildStep.new(&"step1")
	var step2 = MockBuildStep.new(&"step2")
	step2.set_can_run_with_errors(false)

	var steps: Array[BuildStep] = [step1, step2]
	var builder = ThemeBuilder.new()
	builder._steps = steps

	var context = _make_context()
	builder.run(context)

	assert_int(step1.get_run_count()).is_equal(1)
	assert_int(step2.get_run_count()).is_zero()


func test_print_errors_with_null_report() -> void:
	var builder = ThemeBuilder.new()
	var context = ThemeBuildContext.new()
	context.theme_name = "test_theme"
	context.report = null

	builder._print_errors(context)

	assert_object(context).is_not_null()


func test_print_errors_with_report_without_issues() -> void:
	var builder = ThemeBuilder.new()
	var context = _make_context()

	builder._print_errors(context)

	assert_bool(context.report.has_issues()).is_false()
