extends RefCounted
class_name MathTheme

## Canonical "Mathematical Atelier / Analytical Engine" color palette and drawing helpers.

# Surfaces & Neutrals
const FLOOR_SLATE: Color = Color("#0B111E")
const PANEL_DEEP: Color = Color("#101829")
const GLASS_PANEL: Color = Color(0.055, 0.086, 0.149, 0.94)
const CARD_BG: Color = Color("#141F33")
const CARD_HOVER: Color = Color("#1C2B46")
const CARD_LOCKED: Color = Color(0.047, 0.071, 0.118, 0.78)
const CHASSIS_DARK: Color = Color("#162033")
const RECESSED_WELL: Color = Color("#0D1524")
const SOCKET_WELL: Color = Color("#080E1A")
const BORDER_SLATE: Color = Color("#2A3B58")
const BORDER_HIGHLIGHT: Color = Color("#3E567E")
const BRASS_TICK: Color = Color(0.84, 0.72, 0.42, 0.58)
const DROP_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.38)

# Category Accents
const ACCENT_SOURCES: Color = Color("#F4B942")     # Axioms — Warm Gold
const ACCENT_OPERATORS: Color = Color("#4CC9F0")   # Algebra — Luminous Cerulean
const ACCENT_ROUTING: Color = Color("#2EC4B6")     # Streams — Verdigris Mint
const ACCENT_FORMULAS: Color = Color("#B388FF")    # Synthesizers — Soft Amethyst
const ACCENT_UTILITY: Color = Color("#E9D8A6")     # Foundations — Champagne Ivory
const ACCENT_WIRES: Color = Color("#38BDF8")       # Conduits — Cerulean
const ACCENT_DEFENSE: Color = Color("#F25F5C")     # Sentinels — Coral Crimson
const ACCENT_DEFAULT: Color = Color("#8B9BB4")

# Status LEDs
const STATUS_RUNNING: Color = Color("#34D399")
const STATUS_STARVED: Color = Color("#FBBF24")
const STATUS_BLOCKED: Color = Color("#FB923C")
const STATUS_ERROR: Color = Color("#F87171")
const STATUS_IDLE: Color = Color("#64748B")

# Port Sockets
const PORT_INPUT: Color = Color("#2EC4B6")         # Teal (inward)
const PORT_OUTPUT: Color = Color("#F4B942")        # Warm Gold (outward)

# Typography
const TEXT_PRIMARY: Color = Color("#EDF2FA")
const TEXT_MUTED: Color = Color("#8B9BB4")
const TEXT_GOLD: Color = Color("#F4B942")

const CATEGORY_DISPLAY_NAMES: Dictionary = {
	"Sources": "Makers",
	"Operators": "Machines",
	"Routing": "Sorting",
	"Formulas": "Recipes",
	"Utility": "Factory",
	"Wires": "Belts",
	"Defense": "Defense",
}

const CATEGORY_NERDY_NAMES: Dictionary = {
	"Sources": "Axioms",
	"Operators": "Algebra",
	"Routing": "Streams",
	"Formulas": "Synthesizers",
	"Utility": "Foundations",
	"Wires": "Conduits",
	"Defense": "Sentinels",
}


static func get_category_color(cat: String) -> Color:
	match cat:
		"Sources", "Makers", "Axioms":
			return ACCENT_SOURCES
		"Operators", "Machines", "Algebra":
			return ACCENT_OPERATORS
		"Routing", "Sorting", "Streams":
			return ACCENT_ROUTING
		"Formulas", "Recipes", "Synthesizers":
			return ACCENT_FORMULAS
		"Utility", "Factory", "Foundations":
			return ACCENT_UTILITY
		"Wires", "Belts", "Conduits":
			return ACCENT_WIRES
		"Defense", "Sentinels":
			return ACCENT_DEFENSE
		_:
			return ACCENT_DEFAULT


