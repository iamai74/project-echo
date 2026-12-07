## Place new brushes in the editor viewport.
##
## A `Tool` that creates a new `SemanticBrush` node at a grid-snapped position
## when the user left-clicks in the 2D viewport. The brush type is chosen via
## `set_brush_type()` and validated against the `BrushRegistry`. Creation is
## registered with the editor's undo/redo system. A placement preview drawn via
## `draw_over_viewport()` follows the mouse cursor with grid snapping while the
## tool is active.
@tool
class_name BrushTool
extends Tool

## Brush type to create on the next click.
##
## Built-in types resolve to addon `class_name` scripts at runtime (no
## `preload()`); custom types resolve via `BrushDescriptor.brush_script`.
var current_brush_type: SemanticBrush.BrushType = SemanticBrush.BrushType.PLATFORM

## Selected custom brush `type_id`, or `""` when a built-in enum type is
## selected. When set, placement resolves the script and display name through
## the `BrushRegistry` custom descriptors and stamps the id on the new brush.
var current_custom_type_id: String = ""

## Transient reference to the active tool context.
var _context: ToolContext = null

## Last known mouse position in viewport coordinates, used to derive world space.
var _last_mouse_viewport_pos: Vector2 = Vector2.ZERO

## Last known mouse position in world space, grid-snapped when snap is enabled.
var _last_mouse_world_pos: Vector2 = Vector2.ZERO

## Placement active flag. Set in `enter()` and cleared only in `exit()`, so the
## user can place any number of brushes while the tool stays active.
var _is_placing: bool = false

## Cached fill color for the current brush type, set in `enter()` and on type change.
var _preview_fill_color: Color = Color.TRANSPARENT

## Cached brush size (in cells) for the current brush type.
var _preview_brush_size: Vector2i = Vector2i.ONE


## Return the last snapped world position. Public for headless testing.
func get_last_mouse_world_pos() -> Vector2:
	return _last_mouse_world_pos


## Return the cached preview fill color. Public for headless testing.
func get_preview_fill_color() -> Color:
	return _preview_fill_color


## Return the cached preview brush size. Public for headless testing.
func get_preview_brush_size() -> Vector2i:
	return _preview_brush_size


## Return the brush type the next click will create.
func get_brush_type() -> SemanticBrush.BrushType:
	return current_brush_type


## Return the selected custom brush `type_id`, or `""` for built-in types.
func get_custom_brush_type_id() -> String:
	return current_custom_type_id


## Store the context reference on activation, enable placement, and cache the
## brush fill color and size for preview drawing.
func enter(context: ToolContext) -> void:
	_context = context
	_is_placing = true
	_cache_brush_preview()


## Return this tool's unique identifier.
func get_id() -> String:
	return "brush_tool"


## Return a human-readable name for this tool.
func get_name() -> String:
	return "Brush"


## Set the brush type to create on the next click.
##
## Also refreshes the cached preview fill color and brush size. Existing
## brushes are never modified.
func set_brush_type(type: SemanticBrush.BrushType) -> void:
	current_brush_type = type
	current_custom_type_id = ""
	_cache_brush_preview()


## Select a custom brush registered by `type_id`.
##
## Resolves the descriptor through `BrushRegistry.get_descriptor_by_type_id()`
## and adopts its brush type (normally `BrushType.CUSTOM`). Unknown ids are
## rejected with a warning so the current selection is never silently lost.
func set_custom_brush_type(type_id: String) -> void:
	var trimmed_id := type_id.strip_edges()
	if trimmed_id.is_empty():
		push_warning("[BrushTool] Cannot select a custom brush with an empty type_id.")
		return
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor_by_type_id(
		trimmed_id
	)
	if descriptor == null:
		push_warning("[BrushTool] No custom brush registered for type_id '%s'." % trimmed_id)
		return
	current_custom_type_id = trimmed_id
	current_brush_type = descriptor.brush_type
	_cache_brush_preview()


## Return whether a brush of the given type can be created.
##
## A type is creatable when the registry allows it and this tool knows the
## concrete brush script. `UNKNOWN` and any future type without a script are
## therefore rejected instead of failing later at placement time.
func can_create(type: SemanticBrush.BrushType) -> bool:
	if get_brush_script(type) == null:
		return false
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(type)
	return descriptor != null and descriptor.can_create


