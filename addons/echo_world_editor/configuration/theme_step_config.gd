## Static configuration for the default theme bake step.
##
## The host bootstrapper populates this before any bake runs. Each
## `ApplyDefaultThemeStep` reads these values at execution time when its own
## `@export` fields are empty, so a step constructed before the bootstrapper
## ran still honours the host settings. This keeps the addon free of host
## references while allowing the host to inject its theme applyer and default
## theme path once at startup.
class_name ThemeStepConfig
extends RefCounted

## Host-provided theme application hook.
## Expected signature: `func(room: Node, theme_path: String, room_data: RoomData) -> void`.
static var theme_applyer: Callable = Callable()

## Host default theme resource path.
static var default_theme_path: String = ""
