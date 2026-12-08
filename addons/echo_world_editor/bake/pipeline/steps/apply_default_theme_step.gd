class_name ApplyDefaultThemeStep
extends BakeStep

const ThemeStepConfigScript = preload(
	"res://addons/echo_world_editor/configuration/theme_step_config.gd"
)

# Host theme path. The addon ships no default host path; the host injects a
# path and a theme_applyer hook to configure theme application.
@export var default_theme_path: String = ""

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

	var theme_path := _resolve_theme_path()
	if theme_path.is_empty():
		context.report.add_warning(_warning(
			BakeIssue.IssueType.UNKNOWN,
			"No default theme path configured; skipping theme application"
		))
		return context

	var applyer := _resolve_theme_applyer()
	if not applyer.is_valid():
		context.report.add_warning(_warning(
			BakeIssue.IssueType.UNKNOWN,
			"Theme applyer is not configured; skipping theme application"
		))
		return context

	applyer.call(context.runtime_room, theme_path, context.runtime_room_data)
	return context


## Resolve the theme path from the step field or, when it is empty, from the
## host-injected static config.
##
## Resolving at run time, not construction time, keeps the host fallback valid
## for steps the default pipeline built before the host bootstrapper ran.
func _resolve_theme_path() -> String:
	if not default_theme_path.is_empty():
		return default_theme_path
	return ThemeStepConfigScript.default_theme_path


func _resolve_theme_applyer() -> Callable:
	if theme_applyer.is_valid():
		return theme_applyer
	return ThemeStepConfigScript.theme_applyer


func _error(issue_type: BakeIssue.IssueType, message: String) -> BakeIssue:
	return BakeIssue.new(issue_type, BakeIssue.Severity.FATAL, message, Vector2i.ZERO)


func _warning(issue_type: BakeIssue.IssueType, message: String) -> BakeIssue:
	return BakeIssue.new(issue_type, BakeIssue.Severity.WARNING, message, Vector2i.ZERO)