## Return whether the custom brush registered for `type_id` can be created.
##
## Requires a registered descriptor, `can_create == true`, and an instantiable
## `brush_script`.
func can_create_custom(type_id: String) -> bool:
	var descriptor := _get_custom_descriptor(type_id)
	if descriptor == null or not descriptor.can_create:
		return false
	return get_brush_script_by_type_id(type_id) != null


## Return whether the currently selected brush (enum type or custom id) can be
## created.
func can_create_current() -> bool:
	if current_custom_type_id != "":
		return can_create_custom(current_custom_type_id)
	return can_create(current_brush_type)


## Handle editor input events.
##
## On mouse motion, updates the world-space mouse position (grid-snapped when
## snap is enabled) for the placement preview. On left mouse button press,
## creates a brush of `current_brush_type` at the clicked world position and
## registers the creation with the editor undo/redo.
func process_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		_last_mouse_viewport_pos = mouse_event.position
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			return _handle_left_click(mouse_event)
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
	var preview_rect: Rect2 = Rect2(viewport_position, Vector2(_preview_brush_size) * cell_size)

	var fill_color: Color = _preview_fill_color
	var outline_color: Color = _preview_fill_color

	# If the preview violates the brush type's inherent constraints, draw in a
	# warning color so the authoring user can see the problem before commit.
	if _is_constraint_violated():
		fill_color = Color(1.0, 0.4, 0.0, 0.4)
		outline_color = Color.ORANGE
	elif fill_color.a >= 0.9:
		# If fill is opaque, lighten the outline so it remains visible.
		outline_color = fill_color.lightened(0.3)

	viewport_control.draw_rect(preview_rect, fill_color, true)
	viewport_control.draw_rect(preview_rect, outline_color, false, 2.0)


## When the tool is deactivated, clear placement and preview state.
func exit() -> void:
	_is_placing = false
	_last_mouse_viewport_pos = Vector2.ZERO
	_last_mouse_world_pos = Vector2.ZERO
	_preview_fill_color = Color.TRANSPARENT
	_preview_brush_size = Vector2i.ONE
	_context = null


# --- Private helpers -----------------------------------------------------------

## Create and register a brush at the clicked position.
func _handle_left_click(mouse_event: InputEventMouseButton) -> bool:
	if _context == null or not _is_placing:
		return false

	if not can_create_current():
		push_warning("[BrushTool] Brush %s cannot be created." % [_get_current_brush_name()])
		return true

	if _context.editor_interface == null or _context.edited_scene_root == null:
		return false

	var mouse_world: Variant = _viewport_to_world(mouse_event.position)
	if mouse_world == null:
		return false
	var world_position: Vector2 = mouse_world

	var brush := _create_brush_instance()
	if brush == null:
		push_warning("[BrushTool] No script mapping for brush %s." % [_get_current_brush_name()])
		return true

	brush.position = _snap_position(world_position)
	_register_brush_creation(brush)
	notify_edited()

	return true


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


## Cache the fill color and size for the current brush type by creating a
## temporary brush instance. Used on tool activation and when the brush type
## changes so that `draw_over_viewport()` does not instantiate nodes per frame.
func _cache_brush_preview() -> void:
	var brush := _create_brush_instance()
	if brush == null:
		_preview_fill_color = Color(1.0, 1.0, 1.0, 0.5)
		_preview_brush_size = Vector2i.ONE
		return

	_preview_fill_color = brush.get_fill_color()
	_preview_brush_size = brush.size
	brush.free()


## Resolve and instantiate the currently selected brush, stamping the custom
## `type_id` when one is selected.
##
## Returns `null` when the selection has no instantiable `SemanticBrush` script.
func _create_brush_instance() -> SemanticBrush:
	var brush_script := _get_current_brush_script()
	if brush_script == null:
		return null
	var brush: SemanticBrush = brush_script.new() as SemanticBrush
	if brush == null:
		push_warning(
			"[BrushTool] Script for brush %s does not extend SemanticBrush."
			% [_get_current_brush_name()]
		)
		return null
	if current_custom_type_id != "":
		brush.custom_type_id = current_custom_type_id
	return brush


## Return the script for the current selection, preferring the custom id.
func _get_current_brush_script() -> Script:
	if current_custom_type_id != "":
		return get_brush_script_by_type_id(current_custom_type_id)
	return get_brush_script(current_brush_type)


## Return the custom descriptor for `type_id`, or `null` when unregistered.
func _get_custom_descriptor(type_id: String) -> BrushDescriptor:
	return BrushRegistry.get_registry().get_descriptor_by_type_id(type_id)