static func get_category_display_name(cat: String, nerdy: bool = false) -> String:
	if nerdy:
		return String(CATEGORY_NERDY_NAMES.get(cat, cat))
	return String(CATEGORY_DISPLAY_NAMES.get(cat, cat))


static func is_nerdy_mode(node: Node = null) -> bool:
	var tree: SceneTree = null
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		tree = node.get_tree()
	else:
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			tree = ml as SceneTree
	if tree == null or tree.root == null:
		return false
	var sm := tree.root.get_node_or_null("SaveManager")
	if sm == null:
		return false
	return bool(sm.get("nerdy_mode"))


static func format_error_hiccup(mv: MathValue, nerdy: bool = false) -> String:
	if mv == null:
		return "ERR:NAN" if nerdy else "Oops! That fizzled into scrap!"
	match mv.error_code:
		MathValue.ErrorCode.DIV_ZERO:
			return "ERR:DIV0 (Division by zero)" if nerdy else "Oops! Can't split into 0 piles!"
		MathValue.ErrorCode.DOMAIN:
			return "ERR:DOMAIN (Domain error)" if nerdy else "Can't un-square a minus… yet!"
		MathValue.ErrorCode.OVERFLOW:
			return "ERR:OVF (Overflow)" if nerdy else "Whoa, number got too huge!"
		_:
			return mv.canonical_key() if nerdy else "Oops! That fizzled into scrap!"


static func get_status_color(status_code: int) -> Color:
	match status_code:
		1: # BuildingBase.Status.RUNNING
			return STATUS_RUNNING
		2: # BuildingBase.Status.STARVED
			return STATUS_STARVED
		3: # BuildingBase.Status.BLOCKED
			return STATUS_BLOCKED
		4: # BuildingBase.Status.ERROR
			return STATUS_ERROR
		_:
			return STATUS_IDLE


static func make_panel_style(
	bg_color: Color = GLASS_PANEL,
	border_color: Color = BORDER_SLATE,
	corner_radius: int = 10,
	border_width: int = 1,
	content_margin: float = 10.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(corner_radius)
	sb.set_content_margin_all(content_margin)
	sb.anti_aliasing = true
	return sb


static func make_card_style(
	accent_color: Color = BORDER_SLATE,
	bg_color: Color = CARD_BG,
	corner_radius: int = 7,
	left_accent_width: int = 3
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = BORDER_SLATE
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_width_left = maxi(1, left_accent_width)
	if left_accent_width > 1:
		sb.border_color = accent_color
	sb.set_corner_radius_all(corner_radius)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.anti_aliasing = true
	return sb


static func make_button_style(
	bg_color: Color = CARD_BG,
	border_color: Color = BORDER_SLATE,
	corner_radius: int = 6,
	border_width: int = 1
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(corner_radius)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	sb.anti_aliasing = true
	return sb


static func make_pill_style(
	bg_color: Color = RECESSED_WELL,
	border_color: Color = BORDER_SLATE
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	sb.anti_aliasing = true
	return sb


static func rounded_rect_points(rect: Rect2, radius: float, segments: int = 4) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	if r <= 0.1:
		return PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		])
	var seg := maxi(1, segments)
	var pts := PackedVector2Array()
	pts.resize((seg + 1) * 4)
	var idx := 0
	var corners: Array[Vector2] = [
		Vector2(rect.end.x - r, rect.position.y + r),     # top-right
		Vector2(rect.end.x - r, rect.end.y - r),          # bottom-right
		Vector2(rect.position.x + r, rect.end.y - r),     # bottom-left
		Vector2(rect.position.x + r, rect.position.y + r) # top-left
	]
	var start_angles: Array[float] = [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c in range(4):
		var center := corners[c]
		var a0 := start_angles[c]
		for s in range(seg + 1):
			var a := a0 + (PI * 0.5) * (float(s) / float(seg))
			pts[idx] = center + Vector2(cos(a), sin(a)) * r
			idx += 1
	return pts
