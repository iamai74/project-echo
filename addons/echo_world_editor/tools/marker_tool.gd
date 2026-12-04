## Place marker brushes in the editor viewport.
##
## A `Tool` that creates a `MarkerBrush` node at a grid-snapped position
## when the user left-clicks in the 2D viewport. The marker type is chosen
## via `current_marker_type` and validated against the `BrushRegistry`.
## Creation is registered with the editor's undo/redo system. A placement
## preview drawn via `draw_over_viewport()` follows the mouse cursor with
## grid snapping while the tool is active.
##
## The marker created by the last placement stays tracked while the tool is
## active so its outline and the dock property editor describe the same node.
@tool
class_name MarkerTool
extends Tool

## Marker type to create on the next click.
@export var current_marker_type: MarkerType.Value = MarkerType.Value.ENEMY_SPAWN

## Transient reference to the active tool context.
var _context: ToolContext = null

## Last known mouse position in viewport coordinates, used to derive world space.
var _last_mouse_viewport_pos: Vector2 = Vector2.ZERO

## Last known mouse position in world space, grid-snapped when snap is enabled.
var _last_mouse_world_pos: Vector2 = Vector2.ZERO

## Placement active flag. Set in `enter()` and cleared only in `exit()`.
var _is_placing: bool = false

## Cached fill color for the current marker type, set in `enter()` and on type change.
var _preview_fill_color: Color = Color.TRANSPARENT

## Cached outline color for the current marker type, set alongside the fill color.
var _preview_outline_color: Color = Color.TRANSPARENT

## Marker created by the last placement, or `null` when none is tracked.
var _selected_marker: MarkerBrush = null


## Return the last snapped world position. Public for headless testing.
func get_last_mouse_world_pos() -> Vector2:
	return _last_mouse_world_pos


## Return the cached preview fill color. Public for headless testing.
func get_preview_fill_color() -> Color:
	return _preview_fill_color


## Return the cached preview outline color. Public for headless testing.
func get_preview_outline_color() -> Color:
	return _preview_outline_color


## Return the marker type the next click will create.
func get_marker_type() -> MarkerType.Value:
	return current_marker_type


## Return whether a marker of the given type can be created.
##
## A type is creatable when it is a known `MarkerType.Value` and the
## `BrushRegistry` allows marker creation. Out-of-range values are rejected
## here instead of being written onto a new brush and reported at bake time.
func can_create(type: MarkerType.Value) -> bool:
	if type < 0 or type >= MarkerType.Value.values().size():
		return false
	if get_marker_script() == null:
		return false
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(
		SemanticBrush.BrushType.MARKER
	)
	return descriptor != null and descriptor.can_create


## Store the context reference on activation, enable placement, and cache
## the marker fill color for preview drawing.
func enter(context: ToolContext) -> void:
	_context = context
	_is_placing = true
	_cache_marker_preview()


## Return this tool's unique identifier.
func get_id() -> String:
	return "marker_tool"


## Return a human-readable name for this tool.
func get_name() -> String:
	return "Marker"


## Set the marker type to create on the next click.
##
## Also refreshes the cached preview fill color. Existing markers are never
## modified.
func set_marker_type(type: MarkerType.Value) -> void:
	current_marker_type = type
	_cache_marker_preview()


## Handle editor input events.
##
## On mouse motion, updates the world-space mouse position (grid-snapped when
## snap is enabled) for the placement preview. On left mouse button press,
## creates a marker brush of `current_marker_type` at the clicked world
## position and registers the creation with the editor undo/redo.
func process_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		_last_mouse_viewport_pos = mouse_event.position
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			return _handle_left_click()
		return false

	if event is InputEventMouseMotion:
		_last_mouse_viewport_pos = (event as InputEventMouseMotion).position
		_update_world_mouse_position()

	return false


## Draw the placement preview rectangle in the viewport overlay.
##
## Returns early when the preview is disabled, there is no edited scene root,
## placement is inactive, or the editor viewport is unavailable. Uses
## immediate-mode drawing via `viewport_control.draw_rect()` and never creates
## or modifies scene nodes.
func draw_over_viewport(viewport_control: Control) -> void:
	if _context == null or _context.editor_config == null:
		return
	if not _context.editor_config.is_preview_visible():
		return
	if _context.edited_scene_root == null:
		return
	if not _is_placing:
		return

	var canvas: Variant = _get_canvas_transform()
	if canvas == null:
		return
	var canvas_transform: Transform2D = canvas

	var viewport_position: Vector2 = canvas_transform * _last_mouse_world_pos
	var cell_size: int = _context.editor_config.get_cell_size()
	var preview_rect: Rect2 = Rect2(viewport_position, Vector2(cell_size, cell_size))

	viewport_control.draw_rect(preview_rect, _preview_fill_color, true)
	viewport_control.draw_rect(preview_rect, _preview_outline_color, false, 2.0)


## When the tool is deactivated, release the tracked marker and clear
## placement and preview state.
func exit() -> void:
	_release_selected_marker()
	_is_placing = false
	_last_mouse_viewport_pos = Vector2.ZERO
	_last_mouse_world_pos = Vector2.ZERO
	_preview_fill_color = Color.TRANSPARENT
	_preview_outline_color = Color.TRANSPARENT
	_context = null


## When the scene changes, drop the tracked marker: it belongs to the scene
## that just closed or was replaced, so the dock must not keep showing it.
func scene_changed() -> void:
	_release_selected_marker()
	selection_changed.emit(null)