## Return the display name used for the current selection in undo actions and
## warnings.
func _get_current_brush_name() -> String:
	if current_custom_type_id != "":
		var descriptor := _get_custom_descriptor(current_custom_type_id)
		if descriptor != null:
			return descriptor.display_name
		return current_custom_type_id
	return get_brush_type_name(current_brush_type)


## Snap a world-space position to the grid when snap is enabled.
##
## Public for headless testing.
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


## Return `true` when the preview size violates the brush type's inherent
## constraints (e.g., a MarkerBrush must be 1x1).
##
## Built-in types only; custom types have no inherent constraint and always
## return `false`.
##
## Public for headless testing.
func _is_constraint_violated() -> bool:
	match current_brush_type:
		SemanticBrush.BrushType.MARKER:
			return _preview_brush_size != Vector2i.ONE
		SemanticBrush.BrushType.CONNECTION_POINT:
			return _preview_brush_size.x < 1 or _preview_brush_size.y < 1
		_:
			return false


## Register the brush creation with the editor undo/redo system.
func _register_brush_creation(brush: Node) -> void:
	if _context == null or _context.editor_interface == null:
		brush.free()
		return

	var root: Node = _context.edited_scene_root
	if root == null:
		brush.free()
		return

	var undo_redo: Variant = _context.editor_interface.get_editor_undo_redo()
	if undo_redo == null:
		# Headless: undo/redo unavailable; add the brush directly.
		root.add_child(brush)
		brush.owner = root
		return

	undo_redo.create_action("Place " + _get_current_brush_name())
	undo_redo.add_do_method(root, "add_child", brush)
	undo_redo.add_do_method(brush, "set_owner", root)
	undo_redo.add_do_reference(brush)
	undo_redo.add_undo_method(root, "remove_child", brush)
	undo_redo.commit_action()


## Return the display name for a brush type from the BrushRegistry.
func get_brush_type_name(type: SemanticBrush.BrushType) -> String:
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(type)
	if descriptor == null:
		return "Brush"
	return descriptor.display_name


## Return the concrete `Script` for a brush type.
##
## Resolution is descriptor-first: when a `BrushDescriptor` is registered for
## the type and its `brush_script` is set and instantiable, that script is
## returned. This lets a host replace any built-in type or provide a script
## for a custom `CUSTOM` type without modifying addon source.
##
## Otherwise — no registered script, or a registered script that cannot be
## instantiated (a warning is pushed in that case) — the built-in
## `_get_builtin_brush_script()` map is consulted. Returns `null` when the
## type has no script at all, e.g. `UNKNOWN` or an unregistered `CUSTOM` type.
##
## This lookup is keyed by the enum only; custom brushes registered by
## `type_id` resolve through `get_brush_script_by_type_id()` instead.
##
## Public for headless testing: the mapping is the only part of placement that
## can be checked without an editor viewport.
func get_brush_script(type: SemanticBrush.BrushType) -> Script:
	var descriptor: BrushDescriptor = BrushRegistry.get_registry().get_descriptor(type)
	if descriptor != null and descriptor.brush_script != null:
		if descriptor.brush_script.can_instantiate():
			return descriptor.brush_script
		push_warning(
			"[BrushTool] Registered brush script for type %s is not instantiable; falling back to the built-in mapping." % [type]
		)
	return _get_builtin_brush_script(type)


## Return the script registered for a custom brush `type_id`, or `null`.
##
## Custom ids never fall back to the built-in map: an unregistered id or a
## descriptor without an instantiable `brush_script` is not creatable.
func get_brush_script_by_type_id(type_id: String) -> Script:
	var descriptor := _get_custom_descriptor(type_id)
	if descriptor == null or descriptor.brush_script == null:
		return null
	if descriptor.brush_script.can_instantiate():
		return descriptor.brush_script
	push_warning(
		"[BrushTool] Registered brush script for type_id '%s' is not instantiable."
		% type_id.strip_edges()
	)
	return null


## Return the addon's built-in brush script for a built-in type, or `null`.
func _get_builtin_brush_script(type: SemanticBrush.BrushType) -> Script:
	match type:
		SemanticBrush.BrushType.PLATFORM:
			return PlatformBrush
		SemanticBrush.BrushType.WALL:
			return WallBrush
		SemanticBrush.BrushType.BACKGROUND:
			return BackgroundBrush
		SemanticBrush.BrushType.MARKER:
			return MarkerBrush
		SemanticBrush.BrushType.CONNECTION_POINT:
			return ConnectionPointBrush
	return null
