# gdlint:ignore=max-public-methods
## EditorDock validation panel tests.
##
## Verifies the dock scene authors the validation results panel with the
## correct nodes, signal wiring, and default state. Live-dock behaviour
## (set_validation_issues, row rendering, signal emission) requires an
## EditorDock instance, which cannot be constructed headless; those tests
## follow the project's @_do_skip convention.
extends GdUnitTestSuite

const DOCK_SCENE_PATH: String = "res://addons/echo_world_editor/ui/editor_dock.tscn"

## One-shot callback to record that revalidate_requested was emitted.
var _revalidate_emitted: bool = false

## Captures the navigation issue from the signal for navigation tests.
var _nav_issue: ValidationIssue = null


# --- Scene authoring (headless-testable) -------------------------------

## The validation results panel node is a VBoxContainer authored under
## the dock's main VBoxContainer.
func test_scene_has_validation_results_container() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="validation_results" type="VBoxContainer" parent="VBoxContainer"]'
	assert_bool(scene_text.contains(declaration)).is_true()


## The validation results container defaults to hidden, matching the dock's
## initial "no scene" state.
func test_validation_results_defaults_hidden() -> void:
	var block := _node_block(_load_scene_text(), "validation_results")
	assert_bool(block.contains("visible = false")).is_true()


## The counts label is authored inside the validation header.
func test_scene_has_validation_counts_label() -> void:
	var scene_text := _load_scene_text()
	var declaration := (
		'[node name="validation_counts_label" type="Label" '
		+ 'parent="VBoxContainer/validation_results/validation_header"]'
	)
	assert_bool(scene_text.contains(declaration)).is_true()


## The safe-to-bake label is authored inside the validation header.
func test_scene_has_safe_to_bake_label() -> void:
	var scene_text := _load_scene_text()
	var declaration := (
		'[node name="validation_safe_to_bake_label" type="Label" '
		+ 'parent="VBoxContainer/validation_results/validation_header"]'
	)
	assert_bool(scene_text.contains(declaration)).is_true()


## The issue list is a VBoxContainer inside a ScrollContainer for scrolling.
func test_scene_has_validation_issue_list() -> void:
	var scene_text := _load_scene_text()
	var declaration := (
		'[node name="validation_issue_list" type="VBoxContainer" '
		+ 'parent="VBoxContainer/validation_results/validation_scroll_container"]'
	)
	assert_bool(scene_text.contains(declaration)).is_true()


## The empty-state label is authored with "No validation issues" text and
## defaults to hidden.
func test_scene_has_validation_empty_label() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="validation_empty_label" type="Label" parent="VBoxContainer/validation_results"]'
	assert_bool(scene_text.contains(declaration)).is_true()
	var block := _node_block(scene_text, "validation_empty_label")
	assert_bool(block.contains('text = "No validation issues"')).is_true()
	assert_bool(block.contains("visible = false")).is_true()


## The revalidate button is authored inside the validation results panel.
func test_scene_has_revalidate_button() -> void:
	var scene_text := _load_scene_text()
	var declaration := '[node name="validation_revalidate_button" type="Button" parent="VBoxContainer/validation_results"]'
	assert_bool(scene_text.contains(declaration)).is_true()


## The scroll container has a minimum height so the panel is usable even
## with few issues.
func test_scroll_container_has_minimum_height() -> void:
	var block := _node_block(_load_scene_text(), "validation_scroll_container")
	assert_bool(block.contains("custom_minimum_size")).is_true()


# --- Dock script constants and signals (headless-testable) -------------

## The dock exposes node-path constants for every validation panel node.
func test_dock_has_validation_node_path_constants() -> void:
	var constants := [
		"VALIDATION_RESULTS_PATH",
		"VALIDATION_HEADER_PATH",
		"VALIDATION_COUNTS_LABEL_PATH",
		"VALIDATION_SAFE_TO_BAKE_LABEL_PATH",
		"VALIDATION_SCROLL_CONTAINER_PATH",
		"VALIDATION_ISSUE_LIST_PATH",
		"VALIDATION_EMPTY_LABEL_PATH",
		"VALIDATION_REVALIDATE_BUTTON_PATH",
	]
	for constant in constants:
		assert_bool(
			_has_constant(constant)
		). override_failure_message("dock missing constant %s" % constant)


