class_name ApplyDefaultThemeStep
extends BakeStep

# Default theme path. Override to configure a different theme.
const DEFAULT_THEME_PATH := "res://resources/themes/default/default_theme.tres"

@export var default_theme_path: String = DEFAULT_THEME_PATH

## Host-provided theme application hook. The addon cannot reference a host
## theme applyer, so the host injects one. Expected signature:
## `func(room: Node, theme_path: String, room_data: RoomData) -> void`.
## When unset, the step records a warning and leaves the room unthemed.
var theme_applyer: Callable = Callable()


func get_id() -> StringName:
	return &"apply_default_theme"


func get_display_name() -> String:
	return "ApplyDefaultThemeStep"


func run(context: RoomBakeContext) -> RoomBakeContext:
	if context.runtime_room == null:
		context.report.add_error(_error(
			BakeIssue.IssueType.SEVERE_DATA_LOSS,
			"Runtime room node is null, cannot apply theme"
		))
		return context

	if context.runtime_room_data == null:
		context.report.add_error(_error(
			BakeIssue.IssueType.SEVERE_DATA_LOSS,
			"Runtime room data is null, cannot apply theme"
		))
		return context

	if default_theme_path.is_empty():
		context.report.add_warning(_warning(
			BakeIssue.IssueType.UNKNOWN,
			"No default theme path configured; skipping theme application"
		))
		return context

	if not theme_applyer.is_valid():
		context.report.add_warning(_warning(
			BakeIssue.IssueType.UNKNOWN,
			"Theme applyer is not configured; skipping theme application"
		))
		return context

	theme_applyer.call(context.runtime_room, default_theme_path, context.runtime_room_data)
	return context


func _error(issue_type: BakeIssue.IssueType, message: String) -> BakeIssue:
	return BakeIssue.new(issue_type, BakeIssue.Severity.FATAL, message, Vector2i.ZERO)


func _warning(issue_type: BakeIssue.IssueType, message: String) -> BakeIssue:
	return BakeIssue.new(issue_type, BakeIssue.Severity.WARNING, message, Vector2i.ZERO)
