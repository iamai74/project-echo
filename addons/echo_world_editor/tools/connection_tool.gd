## Place connection point brushes in the editor viewport.
##
## A `Tool` that creates a `ConnectionPointBrush` node at a grid-snapped position
## when the user left-clicks in the 2D viewport. The side, connection id and size
## are chosen via the exported properties and validated at bake time. Creation is
## registered with the editor's undo/redo system. A placement preview drawn via
## `draw_over_viewport()` follows the mouse cursor with grid snapping while the
## tool is active.
##
## The connection point created by the last placement stays tracked while the
## tool is active so its outline describes the same node.
@tool
class_name ConnectionTool
extends Tool

## Side to assign on the next placement.
@export var current_side: ConnectionSide.Value = ConnectionSide.Value.TOP

## Connection id to assign on the next placement.
@export var current_connection_id: StringName = &""

## Size in cells to assign on the next placement.
@export var current_size: Vector2i = Vector2i(1, 1)

## Transient reference to the active tool context.
var _context: ToolContext = null

## Last known mouse position in viewport coordinates, used to derive world space.
var _last_mouse_viewport_pos: Vector2 = Vector2.ZERO

## Last known mouse position in world space, grid-snapped when snap is enabled.
var _last_mouse_world_pos: Vector2 = Vector2.ZERO

## Placement active flag. Set in `enter()` and cleared only in `exit()`.
var _is_placing: bool = false

## Cached fill color for the connection point preview, set in `enter()`.
var _preview_fill_color: Color = Color.TRANSPARENT

## Cached outline color for the connection point preview, set in `enter()`.
var _preview_outline_color: Color = Color.TRANSPARENT

## Connection point created by the last placement, or `null` when none is tracked.
var _selected_connection: ConnectionPointBrush = null


## Return the last snapped world position. Public for headless testing.
func get_last_mouse_world_pos() -> Vector2:
	return _last_mouse_world_pos


## Return the cached preview fill color. Public for headless testing.
func get_preview_fill_color() -> Color:
	return _preview_fill_color


## Return the cached preview outline color. Public for headless testing.
func get_preview_outline_color() -> Color:
	return _preview_outline_color


## Return the side the next click will create.
func get_current_side() -> ConnectionSide.Value:
	return current_side


## Return the connection id the next click will create.
func get_current_connection_id() -> StringName:
	return current_connection_id


## Return the size the next click will create.
func get_current_size() -> Vector2i:
	return current_size


## Return whether a connection point can be created.
func can_create() -> bool:
	return _context != null and _context.edited_scene_root != null \
		and _context.editor_interface != null and get_connection_script() != null


## Store the context reference on activation, enable placement, and cache
## the connection point fill and outline colors for preview drawing.
func enter(context: ToolContext) -> void:
	_context = context
	_is_placing = true
	_cache_connection_preview()


## Return this tool's unique identifier.
func get_id() -> String:
	return "connection_tool"


## Return a human-readable name for this tool.
func get_name() -> String:
	return "Connection"


## Handle editor input events.
##
## On mouse motion, updates the world-space mouse position (grid-snapped when
## snap is enabled) for the placement preview. On left mouse button press,
## creates a connection point brush at the clicked world position and registers
## the creation with the editor undo/redo.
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
	var tile_size: int = _context.editor_config.get_cell_size()
	var preview_size: Vector2 = Vector2(current_size) * tile_size
	var preview_rect: Rect2 = Rect2(viewport_position, preview_size)

	var fill_color: Color = _preview_fill_color
	var outline_color: Color = _preview_outline_color

	# A size that contradicts the side is rejected by Core at validation time;
	# show it in the invalid colour so the author sees it before committing.
	if _is_constraint_violated():
		fill_color = Color(1.0, 0.0, 0.0, 0.3)
		outline_color = Color.RED

	viewport_control.draw_rect(preview_rect, fill_color, true)
	viewport_control.draw_rect(preview_rect, outline_color, false, 2.0)


## When the tool is deactivated, release the tracked connection point and clear
## placement and preview state.
func exit() -> void:
	_release_selected_connection()
	_is_placing = false
	_last_mouse_viewport_pos = Vector2.ZERO
	_last_mouse_world_pos = Vector2.ZERO
	_preview_fill_color = Color.TRANSPARENT
	_preview_outline_color = Color.TRANSPARENT
	_context = null


