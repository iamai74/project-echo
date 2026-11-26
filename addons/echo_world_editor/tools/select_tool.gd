## Select, move, and delete brushes in the editor viewport.
##
## A `Tool` that selects a single `SemanticBrush` by clicking it in the 2D
## viewport. Dragging a selected brush moves it in world space with optional
## grid snapping and a single undo/redo action. Clicking empty space or pressing
## Escape clears the selection. Pressing Delete removes the selected brush from
## the scene with undo/redo support.
##
## Selection uses the brush's existing `selected` property, which already
## drives `_draw()` outline colour feedback. No new drawing code is needed.
@tool
class_name SelectTool
extends Tool

## Transient reference to the active tool context.
var _context: ToolContext = null

## Brushes currently selected by this tool.
var _selected_brushes: Array[SemanticBrush] = []

## Drag-move state. The start position is in world space so the drag stays
## correct while the editor camera is panned, zoomed or rotated.
var _is_dragging: bool = false
var _drag_start_position: Vector2
var _drag_brush: SemanticBrush = null
var _drag_original_position: Vector2


## Store the context reference on activation.
func enter(context: ToolContext) -> void:
	_context = context


## Return this tool's unique identifier.
func get_id() -> String:
	return "select_tool"


## Return a human-readable name for this tool.
func get_name() -> String:
	return "Select"


## Select the given brush, clearing any previous selection.
##
## Emits `selection_changed` once with the marker when a `MarkerBrush` was
## selected, or with `null` for any other brush type.
func select_brush(brush: SemanticBrush) -> void:
	_reset_selection()
	if not is_instance_valid(brush):
		selection_changed.emit(null)
		return
	brush.selected = true
	_selected_brushes.append(brush)
	if brush is MarkerBrush:
		selection_changed.emit(brush as MarkerBrush)
	else:
		selection_changed.emit(null)


## Clear the current selection, resetting `selected` on all tracked brushes.
## Also cancels an in-progress drag.
func clear_selection() -> void:
	_reset_selection()
	selection_changed.emit(null)


## Return a copy of the current selection array.
func get_selected_brushes() -> Array[SemanticBrush]:
	var result: Array[SemanticBrush] = []
	result.assign(_selected_brushes)
	return result


## Return `true` if at least one brush is currently selected.
func has_selection() -> bool:
	return _selected_brushes.size() > 0


## Handle editor input events.
##
## On left mouse button press, either starts a drag on the selected brush or
## picks a new brush under the cursor. On mouse motion while dragging, moves the
## brush in world space with optional grid snapping. On release, finalizes the
## drag and registers a single undo/redo action. Escape clears the selection.
## Delete removes the selected brush with undo/redo support.
func process_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if mouse_event.pressed:
				return _handle_mouse_press(mouse_event)
			if _is_dragging:
				_handle_mouse_release()
				return true

	if event is InputEventMouseMotion and _is_dragging:
		_handle_mouse_drag(event as InputEventMouseMotion)
		return true

	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ESCAPE:
				clear_selection()
				return true
			if key_event.keycode == KEY_DELETE:
				return _handle_delete()

	return false


## When the tool is deactivated, clear any active selection and drag.
func exit() -> void:
	clear_selection()
	_context = null


## When the scene changes, discard the old selection and drag.
func scene_changed() -> void:
	clear_selection()


# --- Private helpers -----------------------------------------------------------

## Reset selection state without emitting `selection_changed`.
##
## Brushes are validated because a scene can close, or the user can delete a
## brush through Godot's own UI, while this tool still tracks it.
func _reset_selection() -> void:
	_cancel_drag()
	for brush in _selected_brushes:
		if is_instance_valid(brush):
			brush.selected = false
	_selected_brushes.clear()


## Handle left mouse button press: start a drag on the selected brush, or select.
func _handle_mouse_press(mouse_event: InputEventMouseButton) -> bool:
	if _context == null or _context.edited_scene_root == null:
		return false

	var mouse_world: Variant = _get_world_position(mouse_event.position)
	if mouse_world == null:
		return false
	var world_position: Vector2 = mouse_world

	if has_selection():
		var selected: SemanticBrush = _selected_brushes[0]
		if is_instance_valid(selected) and _brush_contains(selected, world_position):
			_start_drag(selected, world_position)
			return true
		# The tracked brush was freed or is no longer under the cursor; fall
		# through to pick again instead of dragging a stale reference.
		clear_selection()

	return _handle_mouse_click(world_position)


## Handle mouse motion during a drag.
func _handle_mouse_drag(mouse_event: InputEventMouseMotion) -> void:
	if _drag_brush == null or not is_instance_valid(_drag_brush):
		_cancel_drag()
		return

	var mouse_world: Variant = _get_world_position(mouse_event.position)
	if mouse_world == null:
		return
	_apply_drag_world_position(mouse_world)


