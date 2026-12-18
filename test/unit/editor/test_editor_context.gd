## EditorContext unit tests.
##
## EditorContext classifies the scene the editor is currently editing: a
## RoomAuthoring root is an authoring room, any other node root is an
## unsupported scene, and a null root means no scene is open.
##
## The interface-reading half of that — refresh(editor_interface) — depends on
## the editor-only EditorInterface singleton, which cannot be instantiated or
## faked outside the running editor: its runtime type check rejects any stand-in,
## and it cannot be controlled in a headless run. The refresh() path is covered
## with a headless copy of the production script (the editor-only parameter
## relaxed to untyped, following the project's headless-test convention, see
## test/unit/editor/test_plugin.gd), which keeps the real statements and their
## CoverageRecorder hits.
##
## These tests drive the editor-independent classification through
## apply_edited_scene_root() — the exact rule refresh() delegates to — with real,
## controllable roots, and drive refresh() through the headless copy above.
extends GdUnitTestSuite

const CONTEXT_SCRIPT_PATH := "res://addons/echo_world_editor/context/editor_context.gd"

var _context_script: GDScript = null


## RefCounted stand-in for the editor-only EditorInterface. Only the member
## refresh() reads is declared.
class _FakeEditorInterface extends RefCounted:
	var _root: Node = null

	func get_edited_scene_root() -> Node:
		return _root


func before_test() -> void:
	_context_script = _build_headless_context_script()


func after_test() -> void:
	_context_script = null


# --- No scene ---

## A freshly created context reports "No scene": no root, not authoring, empty
## path. This is the initial state refresh() leaves the context in when the
## edited scene root is null.
func test_default_state_is_no_scene() -> void:
	var context = EditorContext.new()

	assert_object(context.current_scene_root).is_null()
	assert_str(context.current_scene_path).is_equal("")
	assert_bool(context.is_authoring).is_false()
	assert_str(context.status).is_equal(EditorContext.STATUS_NO_SCENE)


## A null root classifies as "No scene": not authoring, with the path cleared.
func test_null_root_is_classified_as_no_scene() -> void:
	var context = EditorContext.new()

	context.apply_edited_scene_root(null)

	assert_object(context.current_scene_root).is_null()
	assert_str(context.current_scene_path).is_equal("")
	assert_bool(context.is_authoring).is_false()
	assert_str(context.status).is_equal(EditorContext.STATUS_NO_SCENE)


# --- Authoring room ---

## A scene root that carries the RoomAuthoring script is classified as an
## authoring room.
func test_room_authoring_root_is_classified_as_authoring() -> void:
	var root = RoomAuthoring.new()
	# Sanity: the root we feed really is a RoomAuthoring, the predicate the rule
	# keys on.
	assert_bool(root is RoomAuthoring).is_true()

	var context = EditorContext.new()
	context.apply_edited_scene_root(root)

	assert_object(context.current_scene_root).is_not_null()
	assert_bool(context.is_authoring).is_true()
	assert_str(context.status).is_equal(EditorContext.STATUS_AUTHORING)

	root.free()


# --- Unsupported scene ---

## A scene root that is not a RoomAuthoring is classified as an unsupported
## scene.
func test_plain_node2d_root_is_classified_as_unsupported() -> void:
	var root = Node2D.new()
	# Sanity: the root we feed is not a RoomAuthoring.
	assert_bool(root is RoomAuthoring).is_false()

	var context = EditorContext.new()
	context.apply_edited_scene_root(root)

	assert_object(context.current_scene_root).is_not_null()
	assert_bool(context.is_authoring).is_false()
	assert_str(context.status).is_equal(EditorContext.STATUS_UNSUPPORTED)

	root.free()


# --- refresh() delegation via headless copy ---

## refresh() reads the edited scene root from the interface and delegates it to
## apply_edited_scene_root(): a RoomAuthoring root surfaces as an authoring room.
func test_refresh_delegates_interface_root_to_apply_edited_scene_root() -> void:
	var context: Variant = _new_headless_context()

	var root = auto_free(RoomAuthoring.new())
	var interface = auto_free(_FakeEditorInterface.new())
	interface._root = root

	context.refresh(interface)

	assert_object(context.current_scene_root).is_not_null()
	assert_bool(context.is_authoring).is_true()
	assert_str(context.status).is_equal(EditorContext.STATUS_AUTHORING)


## refresh() with a null interface root leaves the context in the "No scene"
## state, exactly as apply_edited_scene_root(null) would.
func test_refresh_with_null_interface_root_is_no_scene() -> void:
	var context: Variant = _new_headless_context()

	var interface = auto_free(_FakeEditorInterface.new())
	interface._root = null

	context.refresh(interface)

	assert_object(context.current_scene_root).is_null()
	assert_str(context.current_scene_path).is_equal("")
	assert_bool(context.is_authoring).is_false()
	assert_str(context.status).is_equal(EditorContext.STATUS_NO_SCENE)


# --- Constants ---

## The status constants carry the documented human-readable strings.
func test_status_constants_have_expected_values() -> void:
	assert_str(EditorContext.STATUS_NO_SCENE).is_equal("No scene")
	assert_str(EditorContext.STATUS_AUTHORING).is_equal("Authoring room")
	assert_str(EditorContext.STATUS_UNSUPPORTED).is_equal("Unsupported scene")


# --- Helpers ---

## Build a headless copy of the real editor_context source. The copy keeps every
## instrumented CoverageRecorder.hit() call, drops the class_name so it does not
## collide with the production class, and relaxes the editor-only EditorInterface
## parameter to untyped so refresh() can be driven without a running editor.
func _build_headless_context_script() -> GDScript:
	var source := FileAccess.get_file_as_string(CONTEXT_SCRIPT_PATH)
	source = source.replace("class_name EditorContext", "")
	source = source.replace(
		"func refresh(editor_interface: EditorInterface) -> void:",
		"func refresh(editor_interface) -> void:"
	)
	if source.contains("class_name EditorContext") or source.contains(
		"editor_interface: EditorInterface"
	):
		push_error("editor_context.gd changed; update the headless harness")

	var script := GDScript.new()
	script.source_code = source
	script.resource_name = "HeadlessEditorContext.gd"
	var error: int = script.reload()
	if error != OK:
		push_error("Cannot compile headless editor context harness: %s" % error)
	return script


## Instantiate the headless copy and register it for cleanup.
func _new_headless_context() -> Variant:
	return auto_free(_context_script.call("new"))
