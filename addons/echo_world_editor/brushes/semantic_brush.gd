@tool
class_name SemanticBrush
extends Node2D

enum BrushType {
	UNKNOWN,
	#spatial
	PLATFORM,
	WALL,
	BACKGROUND,
	#point and socket
	MARKER,
	CONNECTION_POINT,
	#custom
	CUSTOM,
	#volume
}

@export var enabled := true:
	set(value):
		enabled = value
		queue_redraw()

@export var size: Vector2i = Vector2i.ONE:
	set(value):
		size = Vector2i(max(1, value.x), max(1, value.y))
		queue_redraw()
@export var priority: int = 0

## Stable type id carried by host-registered custom brushes (registered via
## BrushType.CUSTOM). Built-in brushes keep the empty-string default.
##
## Exported so a placed custom brush keeps its type id in the saved scene; the
## id is what `BrushCollection` and the bake processors key custom brushes by.
## Surrounding whitespace is stripped so ids compare consistently with
## `BrushRegistry` and `BakeProcessorRegistry`.
@export var custom_type_id: String = "":
	set(value):
		custom_type_id = value.strip_edges()
		queue_redraw()

## Tile size in pixels used for drawing and as the fallback for the grid
## conversions. The editor framework or bake pipeline assigns the authoritative
## value; callers that know the tile size should pass it to the conversion
## helpers explicitly instead of relying on this fallback.
var tile_size: int = 32

## Font used to draw brush labels. When unset, the viewport root's theme font is
## used, so the brush never reaches into a host project or a global singleton.
## When no font can be resolved, labels are skipped.
var label_font: Font = null:
	set(value):
		label_font = value
		queue_redraw()

var selected := false:
	set(value):
		selected = value
		queue_redraw()

func get_custom_type_id() -> String:
	return custom_type_id


func get_brush_type() -> BrushType:
	push_error("Brush type is not implemented.")
	return BrushType.UNKNOWN


func get_grid_position(tile_size: int = self.tile_size) -> Vector2i:
	return Vector2i(int(position.x / tile_size), int(position.y / tile_size))


func get_grid_size() -> Vector2i:
	return size


func get_grid_rect(tile_size: int = self.tile_size) -> Rect2i:
	return Rect2i(get_grid_position(tile_size), get_grid_size())


func get_pixel_position() -> Vector2:
	return position


func get_pixel_size(tile_size: int = self.tile_size) -> Vector2:
	return Vector2(size.x * tile_size, size.y * tile_size)


func get_pixel_rect(tile_size: int = self.tile_size) -> Rect2:
	return Rect2(Vector2.ZERO, get_pixel_size(tile_size))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		queue_redraw()


func _draw() -> void:
	var rect := _get_rect(tile_size)
	_draw_fill(rect)
	_draw_grid(rect, tile_size)
	_draw_outline(rect)
	_draw_label(rect)


func _get_rect(tile_size: int = self.tile_size) -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(size.x * tile_size, size.y * tile_size))


func _draw_fill(rect: Rect2) -> void:
	var color := get_fill_color()
	if color.a <= 0.0:
		return
	draw_rect(rect, color, true)


func _draw_grid(rect: Rect2, tile_size: int = self.tile_size) -> void:
	var color := get_grid_color()
	for x in range(size.x + 1):
		var px := x * tile_size
		draw_line(Vector2(px, 0), Vector2(px, rect.size.y), color, 1.0)
	for y in range(size.y + 1):
		var py := y * tile_size
		draw_line(Vector2(0, py), Vector2(rect.size.x, py), color, 1.0)


func _draw_outline(rect: Rect2) -> void:
	var color := _resolve_outline_color()
	draw_rect(rect, color, false, get_outline_width())


func _draw_label(rect: Rect2) -> void:
	var font := _resolve_label_font()
	if font == null:
		return
	var text := get_label()
	var font_size := 14
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := rect.get_center() - text_size * 0.5
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, get_label_color())


func _resolve_label_font() -> Font:
	if label_font != null:
		return label_font
	if not is_inside_tree():
		return null
	var root_window := get_tree().root
	if root_window == null:
		return null
	var theme_font := root_window.get_theme_font(&"font", &"Label")
	if theme_font != null:
		return theme_font
	return root_window.get_theme_default_font()


func is_grid_aligned(tile_size: int = self.tile_size) -> bool:
	return int(position.x) % tile_size == 0 and int(position.y) % tile_size == 0


func is_valid_brush() -> bool:
	return is_grid_aligned()


func _resolve_outline_color() -> Color:
	if not enabled:
		return get_disabled_color()
	if not is_valid_brush():
		return get_invalid_color()
	if selected:
		return get_selected_color()
	return get_outline_color()


func get_label() -> String:
	return "%dx%d" % [size.x, size.y]


func get_fill_color() -> Color:
	return Color.TRANSPARENT


func get_grid_color() -> Color:
	return get_outline_color()


func get_outline_color() -> Color:
	return Color.WHITE


func get_label_color() -> Color:
	return Color.WHITE


func get_disabled_color() -> Color:
	return Color.DIM_GRAY


func get_invalid_color() -> Color:
	return Color.RED


func get_selected_color() -> Color:
	return Color.WHITE


func get_outline_width() -> float:
	return 3.0 if selected else 2.0