## The dock declares a revalidate_requested signal for the Revalidate button.
func test_dock_has_revalidate_requested_signal() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var signals: Array[Dictionary] = script.get_script_signal_list()
	var found: bool = false
	for sig in signals:
		if sig["name"] == "revalidate_requested":
			found = true
			break
	assert_bool(found).is_true()


## The dock declares a navigation_requested signal for Go button navigation.
func test_dock_has_navigation_requested_signal() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var signals: Array[Dictionary] = script.get_script_signal_list()
	var found: bool = false
	for sig in signals:
		if sig["name"] == "navigation_requested":
			found = true
			break
	assert_bool(found).is_true()


## The dock has a _sort_validation_issues static method for ordering issues.
func test_dock_has_sort_comparator() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var methods: Array[Dictionary] = script.get_script_method_list()
	var found: bool = false
	for method in methods:
		if method["name"] == "_sort_validation_issues":
			found = true
			break
	assert_bool(found).is_true()


# --- Sort comparator behaviour (headless-testable) --------------------

## FATAL sorts before ERROR.
func test_sort_fatal_before_error() -> void:
	var fatal := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.BAKE_FAILED,
			BakeIssue.Severity.FATAL,
			"fatal message",
			Vector2i(0, 0)
		)
	)
	var error := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"error message",
			Vector2i(0, 0)
		)
	)
	assert_bool(EchoWorldEditorDock._sort_validation_issues(fatal, error)).is_true()
	assert_bool(EchoWorldEditorDock._sort_validation_issues(error, fatal)).is_false()


## ERROR sorts before WARNING.
func test_sort_error_before_warning() -> void:
	var error := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"error message",
			Vector2i(0, 0)
		)
	)
	var warning := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.WARNING,
			"warning message",
			Vector2i(0, 0)
		)
	)
	assert_bool(EchoWorldEditorDock._sort_validation_issues(error, warning)).is_true()
	assert_bool(EchoWorldEditorDock._sort_validation_issues(warning, error)).is_false()


## Same severity, lower y comes first.
func test_sort_lower_y_first() -> void:
	var a := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"msg",
			Vector2i(5, 1)
		)
	)
	var b := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"msg",
			Vector2i(5, 2)
		)
	)
	assert_bool(EchoWorldEditorDock._sort_validation_issues(a, b)).is_true()


## Same severity and y, lower x comes first.
func test_sort_lower_x_first() -> void:
	var a := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"msg",
			Vector2i(1, 3)
		)
	)
	var b := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"msg",
			Vector2i(5, 3)
		)
	)
	assert_bool(EchoWorldEditorDock._sort_validation_issues(a, b)).is_true()


## Same severity and position, message is the tie-breaker.
func test_sort_message_tie_breaker() -> void:
	var a := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"aaa",
			Vector2i(0, 0)
		)
	)
	var b := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.UNKNOWN,
			BakeIssue.Severity.ERROR,
			"zzz",
			Vector2i(0, 0)
		)
	)
	assert_bool(EchoWorldEditorDock._sort_validation_issues(a, b)).is_true()


# --- Live dock validation behaviour (skipped, Editor-only) -------------

## set_validation_issues with an empty array hides the status label and shows
## the empty state while an authoring scene is open.
func test_set_validation_issues_empty_clears_panel(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	dock.set_context(context)

	dock.set_validation_issues([])

	var status_label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_STATUS_LABEL_PATH
	)
	assert_bool(status_label.visible).is_false()
	var empty_label: Label = dock.get_node_or_null(EchoWorldEditorDock.VALIDATION_EMPTY_LABEL_PATH)
	assert_bool(empty_label.visible).is_true()


## set_validation_issues with issues renders one row per issue, shows the
## status label and validation results panel, and hides the empty-state label.
func test_set_validation_issues_renders_rows(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	dock.set_context(context)

	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"BRUSH PLATFORM is not a valid brush",
				Vector2i(1, 2)
			)
		),
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.UNKNOWN,
				BakeIssue.Severity.WARNING,
				"Some minor concern",
				Vector2i(0, 0)
			)
		),
	]

	dock.set_validation_issues(issues)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	assert_int(issue_list.get_child_count()).is_equal(2)

	var status_label: Label = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_STATUS_LABEL_PATH
	)
	assert_bool(status_label.visible).is_true()

	var empty_label: Label = dock.get_node_or_null(EchoWorldEditorDock.VALIDATION_EMPTY_LABEL_PATH)
	assert_bool(empty_label.visible).is_false()


