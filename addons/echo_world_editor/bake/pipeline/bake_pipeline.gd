class_name BakePipeline
extends RefCounted

var _steps: Array[BakeStep] = []


func _init(custom_steps: Array[BakeStep] = []) -> void:
	if custom_steps.is_empty():
		var collector = _create_brush_collector()
		_steps = [
			CollectBrushesStep.new(collector),
			InitSemanticDataStep.new(),
			BakeSemanticLayerStep.new(BakeProcessorRegistry.create_default()),
			PostProcessStep.new(),
			BakeMarkersStep.new(),
			BakeConnectionsStep.new(),
			ValidateStep.new(),
			BuildRuntimeRoomStep.new(),
			ApplyDefaultThemeStep.new(),
			SaveRoomDataStep.new()
		]
		_steps.append_array(BakeStepRegistry.get_registry().get_ordered_steps())
	else:
		_steps = custom_steps


func run(context: RoomBakeContext) -> RoomBakeContext:
	for step in _steps:
		if context.report.is_has_fatal():
			_print_errors(context)
			break
		if !step.can_run_with_errors():
			_print_errors(context)
			break
		step.run(context)
	return context


func _create_brush_collector() -> BrushCollector:
	var brush_collector = BrushCollector.new()
	return brush_collector


func _print_errors(context: RoomBakeContext) -> void:
	print("====== BAKE ISSUES ======")
	if context.report == null:
		print("Report is nil")
		return
	if !context.report.is_has_issues():
		print("Issues no found")
	else:
		var all_issues = context.report.get_all_issues()
		var keys = all_issues.keys() as Array[BakeIssue.IssueType]
		for key in keys:
			var issues = all_issues[key] as Array[BakeIssue]
			print(BakeIssue.IssueType.keys()[key])
			for issue in issues:
				var severity = BakeIssue.Severity.keys()[issue.severity]
				print(severity, " ", issue.message, " ", issue.position)