## When the scene changes, drop the tracked connection point: it belongs to the
## scene that just closed or was replaced, so the dock must not keep showing it.
func scene_changed() -> void:
	_release_selected_connection()
	selection_changed.emit(null)


# --- Private helpers -----------------------------------------------------------

## Return the concrete `Script` for the connection point brush.
##
## A registered `BrushDescriptor.brush_script` takes precedence, so a host can
## replace the connection point brush. Without a registered script, the addon's
## `ConnectionPointBrush` is used. Returns `null` when the registered script
## cannot be instantiated.
func get_connection_script() -> Script:
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(
		SemanticBrush.BrushType.CONNECTION_POINT
	)
	if descriptor != null and descriptor.brush_script != null:
		if descriptor.brush_script.can_instantiate():
			return descriptor.brush_script
		push_warning("[ConnectionTool] Registered connection brush script is not instantiable.")
		return null
	return ConnectionPointBrush


## Create and register a connection point brush at the clicked position.
func _handle_left_click() -> bool:
	if _context == null or not _is_placing:
		return false

	if _context.editor_interface == null or _context.edited_scene_root == null:
		return false

	var mouse_world: Variant = _viewport_to_world(_last_mouse_viewport_pos)
	if mouse_world == null:
		return false
	var world_position: Vector2 = mouse_world

	var connection_script: Script = get_connection_script()
	if connection_script == null:
		push_warning("[ConnectionTool] No script mapping for connection point type.")
		return true

	var brush: ConnectionPointBrush = connection_script.new()
	brush.position = _snap_position(world_position)
	brush.side = current_side
	brush.connection_id = current_connection_id
	brush.size = current_size
	if not _register_connection_creation(brush):
		return false
	_track_selected_connection(brush)
	notify_edited()

	return true


## Track the freshly created connection point: outline it in the viewport and
## tell the plugin, so the dock property editor shows the connection that was
## just placed.
func _track_selected_connection(connection: ConnectionPointBrush) -> void:
	_release_selected_connection()
	_selected_connection = connection
	connection.selected = true
	selection_changed.emit(connection)


## Drop the tracked connection point without touching the scene. The `selected`
## flag is transient UI state, so it is always cleared when the tool lets go.
func _release_selected_connection() -> void:
	if _selected_connection != null and is_instance_valid(_selected_connection):
		_selected_connection.selected = false
	_selected_connection = null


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


## Cache the fill and outline colors for the connection point preview by
## creating a temporary `ConnectionPointBrush` instance. Used on tool activation
## so that `draw_over_viewport()` does not instantiate nodes per frame.
func _cache_connection_preview() -> void:
	var brush: ConnectionPointBrush = ConnectionPointBrush.new()
	_preview_fill_color = brush.get_fill_color()
	_preview_outline_color = brush.get_outline_color()
	brush.free()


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


## Return `true` when `current_size` contradicts `current_side`.
##
## Mirrors `ConnectionPointBrush._is_orientation_valid()` for preview feedback
## only; Core remains the authority and reports the rule at validation and bake
## time. Public for headless testing.
func _is_constraint_violated() -> bool:
	match current_side:
		ConnectionSide.Value.TOP, ConnectionSide.Value.BOTTOM:
			return current_size.y != 1
		ConnectionSide.Value.LEFT, ConnectionSide.Value.RIGHT:
			return current_size.x != 1
	return false


## Register the connection point creation with the editor undo/redo system.
##
## Returns `false` when the brush could not be added to the scene; the caller
## must not touch the brush after a failed registration because it is freed.
func _register_connection_creation(brush: ConnectionPointBrush) -> bool:
	if _context == null or _context.editor_interface == null:
		brush.free()
		return false

	var root: Node = _context.edited_scene_root
	if root == null:
		brush.free()
		return false

	var undo_redo: Variant = _context.editor_interface.get_editor_undo_redo()
	if undo_redo == null:
		# Headless: undo/redo unavailable; add the brush directly.
		root.add_child(brush)
		brush.owner = root
		return true

	undo_redo.create_action("Place Connection Point")
	undo_redo.add_do_method(root, "add_child", brush)
	undo_redo.add_do_method(brush, "set_owner", root)
	undo_redo.add_do_reference(brush)
	undo_redo.add_undo_method(root, "remove_child", brush)
	undo_redo.commit_action()
	return true