# --- Private helpers -----------------------------------------------------------

## Return the concrete `Script` for the marker brush.
##
## A registered `BrushDescriptor.brush_script` takes precedence, so a host can
## replace the marker brush. Without a registered script, the addon's
## `MarkerBrush` is used. Returns `null` when the registered script cannot be
## instantiated.
func get_marker_script() -> Script:
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(
		SemanticBrush.BrushType.MARKER
	)
	if descriptor != null and descriptor.brush_script != null:
		if descriptor.brush_script.can_instantiate():
			return descriptor.brush_script
		push_warning("[MarkerTool] Registered marker brush script is not instantiable.")
		return null
	return MarkerBrush


## Create and register a marker brush at the clicked position.
func _handle_left_click() -> bool:
	if _context == null or not _is_placing:
		return false

	if not can_create(current_marker_type):
		push_warning(
			"[MarkerTool] Marker type %s cannot be created."
			% [current_marker_type]
		)
		return true

	if _context.editor_interface == null or _context.edited_scene_root == null:
		return false

	var mouse_world: Variant = _viewport_to_world(_last_mouse_viewport_pos)
	if mouse_world == null:
		return false
	var world_position: Vector2 = mouse_world

	var marker_script: Script = get_marker_script()
	if marker_script == null:
		push_warning("[MarkerTool] No script mapping for marker type %s." % [current_marker_type])
		return true

	var marker: MarkerBrush = marker_script.new()
	marker.position = _snap_position(world_position)
	marker.marker_type = current_marker_type
	_register_marker_creation(marker)
	_track_selected_marker(marker)
	notify_edited()

	return true


## Track the freshly created marker: outline it in the viewport and tell the
## plugin, so the dock property editor shows the marker that was just placed.
func _track_selected_marker(marker: MarkerBrush) -> void:
	_release_selected_marker()
	_selected_marker = marker
	marker.selected = true
	selection_changed.emit(marker)


## Drop the tracked marker without touching the scene. The `selected` flag is
## transient UI state, so it is always cleared when the tool lets go of it.
func _release_selected_marker() -> void:
	if _selected_marker != null and is_instance_valid(_selected_marker):
		_selected_marker.selected = false
	_selected_marker = null


## Convert a viewport pixel position to world-space coordinates.
##
## Returns `null` when the editor viewport is unavailable (headless).
func _viewport_to_world(viewport_position: Vector2) -> Variant:
	var canvas: Variant = _get_canvas_transform()
	if canvas == null:
		return null
	var canvas_transform: Transform2D = canvas
	return canvas_transform.affine_inverse() * viewport_position


## Return the 2D editor canvas transform, or `null` when unavailable.
##
## The canvas transform includes the editor camera's pan, zoom and rotation.
func _get_canvas_transform() -> Variant:
	if _context == null or _context.editor_interface == null:
		return null
	var editor_viewport: SubViewport = _context.editor_interface.get_editor_viewport_2d()
	if editor_viewport == null:
		return null
	return editor_viewport.get_canvas_transform()


## Update `_last_mouse_world_pos` from the latest viewport mouse position,
## applying grid snap when enabled.
func _update_world_mouse_position() -> void:
	var mouse_world: Variant = _viewport_to_world(_last_mouse_viewport_pos)
	if mouse_world == null:
		return
	var world_position: Vector2 = mouse_world
	_last_mouse_world_pos = _snap_position(world_position)


## Cache the fill and outline colors for the current marker type by creating a
## temporary MarkerBrush instance. Used on tool activation and when the marker
## type changes so that `draw_over_viewport()` does not instantiate nodes per
## frame.
func _cache_marker_preview() -> void:
	var marker: MarkerBrush = MarkerBrush.new()
	marker.marker_type = current_marker_type
	_preview_fill_color = marker.get_fill_color()
	_preview_outline_color = marker.get_outline_color()
	marker.free()


## Snap a world-space position to the grid when snap is enabled.
func _snap_position(position: Vector2) -> Vector2:
	if _context == null or _context.editor_config == null:
		return position
	if not _context.editor_config.is_snap_enabled():
		return position

	var cell_size: int = _context.editor_config.get_cell_size()
	if cell_size <= 0:
		return position
	var snapped_x: float = roundf(position.x / cell_size) * cell_size
	var snapped_y: float = roundf(position.y / cell_size) * cell_size
	return Vector2(snapped_x, snapped_y)


## Register the marker creation with the editor undo/redo system.
func _register_marker_creation(marker: MarkerBrush) -> void:
	if _context == null or _context.editor_interface == null:
		marker.free()
		return

	var root: Node = _context.edited_scene_root
	if root == null:
		marker.free()
		return

	var undo_redo: Variant = _context.editor_interface.get_editor_undo_redo()
	if undo_redo == null:
		# Headless: undo/redo unavailable; add the marker directly.
		root.add_child(marker)
		marker.owner = root
		return

	undo_redo.create_action("Place " + _get_marker_display_name())
	undo_redo.add_do_method(root, "add_child", marker)
	undo_redo.add_do_method(marker, "set_owner", root)
	undo_redo.add_do_reference(marker)
	undo_redo.add_undo_method(root, "remove_child", marker)
	undo_redo.commit_action()


## Return the display name for the current marker type from the BrushRegistry.
func _get_marker_display_name() -> String:
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(
		SemanticBrush.BrushType.MARKER
	)
	if descriptor == null:
		return "Marker"
	return descriptor.display_name