## Each issue row contains a ColorRect (severity chip), severity label,
## message label, position label, and a Go button.
func test_issue_row_has_expected_children(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())

	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Test error",
				Vector2i(1, 1)
			)
		),
	]

	dock.set_validation_issues(issues)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	var row: Control = issue_list.get_child(0)

	var child_types: PackedStringArray = PackedStringArray()
	for child in row.get_children():
		child_types.append(child.get_class())

	assert_bool(child_types.has("ColorRect")).is_true()
	assert_int(child_types.count("Label")).is_equal(3)
	assert_bool(child_types.has("Button")).is_true()


## The Go button on a navigable issue is visible; on a non-navigable issue
## it is hidden.
func test_go_button_visibility_matches_navigability(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true

	dock.set_context(context)

	# A PLATFORM cell issue is non-navigable (cell-level prefix).
	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_OVERLAP,
				BakeIssue.Severity.ERROR,
				"PLATFORM cell is duplicated",
				Vector2i(1, 1)
			)
		),
	]

	dock.set_validation_issues(issues)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	var row: Control = issue_list.get_child(0)
	var go_button: Button = null
	for child in row.get_children():
		if child is Button:
			go_button = child
			break

	assert_object(go_button).is_not_null()
	assert_bool(go_button.visible).is_false()


## Pressing the Revalidate button emits revalidate_requested.
func test_revalidate_button_emits_signal(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	_revalidate_emitted = false
	dock.revalidate_requested.connect(_on_test_revalidate.bind(), CONNECT_ONE_SHOT)

	var button: Button = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_REVALIDATE_BUTTON_PATH
	)
	button.pressed.emit()

	assert_bool(_revalidate_emitted).is_true()


## Pressing a Go button on a navigable issue emits navigation_requested
## with the corresponding ValidationIssue.
func test_go_button_emits_navigation_signal(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	_nav_issue = null
	dock.navigation_requested.connect(_capture_nav_issue.bind(), CONNECT_ONE_SHOT)

	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_INVALID,
				BakeIssue.Severity.ERROR,
				"Test error",
				Vector2i(1, 1)
			)
		),
	]

	dock.set_validation_issues(issues)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	var row: Control = issue_list.get_child(0)
	var go_button: Button = null
	for child in row.get_children():
		if child is Button:
			go_button = child
			break

	go_button.pressed.emit()

	assert_object(_nav_issue).is_not_null()
	assert_str(_nav_issue.message).is_equal("Test error")


# --- Navigation structure (headless-testable) -------------------------

## The dock exposes a set_editor_interface method for the plugin to pass in
## the EditorInterface.
func test_dock_has_set_editor_interface_method() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var methods: Array[Dictionary] = script.get_script_method_list()
	var found: bool = false
	for method in methods:
		if method["name"] == "set_editor_interface":
			found = true
			break
	assert_bool(found).is_true()


## The dock has a _handle_navigation method for navigating to issues.
func test_dock_has_handle_navigation_method() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var methods: Array[Dictionary] = script.get_script_method_list()
	var found: bool = false
	for method in methods:
		if method["name"] == "_handle_navigation":
			found = true
			break
	assert_bool(found).is_true()


## The dock has a _center_2d_viewport helper for viewport centring.
func test_dock_has_center_2d_viewport_method() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var methods: Array[Dictionary] = script.get_script_method_list()
	var found: bool = false
	for method in methods:
		if method["name"] == "_center_2d_viewport":
			found = true
			break
	assert_bool(found).is_true()


## The dock has a _get_cell_center helper for grid-to-pixel conversion.
func test_dock_has_get_cell_center_method() -> void:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	var methods: Array[Dictionary] = script.get_script_method_list()
	var found: bool = false
	for method in methods:
		if method["name"] == "_get_cell_center":
			found = true
			break
	assert_bool(found).is_true()


# --- Navigation behaviour (skipped, Editor-only) ----------------------

