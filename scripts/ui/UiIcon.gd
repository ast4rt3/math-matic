class_name UiIcon
extends Control

var icon_kind: String = "info":
	set(v):
		if icon_kind != v:
			icon_kind = v
			queue_redraw()

var icon_color: Color = Color(0.929, 0.949, 0.980, 1.0):
	set(v):
		if icon_color != v:
			icon_color = v
			queue_redraw()

var icon_size: float = 14.0:
	set(v):
		icon_size = maxf(6.0, v)
		custom_minimum_size = Vector2(icon_size, icon_size)
		queue_redraw()

var stroke: float = 1.6:
	set(v):
		stroke = maxf(0.8, v)
		queue_redraw()


static func make(kind: String, col: Color, sz: float = 14.0, p_stroke: float = 1.6) -> Control:
	var icon: Control = new()
	icon.icon_kind = kind
	icon.icon_color = col
	icon.icon_size = sz
	icon.stroke = p_stroke
	icon.custom_minimum_size = Vector2(sz, sz)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(icon_size, icon_size)


func set_icon(kind: String, col: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	var changed := false
	if icon_kind != kind:
		icon_kind = kind
		changed = true
	if col.a >= 0.0 and icon_color != col:
		icon_color = col
		changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	var dim := minf(size.x, size.y)
	if dim <= 2.0:
		dim = icon_size
	var c := size * 0.5
	var r := dim * 0.44
	var w := stroke
	var col := icon_color

	match icon_kind:
		"coin":
			draw_arc(c, r, 0.0, TAU, 24, col, w, true)
			draw_arc(c, r * 0.52, 0.0, TAU, 18, Color(col.r, col.g, col.b, col.a * 0.72), maxf(1.0, w * 0.72), true)
			draw_circle(c, maxf(1.1, r * 0.18), col)

		"power":
			# Crisp 6-point lightning bolt polygon
			var pts := PackedVector2Array([
				c + Vector2(r * 0.14, -r * 0.98),
				c + Vector2(-r * 0.62, r * 0.08),
				c + Vector2(-r * 0.04, r * 0.08),
				c + Vector2(-r * 0.18, r * 0.98),
				c + Vector2(r * 0.62, -r * 0.10),
				c + Vector2(r * 0.04, -r * 0.10),
			])
			draw_colored_polygon(pts, col)
			var outline := PackedVector2Array(pts)
			outline.append(pts[0])
			draw_polyline(outline, col, 0.75, true)

		"pause":
			var bar_w := maxf(2.0, r * 0.44)
			var bar_h := r * 1.44
			var gap := r * 0.24
			var left_rect := Rect2(c.x - gap - bar_w, c.y - bar_h * 0.5, bar_w, bar_h)
			var right_rect := Rect2(c.x + gap, c.y - bar_h * 0.5, bar_w, bar_h)
			draw_rect(left_rect, col, true)
			draw_rect(right_rect, col, true)

		"upgrade":
			# Crisp upward arrow with chevron head and subtle base bar
			var top := c + Vector2(0.0, -r * 0.82)
			var head := PackedVector2Array([
				c + Vector2(-r * 0.62, -r * 0.12),
				top,
				c + Vector2(r * 0.62, -r * 0.12),
			])
			draw_polyline(head, col, w, true)
			draw_line(top + Vector2(0.0, w * 0.3), c + Vector2(0.0, r * 0.52), col, w, true)
			draw_line(c + Vector2(-r * 0.54, r * 0.84), c + Vector2(r * 0.54, r * 0.84), col, w, true)

		"book":
			# Open 2-page book outline
			var top_y := -r * 0.68
			var bot_y := r * 0.68
			var dip := r * 0.16
			var left_page := PackedVector2Array([
				c + Vector2(0.0, top_y + dip),
				c + Vector2(-r * 0.88, top_y),
				c + Vector2(-r * 0.88, bot_y - dip),
				c + Vector2(0.0, bot_y),
			])
			var right_page := PackedVector2Array([
				c + Vector2(0.0, top_y + dip),
				c + Vector2(r * 0.88, top_y),
				c + Vector2(r * 0.88, bot_y - dip),
				c + Vector2(0.0, bot_y),
			])
			draw_polyline(left_page, col, w, true)
			draw_polyline(right_page, col, w, true)
			draw_line(c + Vector2(0.0, top_y + dip), c + Vector2(0.0, bot_y), col, w * 0.9, true)

		"grid":
			# 2x2 blueprint squares
			var sq := r * 0.68
			var gap := r * 0.16
			var rects: Array[Rect2] = [
				Rect2(c.x - gap - sq, c.y - gap - sq, sq, sq),
				Rect2(c.x + gap, c.y - gap - sq, sq, sq),
				Rect2(c.x - gap - sq, c.y + gap, sq, sq),
				Rect2(c.x + gap, c.y + gap, sq, sq),
			]
			for rc in rects:
				draw_rect(rc, col, false, maxf(1.2, w * 0.88))

		"info":
			draw_arc(c, r, 0.0, TAU, 24, col, w * 0.92, true)
			draw_circle(c + Vector2(0.0, -r * 0.36), maxf(1.0, w * 0.56), col)
			draw_line(c + Vector2(0.0, -r * 0.04), c + Vector2(0.0, r * 0.46), col, w, true)

		"close":
			var d := r * 0.64
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), col, w, true)
			draw_line(c + Vector2(d, -d), c + Vector2(-d, d), col, w, true)

		"check":
			var pts := PackedVector2Array([
				c + Vector2(-r * 0.72, r * 0.04),
				c + Vector2(-r * 0.18, r * 0.58),
				c + Vector2(r * 0.76, -r * 0.54),
			])
			draw_polyline(pts, col, w * 1.05, true)

		"warn":
			var tri := PackedVector2Array([
				c + Vector2(0.0, -r * 0.86),
				c + Vector2(r * 0.88, r * 0.76),
				c + Vector2(-r * 0.88, r * 0.76),
				c + Vector2(0.0, -r * 0.86),
			])
			draw_polyline(tri, col, w * 0.95, true)
			draw_line(c + Vector2(0.0, -r * 0.24), c + Vector2(0.0, r * 0.24), col, w, true)
			draw_circle(c + Vector2(0.0, r * 0.50), maxf(1.0, w * 0.52), col)

		"lock":
			var body := Rect2(c.x - r * 0.66, c.y - r * 0.08, r * 1.32, r * 0.94)
			draw_rect(body, col, false, w)
			draw_arc(c + Vector2(0.0, -r * 0.10), r * 0.44, PI, TAU, 16, col, w, true)
			draw_line(c + Vector2(-r * 0.44, -r * 0.10), c + Vector2(-r * 0.44, -r * 0.06), col, w, true)
			draw_line(c + Vector2(r * 0.44, -r * 0.10), c + Vector2(r * 0.44, -r * 0.06), col, w, true)
			draw_circle(c + Vector2(0.0, r * 0.38), maxf(1.1, w * 0.55), col)

		"chevron_down":
			var pts := PackedVector2Array([
				c + Vector2(-r * 0.64, -r * 0.26),
				c + Vector2(0.0, r * 0.40),
				c + Vector2(r * 0.64, -r * 0.26),
			])
			draw_polyline(pts, col, w, true)

		"chevron_up":
			var pts := PackedVector2Array([
				c + Vector2(-r * 0.64, r * 0.26),
				c + Vector2(0.0, -r * 0.40),
				c + Vector2(r * 0.64, r * 0.26),
			])
			draw_polyline(pts, col, w, true)

		"belt":
			# Clean horizontal belt directional arrow
			draw_line(c + Vector2(-r * 0.84, 0.0), c + Vector2(r * 0.68, 0.0), col, w, true)
			var tip := PackedVector2Array([
				c + Vector2(r * 0.22, -r * 0.48),
				c + Vector2(r * 0.78, 0.0),
				c + Vector2(r * 0.22, r * 0.48),
			])
			draw_polyline(tip, col, w, true)

		"bridge":
			# Orthogonal overpass: continuous horizontal line + vertical line with clean center gap
			draw_line(c + Vector2(-r * 0.86, 0.0), c + Vector2(r * 0.86, 0.0), col, w, true)
			draw_line(c + Vector2(0.0, -r * 0.86), c + Vector2(0.0, -r * 0.34), col, w, true)
			draw_line(c + Vector2(0.0, r * 0.34), c + Vector2(0.0, r * 0.86), col, w, true)

		"junction":
			# Y-branch split/merge
			draw_line(c + Vector2(-r * 0.82, 0.0), c + Vector2(-r * 0.06, 0.0), col, w, true)
			draw_line(c + Vector2(-r * 0.06, 0.0), c + Vector2(r * 0.76, -r * 0.58), col, w, true)
			draw_line(c + Vector2(-r * 0.06, 0.0), c + Vector2(r * 0.76, r * 0.58), col, w, true)
			draw_circle(c + Vector2(-r * 0.06, 0.0), maxf(1.3, w * 0.85), col)

		_:
			draw_arc(c, r * 0.72, 0.0, TAU, 16, col, w, true)