## Move the dragged brush by the world-space offset from the drag start.
##
## Public for headless testing: converting viewport pixels to world space needs
## an editor viewport, so the drag arithmetic is exercised without one.
func _apply_drag_world_position(world_position: Vector2) -> void:
	if _drag_brush == null or not is_instance_valid(_drag_brush):
		return

	var new_position: Vector2 = _drag_original_position + (world_position - _drag_start_position)
	if _context != null and _context.editor_config != null:
		if _context.editor_config.is_snap_enabled():
			new_position = _snap_to_grid(new_position, _context.editor_config.get_cell_size())

	_drag_brush.position = new_position


## Handle mouse release: finalize the drag and register a single undo/redo step.
func _handle_mouse_release() -> void:
	if _drag_brush != null and is_instance_valid(_drag_brush):
		var final_position: Vector2 = _drag_brush.position
		if not final_position.is_equal_approx(_drag_original_position):
			var undo_redo: Variant = _get_editor_undo_redo()
			if undo_redo != null:
				undo_redo.create_action("Move Brush")
				undo_redo.add_do_method(_drag_brush, "set_position", final_position)
				undo_redo.add_undo_method(_drag_brush, "set_position", _drag_original_position)
				undo_redo.commit_action()
			notify_edited()

	_cancel_drag()


## Start a drag on the given brush from a world-space position.
func _start_drag(brush: SemanticBrush, world_position: Vector2) -> void:
	_is_dragging = true
	_drag_brush = brush
	_drag_start_position = world_position
	_drag_original_position = brush.position


## Cancel an in-progress drag, resetting all drag state.
func _cancel_drag() -> void:
	_is_dragging = false
	_drag_brush = null
	_drag_start_position = Vector2.ZERO
	_drag_original_position = Vector2.ZERO


## Select a brush at the given world position, or clear selection on empty space.
func _handle_mouse_click(world_position: Vector2) -> bool:
	var root: Node = _context.edited_scene_root
	var brushes: Array[SemanticBrush] = BrushCollector.new().collect(root).get_all_brushes()

	# Iterate in reverse so the topmost (last in tree order) overlapping brush wins.
	for i in range(brushes.size() - 1, -1, -1):
		var brush: SemanticBrush = brushes[i]
		if _brush_contains(brush, world_position):
			select_brush(brush)
			return true

	clear_selection()
	return true


## Return `true` when the world position lies inside the brush's pixel rect.
func _brush_contains(brush: SemanticBrush, world_position: Vector2) -> bool:
	if not is_instance_valid(brush):
		return false
	return (brush.get_global_transform() * brush.get_pixel_rect()).has_point(world_position)


## Convert a viewport pixel position to world-space coordinates.
##
## Returns `null` when `editor_interface` is unavailable (headless) or the 2D
## editor viewport cannot be queried. The canvas transform includes the editor
## camera's pan, zoom and rotation, so its inverse maps viewport pixels back to
## world space.
func _get_world_position(viewport_position: Vector2) -> Variant:
	if _context == null or _context.editor_interface == null:
		return null

	var editor_viewport: SubViewport = _context.editor_interface.get_editor_viewport_2d()
	if editor_viewport == null:
		return null

	var canvas_transform: Transform2D = editor_viewport.get_canvas_transform()
	return canvas_transform.affine_inverse() * viewport_position


## Snap a position to the nearest grid cell.
func _snap_to_grid(position: Vector2, cell_size: int) -> Vector2:
	if cell_size <= 0:
		return position
	return Vector2(
		roundf(position.x / cell_size) * cell_size,
		roundf(position.y / cell_size) * cell_size
	)


## Handle Delete key: remove the selected brush from the scene with undo/redo.
## Returns `true` to consume the event, `false` when nothing is selected.
func _handle_delete() -> bool:
	if not has_selection():
		return false

	var brush: SemanticBrush = _selected_brushes[0]
	if not is_instance_valid(brush):
		clear_selection()
		return true

	var parent: Node = brush.get_parent()
	if parent == null:
		clear_selection()
		return true

	var sibling_index: int = brush.get_index()
	var undo_redo: Variant = _get_editor_undo_redo()

	if undo_redo != null:
		undo_redo.create_action("Delete Brush")
		undo_redo.add_do_method(parent, "remove_child", brush)
		# Keep the detached node alive so undo can re-insert it at its old index.
		undo_redo.add_do_reference(brush)
		undo_redo.add_undo_method(parent, "add_child", brush)
		undo_redo.add_undo_method(parent, "move_child", brush, sibling_index)
		undo_redo.add_undo_method(brush, "set_owner", parent)
		undo_redo.commit_action()
	else:
		# Headless: undo/redo unavailable; remove the brush directly.
		parent.remove_child(brush)

	clear_selection()
	notify_edited()
	return true


## Return the editor undo/redo manager, or `null` in headless contexts.
func _get_editor_undo_redo() -> Variant:
	if _context == null or _context.editor_interface == null:
		return null
	return _context.editor_interface.get_editor_undo_redo()