## Calling _handle_navigation with a valid target node selects that node
## and centres the viewport on the issue cell.
func test_handle_navigation_selects_target_and_centres_viewport(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	dock.set_context(context)

	var target_node := Node2D.new()
	var issue := ValidationIssue.new(
		BakeIssue.new(
			BakeIssue.IssueType.BRUSH_INVALID,
			BakeIssue.Severity.ERROR,
			"Test error",
			Vector2i(5, 3)
		)
	)
	issue.target_node = target_node
	issue.is_navigable = true
	var issues: Array[ValidationIssue] = [issue]

	dock.set_validation_issues(issues)

	dock.navigation_requested.connect(_capture_nav_issue.bind(), CONNECT_ONE_SHOT)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	var row: Control = issue_list.get_child(0)
	var go_button: Button = null
	for child in row.get_children():
		if child is Button:
			go_button = child
			break

	go_button.pressed.emit()

	assert_object(_nav_issue).is_not_null()
	assert_str(_nav_issue.message).is_equal("Test error")
	assert_vector(_nav_issue.position).is_equal(Vector2i(5, 3))
	assert_bool(_nav_issue.is_navigable).is_true()


## Calling _handle_navigation with a null target node (cell-level issue)
## still centres the viewport.
func test_handle_navigation_null_target_centres_viewport(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())
	var context := EditorContext.new()
	context.is_authoring = true
	dock.set_context(context)

	var issues: Array[ValidationIssue] = [
		ValidationIssue.new(
			BakeIssue.new(
				BakeIssue.IssueType.BRUSH_OVERLAP,
				BakeIssue.Severity.ERROR,
				"Cell overlap",
				Vector2i(2, 4)
			)
		),
	]
	# target_node stays null; is_navigable is false for cell-level issues

	dock.set_validation_issues(issues)

	dock.navigation_requested.connect(_capture_nav_issue.bind(), CONNECT_ONE_SHOT)

	var issue_list: VBoxContainer = dock.get_node_or_null(
		EchoWorldEditorDock.VALIDATION_ISSUE_LIST_PATH
	)
	var row: Control = issue_list.get_child(0)
	var go_button: Button = null
	for child in row.get_children():
		if child is Button:
			go_button = child
			break

	go_button.pressed.emit()

	assert_object(_nav_issue).is_not_null()
	assert_vector(_nav_issue.position).is_equal(Vector2i(2, 4))
	assert_object(_nav_issue.target_node).is_null()


## _get_cell_center converts grid position to cell centre using tile size.
func test_get_cell_center_converts_grid_to_pixel(
	_do_skip := true,
	_skip_reason := (
		"EchoWorldEditorDock extends the editor-only EditorDock (a virtual class) "
		+ "and cannot be constructed headless."
	),
) -> void:
	var dock = auto_free(EchoWorldEditorDock.new())

	# With default tile_size 32, cell (1, 1) centre is (48, 48).
	var cell_center: Vector2 = dock._get_cell_center(Vector2i(1, 1))
	assert_vector(cell_center).is_equal(Vector2(48.0, 48.0))

	# Cell (0, 0) centre is (16, 16).
	cell_center = dock._get_cell_center(Vector2i(0, 0))
	assert_vector(cell_center).is_equal(Vector2(16.0, 16.0))

	# Cell (3, 2) centre is (112, 80).
	cell_center = dock._get_cell_center(Vector2i(3, 2))
	assert_vector(cell_center).is_equal(Vector2(112.0, 80.0))


# --- Helpers ----------------------------------------------------------

func _on_test_revalidate() -> void:
	_revalidate_emitted = true


func _capture_nav_issue(issue: ValidationIssue) -> void:
	_nav_issue = issue


func _load_scene_text() -> String:
	return FileAccess.get_file_as_string(DOCK_SCENE_PATH)


## Returns the scene text block that declares `node_name`.
func _node_block(scene_text: String, node_name: String) -> String:
	var marker := '[node name="%s"' % node_name
	var start := scene_text.find(marker)
	if start < 0:
		return ""
	var rest := scene_text.substr(start)
	var next_section := rest.find("\n[")
	if next_section < 0:
		return rest
	return rest.substr(0, next_section)


## Check whether a class has a given constant by trying to read it.
func _has_constant(constant_name: String) -> bool:
	var script: Script = load(DOCK_SCENE_PATH.get_base_dir() + "/editor_dock.gd")
	if script == null:
		return false
	# get_script_constant_map returns an empty dict when the method isn't available
	var constants: Dictionary = script.get_script_constant_map()
	return constants.has(constant_name)
