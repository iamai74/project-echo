# gdlint:ignore=max-public-methods
@warning_ignore_start("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
## EchoWorldEditorPlugin unit tests.
##
## EditorPlugin is a virtual class: `EchoWorldEditorPlugin.new()` returns null
## outside the running editor, so the plugin cannot be constructed by the
## headless GdUnit4 suite. To exercise its headless-safe GDScript logic, these
## tests build a test-only copy of the real plugin.gd source with its base
## changed from EditorPlugin to Node and its editor-only members stubbed. The
## copy runs the same statements as the production script, including the
## CoverageRecorder calls the coverage runner inserts into it.
extends GdUnitTestSuite

const PLUGIN_SCRIPT_PATH := "res://addons/echo_world_editor/plugin.gd"

const EDITOR_STUBS := """
signal scene_changed(scene_root: Node)
signal scene_closed(filepath: String)

func get_editor_interface() -> EditorInterface:
	return null

func add_dock(_dock: Control, _slot: int = 0) -> void:
	pass

func remove_dock(_dock: Control) -> void:
	pass

func update_overlays() -> void:
	pass
"""

var _plugin_script: GDScript = null


func before_test() -> void:
	BrushRegistry.init()
	_plugin_script = _build_headless_plugin_script()


func after_test() -> void:
	BrushRegistry.reset()
	_plugin_script = null


# --- Brush registry lifecycle the plugin drives -------------------------

## init() registers the five built-in brush types.
func test_registry_init_registers_five_types() -> void:
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_object(registry).is_not_null()
	assert_int(registry.get_registered_type_count()).is_equal(5)


## init() is idempotent: calling it twice still yields exactly five types.
func test_registry_init_is_idempotent() -> void:
	BrushRegistry.init()
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_int(registry.get_registered_type_count()).is_equal(5)

	BrushRegistry.init()
	registry = BrushRegistry.get_registry()

	assert_int(registry.get_registered_type_count()).is_equal(5)
	assert_str(registry.get_descriptor(SemanticBrush.BrushType.PLATFORM).display_name).is_equal(
		"Platform Brush"
	)


## reset() drops the singleton so a fresh get_registry() starts empty.
func test_registry_reset_drops_singleton() -> void:
	BrushRegistry.reset()
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_int(registry.get_registered_type_count()).is_equal(0)


## init() after reset() re-registers the five built-in types.
func test_registry_init_after_reset_re_registers() -> void:
	BrushRegistry.reset()
	BrushRegistry.init()
	var registry: BrushRegistry = BrushRegistry.get_registry()

	assert_int(registry.get_registered_type_count()).is_equal(5)
	assert_bool(registry.has_descriptor(SemanticBrush.BrushType.MARKER)).is_true()


# --- is_validation_safe_to_bake() ---------------------------------------

## With no adapter the bake gate is open (no validation has run).
func test_is_validation_safe_to_bake_no_adapter_returns_true() -> void:
	var plugin: Variant = _new_plugin()

	assert_bool(plugin.is_validation_safe_to_bake()).is_true()


## With an adapter and no adapted issues the bake gate stays open.
func test_is_validation_safe_to_bake_with_adapter_no_issues_returns_true() -> void:
	var plugin: Variant = _new_plugin()
	plugin._validation_adapter = ValidationAdapter.new()
	var empty: Array[ValidationIssue] = []
	plugin._last_adapted_issues = empty

	assert_bool(plugin.is_validation_safe_to_bake()).is_true()


## An adapted ERROR issue closes the bake gate.
func test_is_validation_safe_to_bake_with_error_returns_false() -> void:
	var plugin: Variant = _new_plugin()
	plugin._validation_adapter = ValidationAdapter.new()
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.SEMANTIC_CONFLICT,
				BakeIssue.Severity.ERROR,
				"Overlap at (1, 2)",
				Vector2i(1, 2)
			)
		)
	]
	plugin._last_adapted_issues = issues

	assert_bool(plugin.is_validation_safe_to_bake()).is_false()


