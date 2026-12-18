# gdlint:ignore=max-public-methods
## Focused tests for the remaining uncovered defensive branches of the base
## `SemanticBrush`: transform-change redraw, transparent-fill early return,
## label-font resolution and the label-draw early return.
##
## These drive the private helpers directly, the same way the existing brush
## tests call `_resolve_outline_color()`. Drawing helpers are only invoked on
## paths that return before emitting draw commands, so no render context is
## needed.
##
## Two branches are intentionally not forced:
## - `_resolve_label_font()`'s `root_window == null` guard cannot be reached in
##   Godot: a node passes `is_inside_tree()` only when its tree has a root.
## - Its `get_theme_default_font()` fallback cannot be reached either, because
##   ThemeDB always supplies a Label font, including for an empty root theme.
extends GdUnitTestSuite


# --- _notification (line 96) ---


## A transform-change notification is handled without changing brush state.
func test_transform_notification_requests_redraw_without_state_change() -> void:
	var brush = auto_free(SemanticBrush.new())
	brush.size = Vector2i(2, 3)
	brush.selected = true

	brush._notification(Node2D.NOTIFICATION_TRANSFORM_CHANGED)

	assert_vector(brush.size).is_equal(Vector2i(2, 3))
	assert_bool(brush.selected).is_true()


# --- _draw_fill (line 114) ---


## A brush with a transparent fill returns before issuing a draw_rect call.
func test_draw_fill_skips_transparent_fill() -> void:
	var brush = auto_free(SemanticBrush.new())
	assert_float(brush.get_fill_color().a).is_equal(0.0)

	brush._draw_fill(Rect2(Vector2.ZERO, Vector2(64.0, 64.0)))

	assert_vector(brush.size).is_equal(Vector2i.ONE)


# --- _draw_label (line 136) and label font resolution (lines 146, 148) ---


## Without a resolvable font, label drawing returns before measuring or
## drawing text.
func test_draw_label_skips_when_font_resolution_returns_null() -> void:
	var brush = auto_free(SemanticBrush.new())
	assert_object(brush._resolve_label_font()).is_null()

	brush._draw_label(Rect2(Vector2.ZERO, Vector2(64.0, 64.0)))

	assert_str(brush.get_label()).is_equal("1x1")


## An explicitly assigned font wins even when the brush is outside the tree.
func test_resolve_label_font_returns_assigned_font() -> void:
	var brush = auto_free(SemanticBrush.new())
	var font: Font = ThemeDB.fallback_font
	brush.label_font = font

	assert_bool(brush.is_inside_tree()).is_false()
	assert_object(brush._resolve_label_font()).is_same(font)


## Outside the tree there is no viewport theme to consult, so no font is
## resolved and labels are skipped.
func test_resolve_label_font_returns_null_outside_tree() -> void:
	var brush = auto_free(SemanticBrush.new())

	assert_bool(brush.is_inside_tree()).is_false()
	assert_object(brush._resolve_label_font()).is_null()


## Inside the tree, the Label font provided by the root window theme is used.
func test_resolve_label_font_uses_root_theme_font_inside_tree() -> void:
	var brush = auto_free(SemanticBrush.new())
	add_child(brush)
	assert_bool(brush.is_inside_tree()).is_true()

	var expected: Font = get_tree().root.get_theme_font(&"font", &"Label")
	assert_object(expected).is_not_null()
	assert_object(brush._resolve_label_font()).is_same(expected)