# --- _flatten_report_issues() -------------------------------------------

## Flattens each IssueType bucket of a BakeReport into one BakeIssue array.
func test_flatten_report_issues_flattens_dictionary() -> void:
	var plugin: Variant = _new_plugin()
	var report := BakeReport.new()
	var issues: Array[BakeIssue] = [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		),
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_OVERLAP,
			BakeIssue.Severity.ERROR,
			"Overlap cells of types PLATFORM and WALL",
			Vector2i(3, 4)
		),
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.WARNING,
			"BRUSH WALL is not grid aligned at (5, 6)",
			Vector2i(5, 6)
		),
	]
	for issue in issues:
		report.add_issue(issue)

	var flattened: Array[BakeIssue] = plugin._flatten_report_issues(report)

	assert_int(flattened.size()).is_equal(3)
	for issue in issues:
		assert_array(flattened).contains([issue])


## An empty report flattens to an empty array.
func test_flatten_report_issues_empty_report() -> void:
	var plugin: Variant = _new_plugin()

	assert_array(plugin._flatten_report_issues(BakeReport.new())).is_empty()


# --- _adapt_issues() null-safe guards -----------------------------------

## No adapter: returns an empty array even when a context exists.
func test_adapt_issues_returns_empty_when_adapter_unavailable() -> void:
	var plugin: Variant = _new_plugin()
	plugin._validation_adapter = null
	plugin.context = EditorContext.new()

	assert_array(plugin._adapt_issues(_make_issues())).is_empty()


## No context: returns an empty array even when an adapter exists.
func test_adapt_issues_returns_empty_when_context_unavailable() -> void:
	var plugin: Variant = _new_plugin()
	plugin._validation_adapter = ValidationAdapter.new()
	plugin.context = null

	assert_array(plugin._adapt_issues(_make_issues())).is_empty()


## With both available the raw issues are adapted for the dock.
func test_adapt_issues_adapts_with_adapter_and_context() -> void:
	var plugin: Variant = _new_plugin()
	plugin._validation_adapter = ValidationAdapter.new()
	var root = auto_free(Node2D.new())
	var brush = auto_free(PlatformBrush.new())
	brush.position = Vector2(32.0, 64.0)
	root.add_child(brush)
	var context := EditorContext.new()
	context.current_scene_root = root
	plugin.context = context

	var adapted: Array[ValidationIssue] = plugin._adapt_issues(_make_issues())

	assert_int(adapted.size()).is_equal(1)
	assert_bool(adapted[0].is_navigable).is_true()
	assert_object(adapted[0].target_node).is_equal(brush)


# --- Helpers -------------------------------------------------------------

## Build a headless copy of the real plugin script.
func _build_headless_plugin_script() -> GDScript:
	var source := FileAccess.get_file_as_string(PLUGIN_SCRIPT_PATH)
	source = source.replace("class_name EchoWorldEditorPlugin", "")
	source = source.replace("extends EditorPlugin", "extends Node")
	source = source.replace("extends Node", "extends Node\n" + EDITOR_STUBS)
	if not source.contains("extends Node\n" + EDITOR_STUBS):
		push_error("plugin.gd no longer extends EditorPlugin; update the headless harness")

	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessEchoWorldEditorPlugin.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless plugin harness: %s" % error)
	return script


## Instantiate the headless plugin copy and register it for cleanup.
func _new_plugin() -> Variant:
	return auto_free(_plugin_script.call("new"))


## One raw issue matching the platform brush used in the adapt test.
func _make_issues() -> Array[BakeIssue]:
	return [
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"BRUSH PLATFORM is not grid aligned at (1, 2)",
			Vector2i(1, 2)
		)
	]
@warning_ignore_restore("inferred_declaration", "unsafe_method_access", "unsafe_property_access")
