#include "fast_wire_system.h"

#include <godot_cpp/classes/theme_db.hpp>
#include <godot_cpp/classes/viewport.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <cstdio>

namespace godot {

namespace {

inline Color hex_color(uint32_t rgb, float a = 1.0f) noexcept {
	return Color(
			static_cast<float>((rgb >> 16) & 0xFFU) / 255.0f,
			static_cast<float>((rgb >> 8) & 0xFFU) / 255.0f,
			static_cast<float>(rgb & 0xFFU) / 255.0f,
			a);
}

// Canonical conduit & badge palette (matches factory-artist & ui-stylist)
const Color CONDUIT_RAIL_EDGE = hex_color(0x24344F, 1.0f);
const Color CONDUIT_TRACK_BG = hex_color(0x121C2E, 1.0f);
const Color UNDERPASS_SHADOW = Color(0.02f, 0.04f, 0.09f, 0.88f);
const Color BRIDGE_DECK_RAIL = hex_color(0x364C70, 1.0f);
const Color BRIDGE_GUARD_RAIL = hex_color(0x7B93B8, 0.92f);

const Color BRASS_OUTER_RIM = hex_color(0x785622, 1.0f);
const Color BRASS_RING = hex_color(0xE0AE4B, 1.0f);
const Color BRASS_HIGHLIGHT = hex_color(0xF8DF9C, 0.90f);

const Color BADGE_SHADOW = Color(0.0f, 0.0f, 0.0f, 0.45f);
const Color BADGE_DIGIT_FILL = hex_color(0x1B263B, 1.0f);
const Color BADGE_DIGIT_RIM = hex_color(0xF1E9D2, 1.0f);
const Color BADGE_DIGIT_TEXT = hex_color(0xFBF7EC, 1.0f);

const Color BADGE_INT_FILL = hex_color(0x0E2A3D, 1.0f);
const Color BADGE_INT_RIM = hex_color(0x4CC9F0, 1.0f);
const Color BADGE_INT_TEXT = hex_color(0xECFAFF, 1.0f);

const Color BADGE_PRIME_RIM = hex_color(0xF4B942, 1.0f);
const Color BADGE_PRIME_TEXT = hex_color(0xFEF3C7, 1.0f);

const Color BADGE_NEG_FILL = hex_color(0x361824, 1.0f);
const Color BADGE_NEG_RIM = hex_color(0xFB7185, 1.0f);
const Color BADGE_NEG_TEXT = hex_color(0xFFE4EA, 1.0f);

const Color BADGE_RAT_FILL = hex_color(0x0F2F28, 1.0f);
const Color BADGE_RAT_RIM = hex_color(0x34D399, 1.0f);
const Color BADGE_RAT_TEXT = hex_color(0xD1FAE5, 1.0f);

const Color BADGE_FLT_FILL = hex_color(0x26193B, 1.0f);
const Color BADGE_FLT_RIM = hex_color(0xC084FC, 1.0f);
const Color BADGE_FLT_TEXT = hex_color(0xF3E8FF, 1.0f);

const Color BADGE_ERR_FILL = hex_color(0x7F1D1D, 1.0f);
const Color BADGE_ERR_RIM = hex_color(0xF87171, 1.0f);
const Color BADGE_ERR_TEXT = hex_color(0xFEE2E2, 1.0f);

struct BadgeStyle {
	Color fill;
	Color rim;
	Color text;
	bool is_prime_gold = false;
	bool is_error = false;
};

inline uint64_t mul_mod_u64(uint64_t a, uint64_t b, uint64_t mod) noexcept {
	uint64_t result = 0;
	a %= mod;
	while (b > 0) {
		if (b & 1ULL) {
			uint64_t diff = mod - result;
			result = (a >= diff) ? (a - diff) : (result + a);
		}
		b >>= 1;
		if (b > 0) {
			uint64_t diff = mod - a;
			a = (a >= diff) ? (a - diff) : (a + a);
		}
	}
	return result;
}

inline uint64_t pow_mod_u64(uint64_t base, uint64_t exp, uint64_t mod) noexcept {
	uint64_t result = 1;
	base %= mod;
	while (exp > 0) {
		if (exp & 1ULL) {
			result = mul_mod_u64(result, base, mod);
		}
		base = mul_mod_u64(base, base, mod);
		exp >>= 1;
	}
	return result;
}

inline bool tile_less(const Vector2i &a, const Vector2i &b) noexcept {
	if (a.y != b.y) {
		return a.y < b.y;
	}
	return a.x < b.x;
}

inline bool is_orthogonal_dir(Vector2i d) noexcept {
	return (d.x != 0 && d.y == 0) || (d.x == 0 && d.y != 0);
}

inline int floor_div16(int v) noexcept {
	int q = v / 16;
	int r = v % 16;
	return (r < 0) ? (q - 1) : q;
}

inline BadgeStyle resolve_badge_style(const WireItem &itm, double anim_time) noexcept {
	BadgeStyle style;
	const MathValuePOD &val = itm.value;
	switch (val.kind) {
		case MathKind::ERROR: {
			float pulse = 0.85f + 0.15f * static_cast<float>(std::sin(anim_time * 5.0));
			style.fill = Color(BADGE_ERR_FILL.r * pulse, BADGE_ERR_FILL.g * pulse, BADGE_ERR_FILL.b * pulse, 1.0f);
			style.rim = BADGE_ERR_RIM;
			style.text = BADGE_ERR_TEXT;
			style.is_error = true;
			break;
		}
		case MathKind::FLOAT:
			style.fill = BADGE_FLT_FILL;
			style.rim = BADGE_FLT_RIM;
			style.text = BADGE_FLT_TEXT;
			break;
		case MathKind::RATIONAL:
			style.fill = BADGE_RAT_FILL;
			style.rim = BADGE_RAT_RIM;
			style.text = BADGE_RAT_TEXT;
			break;
		case MathKind::INT:
			if (val.rat.num < 0) {
				style.fill = BADGE_NEG_FILL;
				style.rim = BADGE_NEG_RIM;
				style.text = BADGE_NEG_TEXT;
			} else if (val.rat.num >= 10) {
				bool prime = itm.cached_is_prime;
				style.fill = BADGE_INT_FILL;
				style.rim = prime ? BADGE_PRIME_RIM : BADGE_INT_RIM;
				style.text = prime ? BADGE_PRIME_TEXT : BADGE_INT_TEXT;
				style.is_prime_gold = prime;
			} else {
				style.fill = BADGE_DIGIT_FILL;
				style.rim = BADGE_DIGIT_RIM;
				style.text = BADGE_DIGIT_TEXT;
			}
			break;
		default:
			style.fill = BADGE_DIGIT_FILL;
			style.rim = BADGE_DIGIT_RIM;
			style.text = BADGE_DIGIT_TEXT;
			break;
	}
	return style;
}

} // namespace

FastWireSystem::FastWireSystem() :
		WIRE_DIRS({
				Vector2i(1, 0),
				Vector2i(1, 1),
				Vector2i(0, 1),
				Vector2i(-1, 1),
				Vector2i(-1, 0),
				Vector2i(-1, -1),
				Vector2i(0, -1),
				Vector2i(1, -1),
		}) {
	pending_deliveries.reserve(64);
	_sim_order.reserve(256);
}

FastWireSystem::~FastWireSystem() = default;

void FastWireSystem::_bind_methods() {
	// Constants
	BIND_CONSTANT(WIRE_CLASSIC);
	BIND_CONSTANT(WIRE_JUNCTION);
	BIND_CONSTANT(WIRE_CROSSING);

	// Coordinates & directions
	ClassDB::bind_method(D_METHOD("pos_to_wire_tile", "pos"), &FastWireSystem::pos_to_wire_tile);
	ClassDB::bind_method(D_METHOD("wire_tile_to_pos", "tile"), &FastWireSystem::wire_tile_to_pos);
	ClassDB::bind_method(D_METHOD("snap_to_grid", "pos"), &FastWireSystem::snap_to_grid);
	ClassDB::bind_method(D_METHOD("get_wire_dirs_const"), &FastWireSystem::get_wire_dirs_const);

	// Preview & debug properties
	ClassDB::bind_method(D_METHOD("get_debug_mode"), &FastWireSystem::get_debug_mode);
	ClassDB::bind_method(D_METHOD("set_debug_mode", "debug"), &FastWireSystem::set_debug_mode);
	ClassDB::bind_method(D_METHOD("get_preview_points"), &FastWireSystem::get_preview_points);
	ClassDB::bind_method(D_METHOD("set_preview_points", "points"), &FastWireSystem::set_preview_points);
	ClassDB::bind_method(D_METHOD("get_is_previewing"), &FastWireSystem::get_is_previewing);
	ClassDB::bind_method(D_METHOD("set_is_previewing", "previewing"), &FastWireSystem::set_is_previewing);
	ClassDB::bind_method(D_METHOD("get_current_wire_dir_index"), &FastWireSystem::get_current_wire_dir_index);
	ClassDB::bind_method(D_METHOD("set_current_wire_dir_index", "idx"), &FastWireSystem::set_current_wire_dir_index);
	ClassDB::bind_method(D_METHOD("get_hover_tile"), &FastWireSystem::get_hover_tile);
	ClassDB::bind_method(D_METHOD("set_hover_tile", "tile"), &FastWireSystem::set_hover_tile);
	ClassDB::bind_method(D_METHOD("clear_hover_tile"), &FastWireSystem::clear_hover_tile);
	ClassDB::bind_method(D_METHOD("get_preview_tier"), &FastWireSystem::get_preview_tier);
	ClassDB::bind_method(D_METHOD("set_preview_tier", "tier"), &FastWireSystem::set_preview_tier);
	ClassDB::bind_method(D_METHOD("get_preview_wire_type"), &FastWireSystem::get_preview_wire_type);
	ClassDB::bind_method(D_METHOD("set_preview_wire_type", "wire_type"), &FastWireSystem::set_preview_wire_type);

	// PortBinding registry
	ClassDB::bind_method(D_METHOD("register_input_port", "tile", "building_id", "port_idx", "facing_dir"), &FastWireSystem::register_input_port);
	ClassDB::bind_method(D_METHOD("unregister_building_ports", "building_id"), &FastWireSystem::unregister_building_ports);
	ClassDB::bind_method(D_METHOD("set_port_can_accept", "building_id", "port_idx", "can_accept"), &FastWireSystem::set_port_can_accept);
	ClassDB::bind_method(D_METHOD("drain_deliveries"), &FastWireSystem::drain_deliveries);

	// Math item transport & stepping
	ClassDB::bind_method(D_METHOD("accept_math_item", "tile", "from_dir", "kind", "num", "den", "fval", "err", "complexity"), &FastWireSystem::accept_math_item);
	ClassDB::bind_method(D_METHOD("step_sim", "dt_seconds", "speed_mult"), &FastWireSystem::step_sim);

	// Wire editing & queries
	ClassDB::bind_method(D_METHOD("set_wire", "pos", "dir", "tier"), &FastWireSystem::set_wire, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("set_junction", "pos", "dir", "tier"), &FastWireSystem::set_junction, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("set_crossing", "pos", "tier"), &FastWireSystem::set_crossing, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("add_junction_dir", "pos", "dir"), &FastWireSystem::add_junction_dir);
	ClassDB::bind_method(D_METHOD("remove_wire", "pos"), &FastWireSystem::remove_wire);

	ClassDB::bind_method(D_METHOD("has_wire", "pos"), &FastWireSystem::has_wire);
	ClassDB::bind_method(D_METHOD("get_wire_type", "pos"), &FastWireSystem::get_wire_type);
	ClassDB::bind_method(D_METHOD("get_wire_dir", "pos"), &FastWireSystem::get_wire_dir);
	ClassDB::bind_method(D_METHOD("get_wire_dirs", "pos"), &FastWireSystem::get_wire_dirs);
	ClassDB::bind_method(D_METHOD("get_junction_dirs", "pos"), &FastWireSystem::get_wire_dirs);
	ClassDB::bind_method(D_METHOD("get_wire_tier", "pos"), &FastWireSystem::get_wire_tier);
	ClassDB::bind_method(D_METHOD("set_wire_tier", "pos", "tier"), &FastWireSystem::set_wire_tier);
	ClassDB::bind_method(D_METHOD("inspect_wire", "tile"), &FastWireSystem::inspect_wire);
	ClassDB::bind_method(D_METHOD("get_wire_count"), &FastWireSystem::get_wire_count);
	ClassDB::bind_method(D_METHOD("get_active_item_count"), &FastWireSystem::get_active_item_count);
	ClassDB::bind_method(D_METHOD("clear"), &FastWireSystem::clear);

	// Serialization
	ClassDB::bind_method(D_METHOD("serialize_wires"), &FastWireSystem::serialize_wires);
	ClassDB::bind_method(D_METHOD("deserialize_wires", "data"), &FastWireSystem::deserialize_wires);
	ClassDB::bind_method(D_METHOD("serialize_items"), &FastWireSystem::serialize_items);
	ClassDB::bind_method(D_METHOD("deserialize_items", "data"), &FastWireSystem::deserialize_items);

	// Properties
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "debug_mode"), "set_debug_mode", "get_debug_mode");
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "preview_points"), "set_preview_points", "get_preview_points");
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "is_previewing"), "set_is_previewing", "get_is_previewing");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "current_wire_dir_index"), "set_current_wire_dir_index", "get_current_wire_dir_index");
	ADD_PROPERTY(PropertyInfo(Variant::VECTOR2I, "hover_tile"), "set_hover_tile", "get_hover_tile");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "preview_tier"), "set_preview_tier", "get_preview_tier");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "preview_wire_type"), "set_preview_wire_type", "get_preview_wire_type");
}

void FastWireSystem::_ready() {
	ensure_cached_font();
	last_canvas_transform = get_canvas_transform();
	visual_dirty = true;
}

void FastWireSystem::ensure_cached_font() {
	if (!cached_font.is_valid() && ThemeDB::get_singleton() != nullptr) {
		cached_font = ThemeDB::get_singleton()->get_fallback_font();
	}
	if (cached_font.is_valid() && !font_checked) {
		font_has_empty_set = cached_font->has_char(0x2205);
		if (font_has_empty_set) {
			cached_empty_set_str = String::chr(0x2205);
		}
		font_checked = true;
	}
}

void FastWireSystem::_process(double /*delta*/) {
	Transform2D ct = get_canvas_transform();
	const bool camera_moved = (ct != last_canvas_transform);
	const bool anim_advanced = (anim_time != last_proc_anim_time);
	if (!camera_moved && !anim_advanced && active_wires.empty() && !is_previewing && preview_points.is_empty() && !visual_dirty) {
		return;
	}
	if (camera_moved || anim_advanced || visual_dirty) {
		last_canvas_transform = ct;
		last_proc_anim_time = anim_time;
		visual_dirty = false;
		queue_redraw();
	}
}

void FastWireSystem::mark_dirty() {
	visual_dirty = true;
	queue_redraw();
}

Vector2i FastWireSystem::sanitize_dir(Vector2i d) noexcept {
	int dx = (d.x > 0) ? 1 : ((d.x < 0) ? -1 : 0);
	int dy = (d.y > 0) ? 1 : ((d.y < 0) ? -1 : 0);
	if (dx == 0 && dy == 0) {
		return Vector2i(1, 0);
	}
	return Vector2i(dx, dy);
}

uint8_t FastWireSystem::clamp_tier(int t) noexcept {
	return static_cast<uint8_t>(std::clamp(t, 1, 3));
}

double FastWireSystem::tier_speed_tps(uint8_t tier) noexcept {
	switch (tier) {
		case 1:
			return 4.0;
		case 2:
			return 8.0;
		case 3:
			return 16.0;
		default:
			return 4.0;
	}
}

double FastWireSystem::cell_travel_rate(const WireCell &cell) noexcept {
	double speed = tier_speed_tps(cell.tier);
	if (cell.type == WIRE_CLASSIC && cell.dir.x != 0 && cell.dir.y != 0) {
		return speed / DIAG_LEN;
	}
	return speed;
}

Vector2i FastWireSystem::tile_to_chunk(Vector2i tile) noexcept {
	return Vector2i(floor_div16(tile.x), floor_div16(tile.y));
}

bool FastWireSystem::is_prime_i64(int64_t n) noexcept {
	if (n < 2) {
		return false;
	}
	static constexpr uint64_t small_primes[] = { 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37 };
	uint64_t un = static_cast<uint64_t>(n);
	for (uint64_t p : small_primes) {
		if (un == p) {
			return true;
		}
		if (un % p == 0) {
			return false;
		}
	}
	if (un < 37ULL * 37ULL) {
		return true;
	}

	uint64_t d = un - 1;
	int s = 0;
	while ((d & 1ULL) == 0) {
		d >>= 1;
		s++;
	}

	for (uint64_t a : small_primes) {
		if (a >= un) {
			break;
		}
		uint64_t x = pow_mod_u64(a, d, un);
		if (x == 1 || x == un - 1) {
			continue;
		}
		bool witness_passed = false;
		for (int r = 1; r < s; r++) {
			x = mul_mod_u64(x, x, un);
			if (x == un - 1) {
				witness_passed = true;
				break;
			}
		}
		if (!witness_passed) {
			return false;
		}
	}
	return true;
}

String FastWireSystem::format_value_short(const MathValuePOD &v, int max_chars) {
	if (max_chars < 1) {
		max_chars = 1;
	}
	char buf[64];
	if (v.kind == MathKind::ERROR) {
		return (max_chars >= 3) ? String("ERR") : String("E");
	}
	if (v.kind == MathKind::INT) {
		int64_t val = v.rat.num;
		std::snprintf(buf, sizeof(buf), "%lld", static_cast<long long>(val));
		String s(buf);
		if (s.length() <= max_chars) {
			return s;
		}
		double fv = static_cast<double>(val);
		double av = std::abs(fv);
		const char *sign = (fv < 0.0) ? "-" : "";
		if (av >= 1e12) {
			std::snprintf(buf, sizeof(buf), "%s%.0e", sign, av);
		} else if (av >= 1e9) {
			std::snprintf(buf, sizeof(buf), "%s%.1fB", sign, av / 1e9);
		} else if (av >= 1e6) {
			std::snprintf(buf, sizeof(buf), "%s%.1fM", sign, av / 1e6);
		} else if (av >= 1e3) {
			std::snprintf(buf, sizeof(buf), "%s%.1fk", sign, av / 1e3);
		} else {
			std::snprintf(buf, sizeof(buf), "%lld", static_cast<long long>(val));
		}
		String compact(buf);
		if (compact.length() > max_chars && av >= 1e3) {
			if (av >= 1e9) {
				std::snprintf(buf, sizeof(buf), "%s%.0fB", sign, av / 1e9);
			} else if (av >= 1e6) {
				std::snprintf(buf, sizeof(buf), "%s%.0fM", sign, av / 1e6);
			} else {
				std::snprintf(buf, sizeof(buf), "%s%.0fk", sign, av / 1e3);
			}
			compact = String(buf);
		}
		return compact.substr(0, max_chars);
	}
	if (v.kind == MathKind::RATIONAL) {
		std::snprintf(buf, sizeof(buf), "%lld/%lld", static_cast<long long>(v.rat.num), static_cast<long long>(v.rat.den));
		String s(buf);
		if (s.length() <= max_chars) {
			return s;
		}
		double fv = v.get_fval();
		std::snprintf(buf, sizeof(buf), "%.2g", fv);
		String compact(buf);
		return compact.substr(0, max_chars);
	}
	// FLOAT
	double fv = v.fval;
	double av = std::abs(fv);
	if (av >= 1e9) {
		std::snprintf(buf, sizeof(buf), "%.1fB", fv / 1e9);
	} else if (av >= 1e6) {
		std::snprintf(buf, sizeof(buf), "%.1fM", fv / 1e6);
	} else if (av >= 1e4) {
		std::snprintf(buf, sizeof(buf), "%.1fk", fv / 1e3);
	} else if (av < 1e-3 && av > 0.0) {
		std::snprintf(buf, sizeof(buf), "%.0e", fv);
	} else {
		std::snprintf(buf, sizeof(buf), "%.3g", fv);
	}
	String s(buf);
	if (s.length() > max_chars) {
		std::snprintf(buf, sizeof(buf), "%.2g", fv);
		s = String(buf);
	}
	return s.substr(0, max_chars);
}

void FastWireSystem::populate_item_cache(WireItem &itm) {
	if (!itm.label_dirty) {
		return;
	}
	itm.cached_is_prime = (itm.value.kind == MathKind::INT && itm.value.rat.num >= 10 && is_prime_i64(itm.value.rat.num));
	if (itm.value.kind == MathKind::ERROR) {
		itm.cached_label = String("ERR");
		itm.cached_label_short = itm.cached_label;
	} else {
		itm.cached_label = format_value_short(itm.value, 5);
		if (itm.cached_label.length() <= 3) {
			itm.cached_label_short = itm.cached_label;
		} else {
			itm.cached_label_short = format_value_short(itm.value, 3);
		}
	}
	itm.label_dirty = false;
}

Color FastWireSystem::tier_fill_color(uint8_t tier) noexcept {
	switch (tier) {
		case 1:
			return hex_color(0x38BDF8, 1.0f); // Mk I Calm Cerulean
		case 2:
			return hex_color(0xF4B942, 1.0f); // Mk II Warm Gold
		case 3:
			return hex_color(0xC084FC, 1.0f); // Mk III Luminous Amethyst
		default:
			return hex_color(0x38BDF8, 1.0f);
	}
}

Color FastWireSystem::tier_outline_color(uint8_t /*tier*/) noexcept {
	return CONDUIT_RAIL_EDGE; // #24344F subtle rail edge
}

Color FastWireSystem::tier_pulse_color(uint8_t tier) noexcept {
	switch (tier) {
		case 1:
			return hex_color(0xA5F3FC, 1.0f); // Glowing Cyan chevron
		case 2:
			return hex_color(0xFDE68A, 1.0f); // Sunlit Amber chevron
		case 3:
			return hex_color(0xF3E8FF, 1.0f); // Bright Lavender chevron
		default:
			return hex_color(0xA5F3FC, 1.0f);
	}
}

Color FastWireSystem::value_badge_color(const MathValuePOD &v, double anim_t) noexcept {
	switch (v.kind) {
		case MathKind::ERROR: {
			float pulse = 0.85f + 0.15f * static_cast<float>(std::sin(anim_t * 5.0));
			return Color(BADGE_ERR_FILL.r * pulse, BADGE_ERR_FILL.g * pulse, BADGE_ERR_FILL.b * pulse, 1.0f);
		}
		case MathKind::FLOAT:
			return BADGE_FLT_FILL; // Deep violet #26193B
		case MathKind::RATIONAL:
			return BADGE_RAT_FILL; // Deep emerald #0F2F28
		case MathKind::INT: {
			if (v.rat.num < 0) {
				return BADGE_NEG_FILL; // Deep coral-plum #361824
			}
			if (v.rat.num >= 10) {
				return BADGE_INT_FILL; // Deep cerulean #0E2A3D
			}
			return BADGE_DIGIT_FILL; // Deep slate #1B263B (0..9)
		}
		default:
			return BADGE_DIGIT_FILL;
	}
}

void FastWireSystem::chunk_insert(Vector2i tile) {
	Vector2i ck = tile_to_chunk(tile);
	auto &vec = chunk_map[ck];
	for (const Vector2i &existing : vec) {
		if (existing == tile) {
			return;
		}
	}
	vec.push_back(tile);
}

void FastWireSystem::chunk_remove(Vector2i tile) {
	Vector2i ck = tile_to_chunk(tile);
	auto it = chunk_map.find(ck);
	if (it == chunk_map.end()) {
		return;
	}
	auto &vec = it->second;
	for (size_t i = 0; i < vec.size(); i++) {
		if (vec[i] == tile) {
			vec[i] = vec.back();
			vec.pop_back();
			break;
		}
	}
	if (vec.empty()) {
		chunk_map.erase(it);
	}
}

void FastWireSystem::mark_wire_active(Vector2i tile) {
	if (active_wires.insert(tile).second) {
		_active_order_dirty = true;
	}
}

void FastWireSystem::unmark_wire_active(Vector2i tile) {
	if (active_wires.erase(tile) > 0) {
		_active_order_dirty = true;
	}
}

void FastWireSystem::clear_active_wires() {
	if (!active_wires.empty() || !_sim_order.empty()) {
		active_wires.clear();
		_sim_order.clear();
		_active_order_dirty = false;
	}
}

void FastWireSystem::refresh_sim_order() {
	if (!_active_order_dirty) {
		return;
	}
	_sim_order.clear();
	if (_sim_order.capacity() < active_wires.size()) {
		_sim_order.reserve(active_wires.size());
	}
	for (const Vector2i &t : active_wires) {
		_sim_order.push_back(t);
	}
	std::sort(_sim_order.begin(), _sim_order.end(), tile_less);
	_active_order_dirty = false;
}

void FastWireSystem::advance_cell_tp_buckets(WireCell &cell, uint64_t current_bucket) noexcept {
	if (current_bucket <= cell.tp_last_bucket) {
		return;
	}
	uint64_t diff = current_bucket - cell.tp_last_bucket;
	if (diff >= 8) {
		for (int i = 0; i < 8; i++) {
			cell.tp_buckets[i] = 0;
		}
	} else {
		for (uint64_t b = cell.tp_last_bucket + 1; b <= current_bucket; b++) {
			cell.tp_buckets[b & 7ULL] = 0;
		}
	}
	cell.tp_last_bucket = current_bucket;
}

void FastWireSystem::record_cell_throughput(WireCell &cell) noexcept {
	advance_cell_tp_buckets(cell, sim_tp_bucket);
	uint16_t &slot = cell.tp_buckets[sim_tp_bucket & 7ULL];
	if (slot < 65535) {
		slot++;
	}
}

double FastWireSystem::query_cell_throughput(const WireCell &cell) const noexcept {
	if (sim_tp_bucket >= cell.tp_last_bucket + 8) {
		return 0.0;
	}
	uint64_t diff = (sim_tp_bucket > cell.tp_last_bucket) ? (sim_tp_bucket - cell.tp_last_bucket) : 0;
	uint32_t total = 0;
	for (uint64_t age = diff; age < 8; age++) {
		uint64_t bucket_idx = (sim_tp_bucket >= age) ? (sim_tp_bucket - age) : 0;
		if (bucket_idx <= cell.tp_last_bucket) {
			total += cell.tp_buckets[bucket_idx & 7ULL];
		}
	}
	return static_cast<double>(total) / 2.0; // 8 buckets * 0.25s = 2.0s window
}

// Coordinates & directions

Vector2i FastWireSystem::pos_to_wire_tile(Vector2 pos) const {
	return Vector2i(static_cast<int>(std::floor(pos.x / TILE_PX)), static_cast<int>(std::floor(pos.y / TILE_PX)));
}

Vector2 FastWireSystem::wire_tile_to_pos(Vector2i tile) const {
	return Vector2(static_cast<float>(tile.x) * TILE_PX + 8.0f, static_cast<float>(tile.y) * TILE_PX + 8.0f);
}

Vector2 FastWireSystem::snap_to_grid(Vector2 pos) const {
	return Vector2(std::floor(pos.x / TILE_PX) * TILE_PX + 8.0f, std::floor(pos.y / TILE_PX) * TILE_PX + 8.0f);
}

Array FastWireSystem::get_wire_dirs_const() const {
	Array arr;
	arr.resize(8);
	for (int i = 0; i < 8; i++) {
		arr[i] = WIRE_DIRS[static_cast<size_t>(i)];
	}
	return arr;
}

// Preview & debug properties

bool FastWireSystem::get_debug_mode() const { return debug_mode; }
void FastWireSystem::set_debug_mode(bool p_debug) {
	if (debug_mode != p_debug) {
		debug_mode = p_debug;
		mark_dirty();
	}
}

Array FastWireSystem::get_preview_points() const { return preview_points; }
void FastWireSystem::set_preview_points(const Array &p_points) {
	preview_points = p_points;
	mark_dirty();
}

bool FastWireSystem::get_is_previewing() const { return is_previewing; }
void FastWireSystem::set_is_previewing(bool p_previewing) {
	if (is_previewing != p_previewing) {
		is_previewing = p_previewing;
		mark_dirty();
	}
}

int FastWireSystem::get_current_wire_dir_index() const { return current_wire_dir_index; }
void FastWireSystem::set_current_wire_dir_index(int p_idx) {
	int clamped = ((p_idx % 8) + 8) % 8;
	if (current_wire_dir_index != clamped) {
		current_wire_dir_index = clamped;
		mark_dirty();
	}
}

Vector2i FastWireSystem::get_hover_tile() const { return hover_tile; }
void FastWireSystem::set_hover_tile(Vector2i p_tile) {
	if (!has_hover_tile || hover_tile != p_tile) {
		hover_tile = p_tile;
		has_hover_tile = true;
		mark_dirty();
	}
}

void FastWireSystem::clear_hover_tile() {
	if (has_hover_tile) {
		has_hover_tile = false;
		mark_dirty();
	}
}

int FastWireSystem::get_preview_tier() const { return preview_tier; }
void FastWireSystem::set_preview_tier(int p_tier) {
	int clamped = static_cast<int>(clamp_tier(p_tier));
	if (preview_tier != clamped) {
		preview_tier = clamped;
		mark_dirty();
	}
}

int FastWireSystem::get_preview_wire_type() const { return preview_wire_type; }
void FastWireSystem::set_preview_wire_type(int p_type) {
	int clamped = std::clamp(p_type, static_cast<int>(WIRE_CLASSIC), static_cast<int>(WIRE_CROSSING));
	if (preview_wire_type != clamped) {
		preview_wire_type = clamped;
		mark_dirty();
	}
}

// PortBinding registry

void FastWireSystem::register_input_port(Vector2i tile, int64_t building_id, int32_t port_idx, Vector2i facing_dir) {
	Vector2i clean_facing(
			(facing_dir.x > 0) ? 1 : ((facing_dir.x < 0) ? -1 : 0),
			(facing_dir.y > 0) ? 1 : ((facing_dir.y < 0) ? -1 : 0));

	auto &vec = port_bindings[tile];
	bool updated = false;
	for (PortBinding &b : vec) {
		if (b.building_id == building_id && b.port_idx == port_idx) {
			b.facing_dir = clean_facing;
			b.can_accept = true;
			updated = true;
			break;
		}
	}
	if (!updated) {
		PortBinding pb;
		pb.building_id = building_id;
		pb.port_idx = port_idx;
		pb.facing_dir = clean_facing;
		pb.can_accept = true;
		vec.push_back(pb);
	}

	auto &tiles = building_port_tiles[building_id];
	bool tile_tracked = false;
	for (const Vector2i &t : tiles) {
		if (t == tile) {
			tile_tracked = true;
			break;
		}
	}
	if (!tile_tracked) {
		tiles.push_back(tile);
	}
}

void FastWireSystem::unregister_building_ports(int64_t building_id) {
	auto bit = building_port_tiles.find(building_id);
	if (bit == building_port_tiles.end()) {
		return;
	}
	for (const Vector2i &tile : bit->second) {
		auto pit = port_bindings.find(tile);
		if (pit == port_bindings.end()) {
			continue;
		}
		auto &vec = pit->second;
		vec.erase(
				std::remove_if(vec.begin(), vec.end(),
						[building_id](const PortBinding &b) { return b.building_id == building_id; }),
				vec.end());
		if (vec.empty()) {
			port_bindings.erase(pit);
		}
	}
	building_port_tiles.erase(bit);
}

void FastWireSystem::set_port_can_accept(int64_t building_id, int32_t port_idx, bool can_accept) {
	auto bit = building_port_tiles.find(building_id);
	if (bit == building_port_tiles.end()) {
		return;
	}
	for (const Vector2i &tile : bit->second) {
		auto pit = port_bindings.find(tile);
		if (pit == port_bindings.end()) {
			continue;
		}
		for (PortBinding &b : pit->second) {
			if (b.building_id == building_id && b.port_idx == port_idx) {
				b.can_accept = can_accept;
			}
		}
	}
}

Array FastWireSystem::drain_deliveries() {
	if (pending_deliveries.empty()) {
		return Array();
	}
	Array out;
	out.resize(static_cast<int64_t>(pending_deliveries.size()));
	for (size_t i = 0; i < pending_deliveries.size(); i++) {
		const PendingDelivery &pd = pending_deliveries[i];
		Array delivery;
		delivery.resize(10);
		delivery[0] = pd.building_id;
		delivery[1] = pd.port_idx;
		delivery[2] = static_cast<int>(pd.value.kind);
		delivery[3] = pd.value.get_num();
		delivery[4] = pd.value.get_den();
		delivery[5] = pd.value.get_fval();
		delivery[6] = static_cast<int>(pd.value.err);
		delivery[7] = static_cast<int>(pd.value.complexity);
		delivery[8] = pd.tile.x;
		delivery[9] = pd.tile.y;
		out[static_cast<int64_t>(i)] = delivery;
	}
	pending_deliveries.clear();
	return out;
}

// Geometry cache

PackedVector2Array FastWireSystem::get_bezier_points(Vector2 p0, Vector2 p1, Vector2 p2, int segments) {
	PackedVector2Array pts;
	if (segments < 1) {
		segments = 1;
	}
	pts.resize(segments * 2);
	Vector2 prev_pt = p0;
	for (int i = 1; i <= segments; i++) {
		float t = static_cast<float>(i) / static_cast<float>(segments);
		Vector2 q0 = p0.lerp(p1, t);
		Vector2 q1 = p1.lerp(p2, t);
		Vector2 curr_pt = q0.lerp(q1, t);
		pts.set((i - 1) * 2, prev_pt);
		pts.set((i - 1) * 2 + 1, curr_pt);
		prev_pt = curr_pt;
	}
	return pts;
}

void FastWireSystem::trigger_cache_update(WireCell &cell) {
	if (cell.type != WIRE_CLASSIC && cell.type != WIRE_JUNCTION) {
		return;
	}

	auto neighbor_feeds_into = [this](Vector2i tile, Vector2i test_dir) -> bool {
		Vector2i neighbor = tile - test_dir;
		auto it = wire_grid.find(neighbor);
		if (it == wire_grid.end()) {
			return false;
		}
		const WireCell &nw = it->second;
		if (nw.type == WIRE_CLASSIC) {
			return nw.dir == test_dir;
		}
		if (nw.type == WIRE_CROSSING) {
			return is_orthogonal_dir(test_dir);
		}
		if (nw.type == WIRE_JUNCTION) {
			for (const Vector2i &d : nw.dirs) {
				if (d == test_dir) {
					return true;
				}
			}
		}
		return false;
	};

	if (cell.type == WIRE_JUNCTION) {
		uint8_t mask = 0;
		for (size_t i = 0; i < WIRE_DIRS.size(); i++) {
			if (neighbor_feeds_into(cell.tile, WIRE_DIRS[i])) {
				mask |= static_cast<uint8_t>(1U << i);
			}
		}
		cell.cache_in_mask = mask;
		return;
	}

	cell.cache_in_dir = cell.dir;

	// Prefer straight incoming neighbor first so straight runs never kink unnecessarily
	if (neighbor_feeds_into(cell.tile, cell.dir)) {
		cell.cache_in_dir = cell.dir;
	} else {
		for (const Vector2i &test_dir : WIRE_DIRS) {
			if (test_dir == -cell.dir) {
				continue; // Avoid 180-degree visual fold when better neighbors exist
			}
			if (neighbor_feeds_into(cell.tile, test_dir)) {
				cell.cache_in_dir = test_dir;
				break;
			}
		}
	}

	Vector2 center = wire_tile_to_pos(cell.tile);
	cell.cache_p0 = center - Vector2(cell.cache_in_dir) * 8.0f;
	cell.cache_p1 = center;
	cell.cache_p2 = center + Vector2(cell.dir) * 8.0f;
	if (cell.cache_in_dir == cell.dir) {
		cell.cache_pts.resize(2);
		Vector2 *dst = cell.cache_pts.ptrw();
		dst[0] = cell.cache_p0;
		dst[1] = cell.cache_p2;
	} else {
		cell.cache_pts = get_bezier_points(cell.cache_p0, cell.cache_p1, cell.cache_p2, 4);
	}
	cell.cache_arrow_pos = cell.cache_p0 * 0.25f + cell.cache_p1 * 0.5f + cell.cache_p2 * 0.25f;

	Vector2 tangent = cell.cache_p2 - cell.cache_p0;
	if (tangent.length_squared() > 0.001f) {
		cell.cache_arrow_angle = tangent.angle();
	} else {
		cell.cache_arrow_angle = Vector2(cell.dir).angle();
	}
}

void FastWireSystem::notify_grid_changed(Vector2i t) {
	auto it = wire_grid.find(t);
	if (it != wire_grid.end()) {
		trigger_cache_update(it->second);
	}
	for (const Vector2i &d : WIRE_DIRS) {
		Vector2i nb = t + d;
		auto nit = wire_grid.find(nb);
		if (nit != wire_grid.end()) {
			trigger_cache_update(nit->second);
		}
	}
}

void FastWireSystem::sync_active_flag(const WireCell &cell) {
	if (cell.has_any_item()) {
		mark_wire_active(cell.tile);
	} else {
		unmark_wire_active(cell.tile);
	}
}

// Item transport & stepping

bool FastWireSystem::accept_item_internal(Vector2i tile, Vector2i from_dir, WireItem &src_item, float initial_progress) {
	auto it = wire_grid.find(tile);
	if (it == wire_grid.end()) {
		return false;
	}
	WireCell &cell = it->second;
	float clamped_prog = std::clamp(initial_progress, 0.0f, 0.99f);

	auto transfer_into = [&](WireItem &dst, Vector2i move_dir) {
		dst.value = src_item.value;
		dst.progress = clamped_prog;
		dst.move_dir = move_dir;
		if (src_item.label_dirty) {
			dst.label_dirty = true;
			populate_item_cache(dst);
		} else {
			dst.cached_label = std::move(src_item.cached_label);
			dst.cached_label_short = std::move(src_item.cached_label_short);
			dst.cached_is_prime = src_item.cached_is_prime;
			dst.label_dirty = false;
			src_item.label_dirty = true;
		}
	};

	if (cell.type == WIRE_CLASSIC) {
		if (cell.has_item) {
			return false;
		}
		cell.has_item = true;
		transfer_into(cell.item, (from_dir == Vector2i(0, 0)) ? cell.dir : sanitize_dir(from_dir));
		mark_wire_active(tile);
		return true;
	}

	if (cell.type == WIRE_CROSSING) {
		if (from_dir.y == 0 && from_dir.x != 0) {
			if (cell.has_x_item) {
				return false;
			}
			cell.has_x_item = true;
			transfer_into(cell.x_item, Vector2i((from_dir.x > 0) ? 1 : -1, 0));
			mark_wire_active(tile);
			return true;
		}
		if (from_dir.x == 0 && from_dir.y != 0) {
			if (cell.has_y_item) {
				return false;
			}
			cell.has_y_item = true;
			transfer_into(cell.y_item, Vector2i(0, (from_dir.y > 0) ? 1 : -1));
			mark_wire_active(tile);
			return true;
		}
		return false;
	}

	if (cell.type == WIRE_JUNCTION) {
		if (cell.items.size() >= 4) {
			return false;
		}
		Vector2i clean_from = (from_dir == Vector2i(0, 0)) ? Vector2i(1, 0) : sanitize_dir(from_dir);
		for (const WireItem &existing : cell.items) {
			if (existing.move_dir == clean_from) {
				return false;
			}
		}
		cell.items.emplace_back();
		transfer_into(cell.items.back(), clean_from);
		mark_wire_active(tile);
		return true;
	}

	return false;
}

bool FastWireSystem::accept_math_item(
		Vector2i tile, Vector2i from_dir, int kind, int64_t num, int64_t den, double fval, int err, int complexity) {
	WireItem incoming;
	incoming.value = MathValuePOD::make(kind, num, den, fval, err, complexity);
	incoming.label_dirty = true;
	if (accept_item_internal(tile, from_dir, incoming, 0.0f)) {
		mark_dirty();
		return true;
	}
	return false;
}

bool FastWireSystem::try_deliver_or_transfer(Vector2i next_t, Vector2i move_dir, WireItem &src_item, double rem_time) {
	// 1. Check C++ PortBinding registry first (ZERO GDScript callbacks!)
	auto pit = port_bindings.find(next_t);
	if (pit != port_bindings.end()) {
		bool matched_any_dir = false;
		for (const PortBinding &b : pit->second) {
			if (b.facing_dir == Vector2i(0, 0) || move_dir == -b.facing_dir) {
				matched_any_dir = true;
				if (b.can_accept) {
					PendingDelivery pd;
					pd.building_id = b.building_id;
					pd.port_idx = b.port_idx;
					pd.value = src_item.value;
					pd.tile = next_t;
					pending_deliveries.push_back(pd);
					return true;
				}
			}
		}
		if (matched_any_dir) {
			return false; // Backpressure on full building port
		}
	}

	// 2. Check downstream wire cell
	auto wit = wire_grid.find(next_t);
	if (wit == wire_grid.end()) {
		return false;
	}
	double next_rate = cell_travel_rate(wit->second);
	float init_prog = static_cast<float>(std::clamp(rem_time * next_rate, 0.0, 0.99));
	return accept_item_internal(next_t, move_dir, src_item, init_prog);
}

bool FastWireSystem::push_items_for_cell(Vector2i tile) {
	auto it = wire_grid.find(tile);
	if (it == wire_grid.end()) {
		unmark_wire_active(tile);
		return false;
	}
	WireCell &cell = it->second;
	double rate = cell_travel_rate(cell);

	if (cell.type == WIRE_CLASSIC) {
		if (!cell.has_item || cell.item.progress < 1.0f) {
			return false;
		}
		double rem_time = std::max(0.0, static_cast<double>(cell.item.progress - 1.0f)) / rate;
		Vector2i next_t = cell.tile + cell.dir;
		if (try_deliver_or_transfer(next_t, cell.dir, cell.item, rem_time)) {
			record_cell_throughput(cell);
			cell.has_item = false;
			unmark_wire_active(tile);
			return true;
		}
		return false;
	}

	if (cell.type == WIRE_CROSSING) {
		bool moved = false;
		if (cell.has_x_item && cell.x_item.progress >= 1.0f) {
			double rem_time = std::max(0.0, static_cast<double>(cell.x_item.progress - 1.0f)) / rate;
			Vector2i next_t = cell.tile + cell.x_item.move_dir;
			if (try_deliver_or_transfer(next_t, cell.x_item.move_dir, cell.x_item, rem_time)) {
				record_cell_throughput(cell);
				cell.has_x_item = false;
				moved = true;
			}
		}
		if (cell.has_y_item && cell.y_item.progress >= 1.0f) {
			double rem_time = std::max(0.0, static_cast<double>(cell.y_item.progress - 1.0f)) / rate;
			Vector2i next_t = cell.tile + cell.y_item.move_dir;
			if (try_deliver_or_transfer(next_t, cell.y_item.move_dir, cell.y_item, rem_time)) {
				record_cell_throughput(cell);
				cell.has_y_item = false;
				moved = true;
			}
		}
		if (!cell.has_x_item && !cell.has_y_item) {
			unmark_wire_active(tile);
		}
		return moved;
	}

	if (cell.type == WIRE_JUNCTION) {
		if (cell.items.empty() || cell.dirs.empty()) {
			return false;
		}
		const size_t n_dirs = cell.dirs.size();
		bool moved = false;
		size_t to_remove[8];
		size_t to_remove_count = 0;

		for (size_t i = 0; i < cell.items.size(); i++) {
			WireItem &itm = cell.items[i];
			if (itm.progress < 1.0f) {
				continue;
			}
			double rem_time = std::max(0.0, static_cast<double>(itm.progress - 1.0f)) / rate;
			int start_idx = ((cell.rr_idx % static_cast<int>(n_dirs)) + static_cast<int>(n_dirs)) % static_cast<int>(n_dirs);

			for (size_t j = 0; j < n_dirs; j++) {
				int idx = (start_idx + static_cast<int>(j)) % static_cast<int>(n_dirs);
				Vector2i try_dir = cell.dirs[static_cast<size_t>(idx)];
				if (n_dirs > 1 && try_dir == -itm.move_dir) {
					continue;
				}
				Vector2i next_t = cell.tile + try_dir;
				if (try_deliver_or_transfer(next_t, try_dir, itm, rem_time)) {
					record_cell_throughput(cell);
					if (to_remove_count < 8) {
						to_remove[to_remove_count++] = i;
					}
					cell.rr_idx = (idx + 1) % static_cast<int>(n_dirs);
					moved = true;
					break;
				}
			}
		}

		for (int i = static_cast<int>(to_remove_count) - 1; i >= 0; i--) {
			cell.items.erase(cell.items.begin() + static_cast<std::ptrdiff_t>(to_remove[static_cast<size_t>(i)]));
		}
		if (cell.items.empty()) {
			unmark_wire_active(tile);
		}
		return moved;
	}

	return false;
}

void FastWireSystem::step_sim(double dt_seconds, double speed_mult) {
	if (dt_seconds <= 0.0 || speed_mult <= 0.0) {
		return;
	}
	double eff_dt = dt_seconds * speed_mult;
	if (!std::isfinite(eff_dt) || eff_dt <= 0.0) {
		return;
	}

	anim_time += eff_dt;
	sim_tp_bucket = static_cast<uint64_t>(std::floor(anim_time * 4.0));

	if (!active_wires.empty()) {
		// Sub-step when max wire speed (16 tiles/s) * eff_dt > 0.5 tiles so fast Mk3 @ 4x scales accurately
		int substeps = std::clamp(static_cast<int>(std::ceil(eff_dt * 32.0)), 1, 16);
		double sub_dt = eff_dt / static_cast<double>(substeps);

		for (int s = 0; s < substeps; s++) {
			refresh_sim_order();

			// 1. Advance item progress
			bool any_ready = false;
			for (const Vector2i &t : _sim_order) {
				auto it = wire_grid.find(t);
				if (it == wire_grid.end()) {
					continue;
				}
				WireCell &cell = it->second;
				float delta_prog = static_cast<float>(cell_travel_rate(cell) * sub_dt);
				if (cell.type == WIRE_CLASSIC) {
					if (cell.has_item) {
						cell.item.progress += delta_prog;
						if (cell.item.progress >= 1.0f) {
							any_ready = true;
						}
					}
				} else if (cell.type == WIRE_CROSSING) {
					if (cell.has_x_item) {
						cell.x_item.progress += delta_prog;
						if (cell.x_item.progress >= 1.0f) {
							any_ready = true;
						}
					}
					if (cell.has_y_item) {
						cell.y_item.progress += delta_prog;
						if (cell.y_item.progress >= 1.0f) {
							any_ready = true;
						}
					}
				} else if (cell.type == WIRE_JUNCTION) {
					for (WireItem &itm : cell.items) {
						itm.progress += delta_prog;
						if (itm.progress >= 1.0f) {
							any_ready = true;
						}
					}
				}
			}

			if (!any_ready) {
				continue;
			}

			// 2. Multi-pass deterministic downstream cascade
			constexpr int MAX_CASCADES = 32;
			for (int pass = 0; pass < MAX_CASCADES; pass++) {
				bool moved_any = false;
				refresh_sim_order();

				for (const Vector2i &t : _sim_order) {
					if (push_items_for_cell(t)) {
						moved_any = true;
					}
				}
				if (!moved_any) {
					break;
				}
			}

			// 3. Clamp blocked items cleanly at 1.0 so they never accumulate backlog overshoot
			for (const Vector2i &t : active_wires) {
				auto it = wire_grid.find(t);
				if (it == wire_grid.end()) {
					continue;
				}
				WireCell &cell = it->second;
				if (cell.type == WIRE_CLASSIC && cell.has_item && cell.item.progress > 1.0f) {
					cell.item.progress = 1.0f;
				} else if (cell.type == WIRE_CROSSING) {
					if (cell.has_x_item && cell.x_item.progress > 1.0f) {
						cell.x_item.progress = 1.0f;
					}
					if (cell.has_y_item && cell.y_item.progress > 1.0f) {
						cell.y_item.progress = 1.0f;
					}
				} else if (cell.type == WIRE_JUNCTION) {
					for (WireItem &itm : cell.items) {
						if (itm.progress > 1.0f) {
							itm.progress = 1.0f;
						}
					}
				}
			}
		}
	}

	if (!wire_grid.empty()) {
		mark_dirty();
	}
}

// Wire editing & queries

void FastWireSystem::set_wire(Vector2i pos, Vector2i dir, int tier) {
	Vector2i clean_dir = sanitize_dir(dir);
	uint8_t clean_tier = clamp_tier(tier);

	auto it = wire_grid.find(pos);
	if (it != wire_grid.end() && it->second.type == WIRE_CLASSIC) {
		// Preserve in-flight item cleanly when rotating or upgrading tier
		it->second.dir = clean_dir;
		it->second.tier = clean_tier;
		sync_active_flag(it->second);
	} else {
		WireCell cell;
		cell.type = WIRE_CLASSIC;
		cell.tier = clean_tier;
		cell.tile = pos;
		cell.dir = clean_dir;
		cell.tp_last_bucket = sim_tp_bucket;
		wire_grid[pos] = cell;
		unmark_wire_active(pos);
		chunk_insert(pos);
	}
	notify_grid_changed(pos);
	mark_dirty();
}

void FastWireSystem::set_junction(Vector2i pos, const Variant &dir_or_dirs, int tier) {
	uint8_t clean_tier = clamp_tier(tier);
	std::vector<Vector2i> dirs;

	if (dir_or_dirs.get_type() == Variant::VECTOR2I) {
		dirs.push_back(sanitize_dir(dir_or_dirs));
	} else if (dir_or_dirs.get_type() == Variant::VECTOR2) {
		Vector2 v = dir_or_dirs;
		dirs.push_back(sanitize_dir(Vector2i(static_cast<int>(std::round(v.x)), static_cast<int>(std::round(v.y)))));
	} else if (dir_or_dirs.get_type() == Variant::ARRAY) {
		Array arr = dir_or_dirs;
		for (int i = 0; i < arr.size(); i++) {
			Variant elem = arr[i];
			Vector2i d;
			if (elem.get_type() == Variant::VECTOR2I) {
				d = sanitize_dir(elem);
			} else if (elem.get_type() == Variant::VECTOR2) {
				Vector2 v = elem;
				d = sanitize_dir(Vector2i(static_cast<int>(std::round(v.x)), static_cast<int>(std::round(v.y))));
			} else {
				continue;
			}
			bool exists = false;
			for (const Vector2i &ed : dirs) {
				if (ed == d) {
					exists = true;
					break;
				}
			}
			if (!exists) {
				dirs.push_back(d);
			}
		}
	}
	if (dirs.empty()) {
		dirs.push_back(Vector2i(1, 0));
	}

	auto it = wire_grid.find(pos);
	if (it != wire_grid.end() && it->second.type == WIRE_JUNCTION) {
		it->second.dirs = dirs;
		it->second.tier = clean_tier;
		it->second.rr_idx = 0;
		sync_active_flag(it->second);
	} else {
		WireCell cell;
		cell.type = WIRE_JUNCTION;
		cell.tier = clean_tier;
		cell.tile = pos;
		cell.dirs = dirs;
		cell.tp_last_bucket = sim_tp_bucket;
		wire_grid[pos] = cell;
		unmark_wire_active(pos);
		chunk_insert(pos);
	}
	notify_grid_changed(pos);
	mark_dirty();
}

void FastWireSystem::set_crossing(Vector2i pos, int tier) {
	uint8_t clean_tier = clamp_tier(tier);
	auto it = wire_grid.find(pos);
	if (it != wire_grid.end() && it->second.type == WIRE_CROSSING) {
		it->second.tier = clean_tier;
		sync_active_flag(it->second);
	} else {
		WireCell cell;
		cell.type = WIRE_CROSSING;
		cell.tier = clean_tier;
		cell.tile = pos;
		cell.tp_last_bucket = sim_tp_bucket;
		wire_grid[pos] = cell;
		unmark_wire_active(pos);
		chunk_insert(pos);
	}
	notify_grid_changed(pos);
	mark_dirty();
}

void FastWireSystem::add_junction_dir(Vector2i pos, Vector2i dir) {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end() || it->second.type != WIRE_JUNCTION) {
		return;
	}
	Vector2i clean_dir = sanitize_dir(dir);
	for (const Vector2i &d : it->second.dirs) {
		if (d == clean_dir) {
			return;
		}
	}
	it->second.dirs.push_back(clean_dir);
	notify_grid_changed(pos);
	mark_dirty();
}

void FastWireSystem::remove_wire(Vector2i pos) {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return;
	}
	wire_grid.erase(it);
	unmark_wire_active(pos);
	chunk_remove(pos);
	notify_grid_changed(pos);
	mark_dirty();
}

bool FastWireSystem::has_wire(Vector2i pos) const {
	return wire_grid.find(pos) != wire_grid.end();
}

String FastWireSystem::get_wire_type(Vector2i pos) const {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return String();
	}
	switch (it->second.type) {
		case WIRE_CLASSIC:
			return String("wire");
		case WIRE_JUNCTION:
			return String("junction");
		case WIRE_CROSSING:
			return String("crossing");
		default:
			return String();
	}
}

Vector2i FastWireSystem::get_wire_dir(Vector2i pos) const {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return Vector2i(0, 0);
	}
	if (it->second.type == WIRE_CLASSIC) {
		return it->second.dir;
	}
	if (it->second.type == WIRE_JUNCTION && !it->second.dirs.empty()) {
		return it->second.dirs[0];
	}
	return Vector2i(0, 0);
}

Array FastWireSystem::get_wire_dirs(Vector2i pos) const {
	Array arr;
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return arr;
	}
	const WireCell &cell = it->second;
	if (cell.type == WIRE_CLASSIC) {
		arr.push_back(cell.dir);
	} else if (cell.type == WIRE_JUNCTION) {
		for (const Vector2i &d : cell.dirs) {
			arr.push_back(d);
		}
	} else if (cell.type == WIRE_CROSSING) {
		arr.push_back(Vector2i(1, 0));
		arr.push_back(Vector2i(-1, 0));
		arr.push_back(Vector2i(0, 1));
		arr.push_back(Vector2i(0, -1));
	}
	return arr;
}

int FastWireSystem::get_wire_tier(Vector2i pos) const {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return 0;
	}
	return static_cast<int>(it->second.tier);
}

void FastWireSystem::set_wire_tier(Vector2i pos, int tier) {
	auto it = wire_grid.find(pos);
	if (it == wire_grid.end()) {
		return;
	}
	uint8_t clean_tier = clamp_tier(tier);
	if (it->second.tier != clean_tier) {
		it->second.tier = clean_tier;
		mark_dirty();
	}
}

Dictionary FastWireSystem::inspect_wire(Vector2i tile) const {
	Dictionary out;
	auto it = wire_grid.find(tile);
	if (it == wire_grid.end()) {
		out["has_wire"] = false;
		out["type"] = String();
		out["tier"] = 0;
		out["dirs"] = Array();
		out["item_count"] = 0;
		out["items"] = Array();
		out["throughput_ips"] = 0.0;
		return out;
	}

	const WireCell &cell = it->second;
	out["has_wire"] = true;
	out["type"] = get_wire_type(tile);
	out["tier"] = static_cast<int>(cell.tier);
	out["dirs"] = get_wire_dirs(tile);
	out["item_count"] = cell.item_count();
	out["throughput_ips"] = query_cell_throughput(cell);

	Array items_arr;
	auto append_item = [&items_arr](const WireItem &itm, const char *lane) {
		Dictionary d;
		d["kind"] = static_cast<int>(itm.value.kind);
		d["num"] = itm.value.get_num();
		d["den"] = itm.value.get_den();
		d["fval"] = itm.value.get_fval();
		d["err"] = static_cast<int>(itm.value.err);
		d["complexity"] = static_cast<int>(itm.value.complexity);
		d["progress"] = static_cast<double>(itm.progress);
		d["move_dir"] = itm.move_dir;
		d["lane"] = String(lane);
		d["display"] = format_value_short(itm.value, 12);
		items_arr.push_back(d);
	};

	if (cell.type == WIRE_CLASSIC && cell.has_item) {
		append_item(cell.item, "main");
	} else if (cell.type == WIRE_CROSSING) {
		if (cell.has_x_item) {
			append_item(cell.x_item, "x");
		}
		if (cell.has_y_item) {
			append_item(cell.y_item, "y");
		}
	} else if (cell.type == WIRE_JUNCTION) {
		for (const WireItem &itm : cell.items) {
			append_item(itm, "junction");
		}
	}
	out["items"] = items_arr;
	return out;
}

int FastWireSystem::get_wire_count() const {
	return static_cast<int>(wire_grid.size());
}

int FastWireSystem::get_active_item_count() const {
	int total = 0;
	for (const Vector2i &t : active_wires) {
		auto it = wire_grid.find(t);
		if (it != wire_grid.end()) {
			total += it->second.item_count();
		}
	}
	return total;
}

void FastWireSystem::clear() {
	wire_grid.clear();
	clear_active_wires();
	chunk_map.clear();
	port_bindings.clear();
	building_port_tiles.clear();
	pending_deliveries.clear();
	preview_points = Array();
	is_previewing = false;
	has_hover_tile = false;
	anim_time = 0.0;
	last_proc_anim_time = -1.0;
	sim_tp_bucket = 0;
	mark_dirty();
}

// Serialization

Array FastWireSystem::serialize_wires() const {
	std::vector<Vector2i> keys;
	keys.reserve(wire_grid.size());
	for (const auto &kv : wire_grid) {
		keys.push_back(kv.first);
	}
	std::sort(keys.begin(), keys.end(), tile_less);

	Array out;
	for (const Vector2i &t : keys) {
		const WireCell &cell = wire_grid.at(t);
		Array entry;
		entry.push_back(t.x);
		entry.push_back(t.y);
		entry.push_back(static_cast<int>(cell.type));
		entry.push_back(static_cast<int>(cell.tier));
		if (cell.type == WIRE_CLASSIC) {
			entry.push_back(cell.dir.x);
			entry.push_back(cell.dir.y);
		} else if (cell.type == WIRE_JUNCTION) {
			for (const Vector2i &d : cell.dirs) {
				entry.push_back(d.x);
				entry.push_back(d.y);
			}
		}
		out.push_back(entry);
	}
	return out;
}

void FastWireSystem::deserialize_wires(const Array &data) {
	wire_grid.clear();
	clear_active_wires();
	chunk_map.clear();

	for (int i = 0; i < data.size(); i++) {
		Variant v = data[i];
		if (v.get_type() == Variant::ARRAY) {
			Array entry = v;
			if (entry.size() < 4) {
				continue;
			}
			Vector2i pos(static_cast<int>(entry[0]), static_cast<int>(entry[1]));
			int type_int = static_cast<int>(entry[2]);
			uint8_t tier = clamp_tier(static_cast<int>(entry[3]));

			WireCell cell;
			cell.tile = pos;
			cell.tier = tier;
			cell.tp_last_bucket = sim_tp_bucket;

			if (type_int == WIRE_CLASSIC) {
				cell.type = WIRE_CLASSIC;
				if (entry.size() >= 6) {
					cell.dir = sanitize_dir(Vector2i(static_cast<int>(entry[4]), static_cast<int>(entry[5])));
				}
			} else if (type_int == WIRE_JUNCTION) {
				cell.type = WIRE_JUNCTION;
				for (int j = 4; j + 1 < entry.size(); j += 2) {
					Vector2i d = sanitize_dir(Vector2i(static_cast<int>(entry[j]), static_cast<int>(entry[j + 1])));
					cell.dirs.push_back(d);
				}
				if (cell.dirs.empty()) {
					cell.dirs.push_back(Vector2i(1, 0));
				}
			} else if (type_int == WIRE_CROSSING) {
				cell.type = WIRE_CROSSING;
			} else {
				continue;
			}

			wire_grid[pos] = cell;
			chunk_insert(pos);
		} else if (v.get_type() == Variant::DICTIONARY) {
			Dictionary d = v;
			Vector2i pos(static_cast<int>(d.get("x", 0)), static_cast<int>(d.get("y", 0)));
			int type_int = static_cast<int>(d.get("type", 0));
			uint8_t tier = clamp_tier(static_cast<int>(d.get("tier", 1)));

			WireCell cell;
			cell.tile = pos;
			cell.tier = tier;
			cell.tp_last_bucket = sim_tp_bucket;

			if (type_int == WIRE_CLASSIC) {
				cell.type = WIRE_CLASSIC;
				cell.dir = sanitize_dir(Vector2i(static_cast<int>(d.get("dx", 1)), static_cast<int>(d.get("dy", 0))));
			} else if (type_int == WIRE_CROSSING) {
				cell.type = WIRE_CROSSING;
			} else if (type_int == WIRE_JUNCTION) {
				cell.type = WIRE_JUNCTION;
				Array dirs = d.get("dirs", Array());
				for (int j = 0; j + 1 < dirs.size(); j += 2) {
					cell.dirs.push_back(sanitize_dir(Vector2i(static_cast<int>(dirs[j]), static_cast<int>(dirs[j + 1]))));
				}
				if (cell.dirs.empty()) {
					cell.dirs.push_back(Vector2i(1, 0));
				}
			} else {
				continue;
			}
			wire_grid[pos] = cell;
			chunk_insert(pos);
		}
	}

	// Rebuild geometry cache for all wires
	for (auto &kv : wire_grid) {
		trigger_cache_update(kv.second);
	}
	mark_dirty();
}

Array FastWireSystem::serialize_items() const {
	std::vector<Vector2i> keys;
	keys.reserve(active_wires.size());
	for (const Vector2i &t : active_wires) {
		keys.push_back(t);
	}
	std::sort(keys.begin(), keys.end(), tile_less);

	Array out;
	auto push_item = [&out](Vector2i t, int lane, const WireItem &itm) {
		Array entry;
		entry.resize(12);
		entry[0] = t.x;
		entry[1] = t.y;
		entry[2] = lane; // 0=main/x, 1=y, 2=junction
		entry[3] = static_cast<double>(itm.progress);
		entry[4] = itm.move_dir.x;
		entry[5] = itm.move_dir.y;
		entry[6] = static_cast<int>(itm.value.kind);
		entry[7] = itm.value.get_num();
		entry[8] = itm.value.get_den();
		entry[9] = itm.value.get_fval();
		entry[10] = static_cast<int>(itm.value.err);
		entry[11] = static_cast<int>(itm.value.complexity);
		out.push_back(entry);
	};

	for (const Vector2i &t : keys) {
		auto it = wire_grid.find(t);
		if (it == wire_grid.end()) {
			continue;
		}
		const WireCell &cell = it->second;
		if (cell.type == WIRE_CLASSIC && cell.has_item) {
			push_item(t, 0, cell.item);
		} else if (cell.type == WIRE_CROSSING) {
			if (cell.has_x_item) {
				push_item(t, 0, cell.x_item);
			}
			if (cell.has_y_item) {
				push_item(t, 1, cell.y_item);
			}
		} else if (cell.type == WIRE_JUNCTION) {
			for (const WireItem &itm : cell.items) {
				push_item(t, 2, itm);
			}
		}
	}
	return out;
}

void FastWireSystem::deserialize_items(const Array &data) {
	// Clear existing items without removing wires
	for (const Vector2i &t : active_wires) {
		auto it = wire_grid.find(t);
		if (it == wire_grid.end()) {
			continue;
		}
		WireCell &cell = it->second;
		cell.has_item = false;
		cell.has_x_item = false;
		cell.has_y_item = false;
		cell.items.clear();
	}
	clear_active_wires();

	for (int i = 0; i < data.size(); i++) {
		Variant v = data[i];
		if (v.get_type() != Variant::ARRAY) {
			continue;
		}
		Array entry = v;
		if (entry.size() < 12) {
			continue;
		}
		Vector2i tile(static_cast<int>(entry[0]), static_cast<int>(entry[1]));
		float prog = std::clamp(static_cast<float>(static_cast<double>(entry[3])), 0.0f, 0.99f);
		Vector2i move_dir(static_cast<int>(entry[4]), static_cast<int>(entry[5]));
		WireItem incoming;
		incoming.value = MathValuePOD::make(
				static_cast<int>(entry[6]),
				static_cast<int64_t>(entry[7]),
				static_cast<int64_t>(entry[8]),
				static_cast<double>(entry[9]),
				static_cast<int>(entry[10]),
				static_cast<int>(entry[11]));
		incoming.label_dirty = true;
		accept_item_internal(tile, move_dir, incoming, prog);
	}
	mark_dirty();
}

// Rendering helpers (Zero-Node Batched _draw)

void FastWireSystem::draw_chevron(Vector2 pos, float angle, float half_len, Color color, float width) {
	float c = std::cos(angle);
	float s = std::sin(angle);
	Vector2 fwd(c, s);
	Vector2 right(-s, c);

	Vector2 tip = pos + fwd * (half_len * 0.70f);
	Vector2 wing_a = pos - fwd * (half_len * 0.55f) + right * (half_len * 0.78f);
	Vector2 wing_b = pos - fwd * (half_len * 0.55f) - right * (half_len * 0.78f);

	if (scratch_chevron_pts.size() != 3) {
		scratch_chevron_pts.resize(3);
	}
	Vector2 *dst = scratch_chevron_pts.ptrw();
	dst[0] = wing_a;
	dst[1] = tip;
	dst[2] = wing_b;
	draw_polyline(scratch_chevron_pts, color, width, true);
}

void FastWireSystem::draw_pill(Vector2 center, float w, float h, Color color) {
	float r = h * 0.5f;
	float hs = std::max(0.0f, (w - h) * 0.5f);
	float ch = r * 0.41421356f; // tan(22.5 deg) -> exact 8-vertex chamfered octagon/pill
	float rx = hs + r;
	float cx = hs + ch;

	if (scratch_pill_pts.size() != 8) {
		scratch_pill_pts.resize(8);
	}
	Vector2 *dst = scratch_pill_pts.ptrw();
	dst[0] = Vector2(center.x - cx, center.y - r);
	dst[1] = Vector2(center.x + cx, center.y - r);
	dst[2] = Vector2(center.x + rx, center.y - ch);
	dst[3] = Vector2(center.x + rx, center.y + ch);
	dst[4] = Vector2(center.x + cx, center.y + r);
	dst[5] = Vector2(center.x - cx, center.y + r);
	dst[6] = Vector2(center.x - rx, center.y + ch);
	dst[7] = Vector2(center.x - rx, center.y - ch);
	draw_colored_polygon(scratch_pill_pts, color);
}

void FastWireSystem::draw_math_item_full(Vector2 pos, const WireItem &item, float cached_ascent) {
	BadgeStyle style = resolve_badge_style(item, anim_time);

	String fallback_label;
	const String &text = !item.label_dirty
			? item.cached_label
			: (fallback_label = (style.is_error ? String("ERR") : format_value_short(item.value, 5)));

	constexpr int font_size = 9;
	constexpr float box_h = 12.0f;
	constexpr float char_w = 5.6f;
	constexpr float min_w = 12.2f;
	constexpr float max_w = 36.0f;
	constexpr float rim_pad = 2.0f;
	float box_w = std::clamp(std::max(min_w, static_cast<float>(text.length()) * char_w + 6.2f), min_w, max_w);

	// Soft drop shadow behind pill (8-vertex octagon/pill)
	draw_pill(pos + Vector2(1.0f, 1.5f), box_w + rim_pad, box_h + rim_pad, BADGE_SHADOW);

	// Soft luminous outer halo for primes & pulsing error warning
	if (style.is_prime_gold) {
		float shimmer = static_cast<float>(std::sin(anim_time * 3.8 + static_cast<double>(pos.x) * 0.06 + static_cast<double>(pos.y) * 0.04));
		float halo_a = 0.22f + 0.08f * shimmer;
		draw_pill(pos, box_w + 5.6f, box_h + 5.6f, Color(BADGE_PRIME_RIM, halo_a));
	} else if (style.is_error) {
		float err_a = 0.20f + 0.14f * (0.5f + 0.5f * static_cast<float>(std::sin(anim_time * 5.0)));
		draw_pill(pos, box_w + 5.0f, box_h + 5.0f, Color(BADGE_ERR_RIM, err_a));
	}

	// Crisp 1px luminous rim + deep badge fill
	draw_pill(pos, box_w + rim_pad, box_h + rim_pad, style.rim);
	draw_pill(pos, box_w, box_h, style.fill);

	// Subtle upper sheen at close zoom for enamel-pill polish
	float sheen_w = std::max(2.0f, box_w - box_h * 0.75f);
	draw_line(
			Vector2(pos.x - sheen_w * 0.5f, pos.y - box_h * 0.5f + 1.3f),
			Vector2(pos.x + sheen_w * 0.5f, pos.y - box_h * 0.5f + 1.3f),
			Color(1.0f, 1.0f, 1.0f, 0.11f),
			1.0f,
			true);

	if (cached_font.is_valid()) {
		Vector2 text_pos(pos.x - box_w * 0.5f, pos.y + cached_ascent * 0.36f);
		draw_string(cached_font, text_pos, text, HORIZONTAL_ALIGNMENT_CENTER, box_w, font_size, style.text);
	}

	// Subtle golden sparkle glint on upper-right rim for primes at full zoom
	if (style.is_prime_gold) {
		float tw = 0.55f + 0.45f * static_cast<float>(std::sin(anim_time * 4.5 + static_cast<double>(pos.x) * 0.09 + static_cast<double>(pos.y) * 0.07));
		float arm = 1.3f + 0.7f * tw;
		Vector2 glint(pos.x + box_w * 0.5f - 1.2f, pos.y - box_h * 0.5f + 0.6f);
		Color spark(1.0f, 0.96f, 0.78f, 0.55f + 0.40f * tw);
		draw_line(glint + Vector2(-arm, 0.0f), glint + Vector2(arm, 0.0f), spark, 0.9f, true);
		draw_line(glint + Vector2(0.0f, -arm), glint + Vector2(0.0f, arm), spark, 0.9f, true);
	}
}

void FastWireSystem::draw_wire_preview(Vector2i p, Vector2i in_dir, Vector2i out_dir) {
	Vector2 center = wire_tile_to_pos(p);
	uint8_t tier = clamp_tier(preview_tier);
	Color c_core = tier_fill_color(tier);
	Color c_pulse = tier_pulse_color(tier);
	Color c_glow(c_core, 0.28f);
	Color c_track(CONDUIT_TRACK_BG, 0.58f);
	Color c_dash(c_core.lightened(0.15f), 0.90f);
	Color c_arrow(c_pulse, 0.95f);

	if (preview_wire_type == WIRE_CROSSING) {
		Vector2 hl = center + Vector2(-8.0f, 0.0f);
		Vector2 hr = center + Vector2(8.0f, 0.0f);
		Vector2 vt = center + Vector2(0.0f, -8.0f);
		Vector2 vb = center + Vector2(0.0f, 8.0f);

		draw_line(hl, hr, c_glow, 8.2f);
		draw_line(hl, hr, c_track, 6.0f);
		draw_dashed_line(hl, hr, Color(c_dash, 0.65f), 2.4f, 2.6f, true, true);

		draw_rect(Rect2(center - Vector2(4.4f, 5.0f), Vector2(8.8f, 10.0f)), Color(0.02f, 0.04f, 0.09f, 0.68f), true);

		draw_line(vt, vb, c_glow, 8.4f);
		draw_line(vt, vb, c_track, 6.0f);
		draw_dashed_line(vt, vb, c_dash, 2.6f, 2.6f, true, true);
		draw_line(center + Vector2(-4.0f, -5.5f), center + Vector2(-4.0f, 5.5f), Color(BRIDGE_GUARD_RAIL, 0.75f), 1.1f);
		draw_line(center + Vector2(4.0f, -5.5f), center + Vector2(4.0f, 5.5f), Color(BRIDGE_GUARD_RAIL, 0.75f), 1.1f);
		return;
	}
	if (preview_wire_type == WIRE_JUNCTION) {
		Vector2 end_pt = center + Vector2(out_dir) * 8.0f;
		draw_line(center, end_pt, c_glow, 8.2f);
		draw_dashed_line(center, end_pt, c_dash, 2.6f, 2.6f, true, true);
		draw_circle(center, 6.2f, Color(BRASS_RING, 0.30f));
		draw_circle(center, 5.4f, Color(BRASS_RING, 0.72f));
		draw_circle(center, 3.6f, c_track);
		draw_circle(center, 2.0f, Color(c_core, 0.85f));
		Vector2 dv = Vector2(out_dir).normalized();
		draw_chevron(center + dv * 6.0f, dv.angle(), 3.0f, c_arrow, 1.6f);
		return;
	}

	Vector2 p0 = center - Vector2(in_dir) * 8.0f;
	Vector2 p1 = center;
	Vector2 p2 = center + Vector2(out_dir) * 8.0f;
	PackedVector2Array pts = get_bezier_points(p0, p1, p2, 6);
	draw_multiline(pts, c_glow, 8.4f);
	draw_multiline(pts, c_track, 6.0f);
	const Vector2 *raw = pts.ptr();
	int64_t n = pts.size();
	for (int64_t i = 0; i + 1 < n; i += 2) {
		draw_dashed_line(raw[i], raw[i + 1], c_dash, 2.6f, 2.8f, true, true);
	}
	Vector2 tangent = p2 - p0;
	float ang = (tangent.length_squared() > 0.001f) ? tangent.angle() : Vector2(out_dir).angle();
	draw_chevron(center, ang, 3.9f, Color(c_core, 0.40f), 3.0f);
	draw_chevron(center, ang, 3.9f, c_arrow, 1.6f);
}

void FastWireSystem::_draw() {
	Viewport *vp = get_viewport();
	Transform2D canvas_xform = get_canvas_transform();
	last_canvas_transform = canvas_xform;
	last_proc_anim_time = anim_time;
	visual_dirty = false;

	float zoom = canvas_xform.get_scale().x;
	if (!std::isfinite(zoom) || zoom <= 0.0001f) {
		zoom = 1.0f;
	}

	// Compute frustum culling bounds in world coordinates
	Rect2 view_rect;
	bool has_view_rect = false;
	if (vp != nullptr) {
		Vector2 vp_size = get_viewport_rect().get_size();
		if (vp_size.x > 0.0f && vp_size.y > 0.0f) {
			Transform2D inv_xform = canvas_xform.affine_inverse();
			Vector2 c0 = inv_xform.xform(Vector2(0.0f, 0.0f));
			Vector2 c1 = inv_xform.xform(Vector2(vp_size.x, 0.0f));
			Vector2 c2 = inv_xform.xform(Vector2(0.0f, vp_size.y));
			Vector2 c3 = inv_xform.xform(vp_size);

			float min_x = std::min({ c0.x, c1.x, c2.x, c3.x }) - 32.0f;
			float min_y = std::min({ c0.y, c1.y, c2.y, c3.y }) - 32.0f;
			float max_x = std::max({ c0.x, c1.x, c2.x, c3.x }) + 32.0f;
			float max_y = std::max({ c0.y, c1.y, c2.y, c3.y }) + 32.0f;
			view_rect = Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y));
			has_view_rect = true;
		}
	}

	// Collect visible wire cells using 16x16 spatial chunk_map (O(visible), reusing scratch buffers)
	scratch_visible_cells.clear();
	if (has_view_rect && !wire_grid.empty()) {
		int min_tx = static_cast<int>(std::floor(view_rect.position.x / TILE_PX));
		int min_ty = static_cast<int>(std::floor(view_rect.position.y / TILE_PX));
		int max_tx = static_cast<int>(std::floor((view_rect.position.x + view_rect.size.x) / TILE_PX));
		int max_ty = static_cast<int>(std::floor((view_rect.position.y + view_rect.size.y) / TILE_PX));

		int min_cx = floor_div16(min_tx);
		int min_cy = floor_div16(min_ty);
		int max_cx = floor_div16(max_tx);
		int max_cy = floor_div16(max_ty);

		auto collect_chunk = [&](int cx, int cy, const std::vector<Vector2i> &tiles) {
			const bool interior = (cx > min_cx && cx < max_cx && cy > min_cy && cy < max_cy);
			if (interior) {
				for (const Vector2i &t : tiles) {
					auto wit = wire_grid.find(t);
					if (wit != wire_grid.end()) {
						scratch_visible_cells.push_back(&wit->second);
					}
				}
			} else {
				for (const Vector2i &t : tiles) {
					if (t.x >= min_tx && t.x <= max_tx && t.y >= min_ty && t.y <= max_ty) {
						auto wit = wire_grid.find(t);
						if (wit != wire_grid.end()) {
							scratch_visible_cells.push_back(&wit->second);
						}
					}
				}
			}
		};

		int64_t chunk_span = static_cast<int64_t>(max_cx - min_cx + 1) * static_cast<int64_t>(max_cy - min_cy + 1);
		if (chunk_span > 0 && static_cast<size_t>(chunk_span) <= chunk_map.size()) {
			for (int cy = min_cy; cy <= max_cy; cy++) {
				for (int cx = min_cx; cx <= max_cx; cx++) {
					auto cit = chunk_map.find(Vector2i(cx, cy));
					if (cit != chunk_map.end()) {
						collect_chunk(cx, cy, cit->second);
					}
				}
			}
		} else {
			for (const auto &ckv : chunk_map) {
				const Vector2i &ck = ckv.first;
				if (ck.x >= min_cx && ck.x <= max_cx && ck.y >= min_cy && ck.y <= max_cy) {
					collect_chunk(ck.x, ck.y, ckv.second);
				}
			}
		}
	} else {
		scratch_visible_cells.reserve(wire_grid.size());
		for (const auto &kv : wire_grid) {
			scratch_visible_cells.push_back(&kv.second);
		}
	}

	// Pass 1: Partition visible cells by kind and tier + count visible items (zero-allocation reuse)
	for (int ti = 0; ti < 3; ti++) {
		scratch_classic_cells[ti].clear();
	}
	scratch_junctions.clear();
	scratch_crossings.clear();
	scratch_cells_with_items.clear();

	int visible_item_count = 0;
	for (const WireCell *cell : scratch_visible_cells) {
		int ic = cell->item_count();
		if (ic > 0) {
			scratch_cells_with_items.push_back(cell);
			visible_item_count += ic;
		}
		if (cell->type == WIRE_CLASSIC) {
			if (!debug_mode) {
				int tier_idx = std::clamp(static_cast<int>(cell->tier) - 1, 0, 2);
				scratch_classic_cells[tier_idx].push_back(cell);
			}
		} else if (cell->type == WIRE_JUNCTION) {
			scratch_junctions.push_back(cell);
		} else if (cell->type == WIRE_CROSSING) {
			scratch_crossings.push_back(cell);
		}
	}

	if (debug_mode) {
		for (const WireCell *cell : scratch_visible_cells) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color c = tier_fill_color(cell->tier);
			draw_rect(Rect2(center - Vector2(4.0f, 4.0f), Vector2(8.0f, 8.0f)), c, true);
			if (cell->type == WIRE_CLASSIC) {
				draw_line(center, center + Vector2(cell->dir) * 8.0f, Color(1.0f, 1.0f, 1.0f), 1.8f);
			}
		}
	} else {
		// Pack classic conduit geometry per tier in one linear pass (exact sizing, zero quadratic growth)
		for (int ti = 0; ti < 3; ti++) {
			int64_t total_pts = 0;
			for (const WireCell *cell : scratch_classic_cells[ti]) {
				total_pts += cell->cache_pts.size();
			}
			if (total_pts == 0) {
				if (!scratch_classic_batches[ti].is_empty()) {
					scratch_classic_batches[ti].resize(0);
				}
				continue;
			}
			scratch_classic_batches[ti].resize(total_pts);
			Vector2 *dst = scratch_classic_batches[ti].ptrw();
			int64_t offset = 0;
			for (const WireCell *cell : scratch_classic_cells[ti]) {
				int64_t n = cell->cache_pts.size();
				if (n > 0) {
					const Vector2 *src = cell->cache_pts.ptr();
					std::copy(src, src + n, dst + offset);
					offset += n;
				}
			}
		}

		// Layer 1a: Subtle architectural rail edge (#24344F) across all tiers so transitions fuse cleanly
		for (int ti = 0; ti < 3; ti++) {
			if (!scratch_classic_batches[ti].is_empty()) {
				draw_multiline(scratch_classic_batches[ti], CONDUIT_RAIL_EDGE, 8.8f);
			}
		}
		// Layer 1b: Recessed conduit track (#121C2E)
		for (int ti = 0; ti < 3; ti++) {
			if (!scratch_classic_batches[ti].is_empty()) {
				draw_multiline(scratch_classic_batches[ti], CONDUIT_TRACK_BG, 6.8f);
			}
		}
		// Layer 1c-e: Soft luminous inner aura, crisp tier core, and fine specular filament
		for (int ti = 0; ti < 3; ti++) {
			if (scratch_classic_batches[ti].is_empty()) {
				continue;
			}
			uint8_t tier = static_cast<uint8_t>(ti + 1);
			Color core = tier_fill_color(tier);
			if (zoom >= 0.40f) {
				draw_multiline(scratch_classic_batches[ti], Color(core, 0.24f), 4.6f);
			}
			draw_multiline(scratch_classic_batches[ti], Color(core, 0.94f), 2.4f);
			if (zoom >= 0.55f) {
				draw_multiline(scratch_classic_batches[ti], Color(tier_pulse_color(tier), 0.26f), 1.0f);
			}
		}

		// Layer 1f: Smooth, tile-continuous traveling directional chevron pulses (batched per tier)
		if (zoom >= 0.35f) {
			static constexpr double TIER_WAVE_SPEED[3] = { 1.25, 2.15, 3.30 };
			constexpr float HALF_LEN = 2.75f;
			for (int ti = 0; ti < 3; ti++) {
				const auto &tier_cells = scratch_classic_cells[ti];
				if (tier_cells.empty()) {
					continue;
				}
				double frac = std::fmod(anim_time * TIER_WAVE_SPEED[ti], 1.0);
				if (frac < 0.0) {
					frac += 1.0;
				}
				float t = static_cast<float>(frac);
				int64_t needed = static_cast<int64_t>(tier_cells.size()) * 4;
				scratch_chevron_batches[ti].resize(needed);
				Vector2 *dst = scratch_chevron_batches[ti].ptrw();
				int64_t idx = 0;
				for (const WireCell *cell : tier_cells) {
					Vector2 q0 = cell->cache_p0.lerp(cell->cache_p1, t);
					Vector2 q1 = cell->cache_p1.lerp(cell->cache_p2, t);
					Vector2 pos = q0.lerp(q1, t);
					Vector2 deriv = q1 - q0;
					Vector2 fwd = (deriv.length_squared() > 1e-6f)
							? deriv.normalized()
							: Vector2(std::cos(cell->cache_arrow_angle), std::sin(cell->cache_arrow_angle));
					Vector2 right(-fwd.y, fwd.x);
					Vector2 tip = pos + fwd * (HALF_LEN * 0.65f);
					Vector2 wing_a = pos - fwd * (HALF_LEN * 0.55f) + right * (HALF_LEN * 0.80f);
					Vector2 wing_b = pos - fwd * (HALF_LEN * 0.55f) - right * (HALF_LEN * 0.80f);
					dst[idx++] = wing_a;
					dst[idx++] = tip;
					dst[idx++] = tip;
					dst[idx++] = wing_b;
				}
				uint8_t tier = static_cast<uint8_t>(ti + 1);
				draw_multiline(scratch_chevron_batches[ti], Color(tier_fill_color(tier), 0.34f), 2.6f, true);
				draw_multiline(scratch_chevron_batches[ti], Color(tier_pulse_color(tier), 0.88f), 1.35f, true);
			}
		}

		// JUNCTION hubs: batch all incoming/outgoing arms & exit chevrons into draw_multiline_colors
		if (!scratch_junctions.empty()) {
			int64_t arm_segs = 0;
			int64_t chev_segs = 0;
			const bool draw_junc_chevs = (zoom >= 0.30f);
			for (const WireCell *cell : scratch_junctions) {
				uint8_t mask = cell->cache_in_mask;
				for (int bit = 0; bit < 8; bit++) {
					if (mask & static_cast<uint8_t>(1U << bit)) {
						arm_segs++;
					}
				}
				arm_segs += static_cast<int64_t>(cell->dirs.size());
				if (draw_junc_chevs) {
					chev_segs += static_cast<int64_t>(cell->dirs.size()) * 2;
				}
			}

			if (arm_segs > 0) {
				scratch_junc_arm_pts.resize(arm_segs * 2);
				scratch_junc_arm_aura_cols.resize(arm_segs);
				scratch_junc_arm_core_cols.resize(arm_segs);
				Vector2 *p_dst = scratch_junc_arm_pts.ptrw();
				Color *a_dst = scratch_junc_arm_aura_cols.ptrw();
				Color *c_dst = scratch_junc_arm_core_cols.ptrw();
				int64_t pi = 0;
				int64_t si = 0;

				for (const WireCell *cell : scratch_junctions) {
					Vector2 center = wire_tile_to_pos(cell->tile);
					Color fill_c = tier_fill_color(cell->tier);
					Color aura_c(fill_c, 0.24f);
					uint8_t mask = cell->cache_in_mask;
					for (int bit = 0; bit < 8; bit++) {
						if (mask & static_cast<uint8_t>(1U << bit)) {
							p_dst[pi++] = center - Vector2(WIRE_DIRS[static_cast<size_t>(bit)]) * 8.0f;
							p_dst[pi++] = center;
							a_dst[si] = aura_c;
							c_dst[si] = fill_c;
							si++;
						}
					}
					for (const Vector2i &d : cell->dirs) {
						p_dst[pi++] = center;
						p_dst[pi++] = center + Vector2(d) * 8.0f;
						a_dst[si] = aura_c;
						c_dst[si] = fill_c;
						si++;
					}
				}

				draw_multiline(scratch_junc_arm_pts, CONDUIT_RAIL_EDGE, 8.8f);
				draw_multiline(scratch_junc_arm_pts, CONDUIT_TRACK_BG, 6.8f);
				if (zoom >= 0.40f) {
					draw_multiline_colors(scratch_junc_arm_pts, scratch_junc_arm_aura_cols, 4.6f);
				}
				draw_multiline_colors(scratch_junc_arm_pts, scratch_junc_arm_core_cols, 2.4f);
			}

			// Circular brass-ringed hub nodes
			if (zoom < 0.40f) {
				for (const WireCell *cell : scratch_junctions) {
					Vector2 center = wire_tile_to_pos(cell->tile);
					draw_circle(center, 5.6f, BRASS_RING);
					draw_circle(center, 2.4f, tier_fill_color(cell->tier));
				}
			} else {
				for (const WireCell *cell : scratch_junctions) {
					Vector2 center = wire_tile_to_pos(cell->tile);
					Color fill_c = tier_fill_color(cell->tier);
					Color pulse_c = tier_pulse_color(cell->tier);
					draw_circle(center + Vector2(0.7f, 1.0f), 6.2f, Color(0.0f, 0.0f, 0.0f, 0.38f));
					draw_circle(center, 6.1f, BRASS_OUTER_RIM);
					draw_circle(center, 5.2f, BRASS_RING);
					if (zoom >= 0.50f) {
						draw_arc(center, 4.9f, -2.5f, -0.6f, 8, BRASS_HIGHLIGHT, 1.0f, true);
					}
					draw_circle(center, 3.6f, CONDUIT_TRACK_BG);
					draw_circle(center, 2.7f, Color(fill_c, 0.38f));
					draw_circle(center, 1.8f, fill_c);
					draw_circle(center, 0.85f, pulse_c);
				}
			}

			// Batched directional exit chevrons for EVERY outgoing dir in cell->dirs
			if (chev_segs > 0) {
				constexpr float HALF_LEN = 2.6f;
				scratch_junc_chev_pts.resize(chev_segs * 2);
				scratch_junc_chev_cols.resize(chev_segs);
				Vector2 *p_dst = scratch_junc_chev_pts.ptrw();
				Color *c_dst = scratch_junc_chev_cols.ptrw();
				int64_t pi = 0;
				int64_t si = 0;
				for (const WireCell *cell : scratch_junctions) {
					Vector2 center = wire_tile_to_pos(cell->tile);
					Color pulse_c = tier_pulse_color(cell->tier);
					for (const Vector2i &d : cell->dirs) {
						Vector2 fwd = Vector2(d).normalized();
						Vector2 right(-fwd.y, fwd.x);
						Vector2 chev_pos = center + fwd * 6.3f;
						Vector2 tip = chev_pos + fwd * (HALF_LEN * 0.70f);
						Vector2 wing_a = chev_pos - fwd * (HALF_LEN * 0.55f) + right * (HALF_LEN * 0.78f);
						Vector2 wing_b = chev_pos - fwd * (HALF_LEN * 0.55f) - right * (HALF_LEN * 0.78f);
						p_dst[pi++] = wing_a;
						p_dst[pi++] = tip;
						c_dst[si++] = pulse_c;
						p_dst[pi++] = tip;
						p_dst[pi++] = wing_b;
						c_dst[si++] = pulse_c;
					}
				}
				draw_multiline(scratch_junc_chev_pts, Color(0.04f, 0.07f, 0.12f, 0.80f), 2.5f, true);
				draw_multiline_colors(scratch_junc_chev_pts, scratch_junc_chev_cols, 1.4f, true);
			}
		}

		// CROSSING dual-bridge bars (fully batched across all visible crossings)
		if (!scratch_crossings.empty()) {
			const int64_t n_cross = static_cast<int64_t>(scratch_crossings.size());
			const bool draw_aura = (zoom >= 0.40f);
			const bool draw_ticks = (zoom >= 0.45f);
			const bool draw_spec = (zoom >= 0.55f);
			const bool draw_rails = (zoom >= 0.35f);
			const bool draw_rivets = (zoom >= 0.65f);

			scratch_cross_h_pts.resize(n_cross * 2);
			scratch_cross_h_core_cols.resize(n_cross);
			scratch_cross_sh_inner_pts.resize(n_cross * 2);
			scratch_cross_v_pts.resize(n_cross * 2);
			scratch_cross_v_core_cols.resize(n_cross);
			if (draw_aura) {
				scratch_cross_h_aura_cols.resize(n_cross);
				scratch_cross_v_aura_cols.resize(n_cross);
				scratch_cross_sh_outer_pts.resize(n_cross * 2);
			}
			if (draw_ticks) {
				scratch_cross_tick_pts.resize(n_cross * 4);
				scratch_cross_tick_cols.resize(n_cross * 2);
			}
			if (draw_spec) {
				scratch_cross_v_spec_cols.resize(n_cross);
			}
			if (draw_rails) {
				scratch_cross_rail_pts.resize(n_cross * 4);
			}
			if (draw_rivets) {
				scratch_cross_rivet_pts.resize(n_cross * 8);
			}

			Vector2 *hp = scratch_cross_h_pts.ptrw();
			Color *hc = scratch_cross_h_core_cols.ptrw();
			Color *ha = draw_aura ? scratch_cross_h_aura_cols.ptrw() : nullptr;
			Vector2 *tp = draw_ticks ? scratch_cross_tick_pts.ptrw() : nullptr;
			Color *tc = draw_ticks ? scratch_cross_tick_cols.ptrw() : nullptr;
			Vector2 *so = draw_aura ? scratch_cross_sh_outer_pts.ptrw() : nullptr;
			Vector2 *si_pts = scratch_cross_sh_inner_pts.ptrw();
			Vector2 *vp_pts = scratch_cross_v_pts.ptrw();
			Color *vc = scratch_cross_v_core_cols.ptrw();
			Color *va = draw_aura ? scratch_cross_v_aura_cols.ptrw() : nullptr;
			Color *vs = draw_spec ? scratch_cross_v_spec_cols.ptrw() : nullptr;
			Vector2 *rp = draw_rails ? scratch_cross_rail_pts.ptrw() : nullptr;
			Vector2 *rv = draw_rivets ? scratch_cross_rivet_pts.ptrw() : nullptr;

			for (int64_t i = 0; i < n_cross; i++) {
				const WireCell *cell = scratch_crossings[static_cast<size_t>(i)];
				Vector2 center = wire_tile_to_pos(cell->tile);
				Color fill_c = tier_fill_color(cell->tier);
				Color pulse_c = tier_pulse_color(cell->tier);
				Color lower_core = fill_c.darkened(0.28f);
				Color upper_core = fill_c.lightened(0.08f);

				int64_t p2 = i * 2;
				hp[p2] = center + Vector2(-8.0f, 0.0f);
				hp[p2 + 1] = center + Vector2(8.0f, 0.0f);
				hc[i] = lower_core;
				if (draw_aura) {
					ha[i] = Color(lower_core, 0.22f);
					so[p2] = center + Vector2(-6.2f, 0.0f);
					so[p2 + 1] = center + Vector2(6.2f, 0.0f);
				}

				if (draw_ticks) {
					Color under_tick(pulse_c, 0.42f);
					int64_t t4 = i * 4;
					tp[t4] = center + Vector2(-6.8f, 0.0f);
					tp[t4 + 1] = center + Vector2(-5.4f, 0.0f);
					tp[t4 + 2] = center + Vector2(5.4f, 0.0f);
					tp[t4 + 3] = center + Vector2(6.8f, 0.0f);
					tc[p2] = under_tick;
					tc[p2 + 1] = under_tick;
				}

				si_pts[p2] = center + Vector2(-4.9f, 0.0f);
				si_pts[p2 + 1] = center + Vector2(4.9f, 0.0f);

				vp_pts[p2] = center + Vector2(0.0f, -8.0f);
				vp_pts[p2 + 1] = center + Vector2(0.0f, 8.0f);
				vc[i] = upper_core;
				if (draw_aura) {
					va[i] = Color(upper_core, 0.28f);
				}
				if (draw_spec) {
					vs[i] = Color(pulse_c, 0.30f);
				}

				if (draw_rails) {
					int64_t r4 = i * 4;
					rp[r4] = center + Vector2(-4.2f, -6.2f);
					rp[r4 + 1] = center + Vector2(-4.2f, 6.2f);
					rp[r4 + 2] = center + Vector2(4.2f, -6.2f);
					rp[r4 + 3] = center + Vector2(4.2f, 6.2f);
				}

				if (draw_rivets) {
					int64_t v8 = i * 8;
					rv[v8] = center + Vector2(-4.95f, -5.6f);
					rv[v8 + 1] = center + Vector2(-3.45f, -5.6f);
					rv[v8 + 2] = center + Vector2(3.45f, -5.6f);
					rv[v8 + 3] = center + Vector2(4.95f, -5.6f);
					rv[v8 + 4] = center + Vector2(-4.95f, 5.6f);
					rv[v8 + 5] = center + Vector2(-3.45f, 5.6f);
					rv[v8 + 6] = center + Vector2(3.45f, 5.6f);
					rv[v8 + 7] = center + Vector2(4.95f, 5.6f);
				}
			}

			// 1. Horizontal X-lane (underpass)
			draw_multiline(scratch_cross_h_pts, CONDUIT_RAIL_EDGE, 8.8f);
			draw_multiline(scratch_cross_h_pts, CONDUIT_TRACK_BG, 6.8f);
			if (draw_aura) {
				draw_multiline_colors(scratch_cross_h_pts, scratch_cross_h_aura_cols, 4.4f);
			}
			draw_multiline_colors(scratch_cross_h_pts, scratch_cross_h_core_cols, 2.4f);
			if (draw_ticks) {
				draw_multiline_colors(scratch_cross_tick_pts, scratch_cross_tick_cols, 1.2f);
			}

			// 2. Dark underpass shadow separating horizontal & vertical lanes
			if (draw_aura) {
				draw_multiline(scratch_cross_sh_outer_pts, Color(0.01f, 0.02f, 0.06f, 0.48f), 10.0f);
			}
			draw_multiline(scratch_cross_sh_inner_pts, UNDERPASS_SHADOW, 10.8f);

			// 3. Vertical Y-lane (elevated overpass bridge)
			draw_multiline(scratch_cross_v_pts, BRIDGE_DECK_RAIL, 9.0f);
			draw_multiline(scratch_cross_v_pts, CONDUIT_TRACK_BG, 6.8f);
			if (draw_aura) {
				draw_multiline_colors(scratch_cross_v_pts, scratch_cross_v_aura_cols, 4.6f);
			}
			draw_multiline_colors(scratch_cross_v_pts, scratch_cross_v_core_cols, 2.6f);
			if (draw_spec) {
				draw_multiline_colors(scratch_cross_v_pts, scratch_cross_v_spec_cols, 1.0f);
			}

			// 4. Elevated bridge guard rails & corner rivets
			if (draw_rails) {
				draw_multiline(scratch_cross_rail_pts, BRIDGE_GUARD_RAIL, 1.3f);
			}
			if (draw_rivets) {
				draw_multiline(scratch_cross_rivet_pts, Color(0.84f, 0.90f, 0.98f, 0.90f), 1.5f);
			}
		}
	}

	// Pass 2: Draw all visible math items with Adaptive 3-Tier LOD (zoom + visible_item_count)
	if (visible_item_count > 0) {
		const int item_lod = (zoom < 0.40f || visible_item_count > 600)
				? 0
				: ((zoom < 0.80f || visible_item_count > 250) ? 1 : 2);

		if (item_lod == 0) {
			// LOD 0 (Ultra-fast): 2-3 batched draw calls TOTAL for all visible items (colored rects + optional 1px gold rim for primes)
			int64_t prime_count = 0;
			for (const WireCell *cell : scratch_cells_with_items) {
				if (cell->type == WIRE_CLASSIC && cell->has_item) {
					if (cell->item.cached_is_prime) {
						prime_count++;
					}
				} else if (cell->type == WIRE_CROSSING) {
					if (cell->has_x_item && cell->x_item.cached_is_prime) {
						prime_count++;
					}
					if (cell->has_y_item && cell->y_item.cached_is_prime) {
						prime_count++;
					}
				} else if (cell->type == WIRE_JUNCTION) {
					for (const WireItem &itm : cell->items) {
						if (itm.cached_is_prime) {
							prime_count++;
						}
					}
				}
			}

			scratch_item_rim_pts.resize(static_cast<int64_t>(visible_item_count) * 2);
			scratch_item_rim_cols.resize(static_cast<int64_t>(visible_item_count));
			scratch_item_fill_pts.resize(static_cast<int64_t>(visible_item_count) * 2);
			scratch_item_fill_cols.resize(static_cast<int64_t>(visible_item_count));
			if (prime_count > 0) {
				scratch_item_prime_pts.resize(prime_count * 2);
			}

			Vector2 *rp = scratch_item_rim_pts.ptrw();
			Color *rc = scratch_item_rim_cols.ptrw();
			Vector2 *fp = scratch_item_fill_pts.ptrw();
			Color *fc = scratch_item_fill_cols.ptrw();
			Vector2 *pp = (prime_count > 0) ? scratch_item_prime_pts.ptrw() : nullptr;

			int64_t idx = 0;
			int64_t pidx = 0;
			auto emit_lod0 = [&](Vector2 pos, const WireItem &itm) {
				BadgeStyle style = resolve_badge_style(itm, anim_time);
				int64_t p2 = idx * 2;
				rp[p2] = Vector2(pos.x - 3.4f, pos.y);
				rp[p2 + 1] = Vector2(pos.x + 3.4f, pos.y);
				rc[idx] = style.rim;
				fp[p2] = Vector2(pos.x - 2.2f, pos.y);
				fp[p2 + 1] = Vector2(pos.x + 2.2f, pos.y);
				fc[idx] = style.fill;
				idx++;
				if (style.is_prime_gold && pp != nullptr) {
					pp[pidx++] = Vector2(pos.x - 4.4f, pos.y);
					pp[pidx++] = Vector2(pos.x + 4.4f, pos.y);
				}
			};

			for (const WireCell *cell : scratch_cells_with_items) {
				Vector2 center = wire_tile_to_pos(cell->tile);
				if (cell->type == WIRE_CLASSIC && cell->has_item) {
					float frac = std::clamp(cell->item.progress, 0.0f, 1.0f);
					Vector2i in_dir = (cell->item.move_dir == Vector2i(0, 0)) ? cell->dir : cell->item.move_dir;
					Vector2 p0 = center - Vector2(in_dir) * 8.0f;
					Vector2 p2 = center + Vector2(cell->dir) * 8.0f;
					Vector2 pos = p0.lerp(center, frac).lerp(center.lerp(p2, frac), frac);
					emit_lod0(pos, cell->item);
				} else if (cell->type == WIRE_CROSSING) {
					if (cell->has_x_item) {
						float frac = std::clamp(cell->x_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->x_item.move_dir);
						emit_lod0((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->x_item);
					}
					if (cell->has_y_item) {
						float frac = std::clamp(cell->y_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->y_item.move_dir);
						emit_lod0((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->y_item);
					}
				} else if (cell->type == WIRE_JUNCTION) {
					for (const WireItem &itm : cell->items) {
						float frac = std::clamp(itm.progress, 0.0f, 1.0f);
						Vector2 d = (itm.move_dir == Vector2i(0, 0)) ? Vector2(1.0f, 0.0f) : Vector2(itm.move_dir);
						emit_lod0((center - d * 8.0f).lerp(center + d * 8.0f, frac), itm);
					}
				}
			}

			if (prime_count > 0) {
				draw_multiline(scratch_item_prime_pts, BADGE_PRIME_RIM, 8.8f);
			}
			draw_multiline_colors(scratch_item_rim_pts, scratch_item_rim_cols, 6.8f);
			draw_multiline_colors(scratch_item_fill_pts, scratch_item_fill_cols, 4.4f);
		} else if (item_lod == 1) {
			// LOD 1 (Mid zoom / dense): 2 batched rect layers (1px rim + fill) + crisp short cached_label text
			ensure_cached_font();
			float ascent_mid = cached_font.is_valid() ? cached_font->get_ascent(8) : 0.0f;

			scratch_item_rim_pts.resize(static_cast<int64_t>(visible_item_count) * 2);
			scratch_item_rim_cols.resize(static_cast<int64_t>(visible_item_count));
			scratch_item_fill_pts.resize(static_cast<int64_t>(visible_item_count) * 2);
			scratch_item_fill_cols.resize(static_cast<int64_t>(visible_item_count));
			scratch_item_labels.clear();
			if (scratch_item_labels.capacity() < static_cast<size_t>(visible_item_count)) {
				scratch_item_labels.reserve(static_cast<size_t>(visible_item_count));
			}

			Vector2 *rp = scratch_item_rim_pts.ptrw();
			Color *rc = scratch_item_rim_cols.ptrw();
			Vector2 *fp = scratch_item_fill_pts.ptrw();
			Color *fc = scratch_item_fill_cols.ptrw();

			int64_t idx = 0;
			auto emit_lod1 = [&](Vector2 pos, const WireItem &itm) {
				BadgeStyle style = resolve_badge_style(itm, anim_time);
				const String *lbl_ptr = &itm.cached_label_short;
				if (style.is_error && font_has_empty_set) {
					lbl_ptr = &cached_empty_set_str;
				}
				float box_w = std::clamp(std::max(10.6f, static_cast<float>(lbl_ptr->length()) * 5.1f + 5.2f), 10.6f, 28.0f);
				float half_w = box_w * 0.5f;
				float half_rim_w = half_w + 1.0f;

				int64_t p2 = idx * 2;
				rp[p2] = Vector2(pos.x - half_rim_w, pos.y);
				rp[p2 + 1] = Vector2(pos.x + half_rim_w, pos.y);
				rc[idx] = style.rim;
				fp[p2] = Vector2(pos.x - half_w, pos.y);
				fp[p2 + 1] = Vector2(pos.x + half_w, pos.y);
				fc[idx] = style.fill;
				idx++;

				if (cached_font.is_valid()) {
					DeferredLabel dl;
					dl.pos = Vector2(pos.x - half_w, pos.y + ascent_mid * 0.36f);
					dl.box_w = box_w;
					dl.text = lbl_ptr;
					dl.color = style.text;
					scratch_item_labels.push_back(dl);
				}
			};

			for (const WireCell *cell : scratch_cells_with_items) {
				Vector2 center = wire_tile_to_pos(cell->tile);
				if (cell->type == WIRE_CLASSIC && cell->has_item) {
					float frac = std::clamp(cell->item.progress, 0.0f, 1.0f);
					Vector2i in_dir = (cell->item.move_dir == Vector2i(0, 0)) ? cell->dir : cell->item.move_dir;
					Vector2 p0 = center - Vector2(in_dir) * 8.0f;
					Vector2 p2 = center + Vector2(cell->dir) * 8.0f;
					Vector2 pos = p0.lerp(center, frac).lerp(center.lerp(p2, frac), frac);
					emit_lod1(pos, cell->item);
				} else if (cell->type == WIRE_CROSSING) {
					if (cell->has_x_item) {
						float frac = std::clamp(cell->x_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->x_item.move_dir);
						emit_lod1((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->x_item);
					}
					if (cell->has_y_item) {
						float frac = std::clamp(cell->y_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->y_item.move_dir);
						emit_lod1((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->y_item);
					}
				} else if (cell->type == WIRE_JUNCTION) {
					for (const WireItem &itm : cell->items) {
						float frac = std::clamp(itm.progress, 0.0f, 1.0f);
						Vector2 d = (itm.move_dir == Vector2i(0, 0)) ? Vector2(1.0f, 0.0f) : Vector2(itm.move_dir);
						emit_lod1((center - d * 8.0f).lerp(center + d * 8.0f, frac), itm);
					}
				}
			}

			draw_multiline_colors(scratch_item_rim_pts, scratch_item_rim_cols, 12.5f);
			draw_multiline_colors(scratch_item_fill_pts, scratch_item_fill_cols, 10.5f);
			if (cached_font.is_valid()) {
				for (const DeferredLabel &dl : scratch_item_labels) {
					draw_string(cached_font, dl.pos, *dl.text, HORIZONTAL_ALIGNMENT_CENTER, dl.box_w, 8, dl.color);
				}
			}
		} else {
			// LOD 2 (Full close-up, <= 250 visible items): 8-vertex capsule pill + shadow + prime halo + cached_label
			ensure_cached_font();
			float ascent_full = cached_font.is_valid() ? cached_font->get_ascent(9) : 0.0f;

			for (const WireCell *cell : scratch_cells_with_items) {
				Vector2 center = wire_tile_to_pos(cell->tile);
				if (cell->type == WIRE_CLASSIC && cell->has_item) {
					float frac = std::clamp(cell->item.progress, 0.0f, 1.0f);
					Vector2i in_dir = (cell->item.move_dir == Vector2i(0, 0)) ? cell->dir : cell->item.move_dir;
					Vector2 p0 = center - Vector2(in_dir) * 8.0f;
					Vector2 p2 = center + Vector2(cell->dir) * 8.0f;
					Vector2 pos = p0.lerp(center, frac).lerp(center.lerp(p2, frac), frac);
					draw_math_item_full(pos, cell->item, ascent_full);
				} else if (cell->type == WIRE_CROSSING) {
					if (cell->has_x_item) {
						float frac = std::clamp(cell->x_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->x_item.move_dir);
						draw_math_item_full((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->x_item, ascent_full);
					}
					if (cell->has_y_item) {
						float frac = std::clamp(cell->y_item.progress, 0.0f, 1.0f);
						Vector2 d(cell->y_item.move_dir);
						draw_math_item_full((center - d * 8.0f).lerp(center + d * 8.0f, frac), cell->y_item, ascent_full);
					}
				} else if (cell->type == WIRE_JUNCTION) {
					for (const WireItem &itm : cell->items) {
						float frac = std::clamp(itm.progress, 0.0f, 1.0f);
						Vector2 d = (itm.move_dir == Vector2i(0, 0)) ? Vector2(1.0f, 0.0f) : Vector2(itm.move_dir);
						draw_math_item_full((center - d * 8.0f).lerp(center + d * 8.0f, frac), itm, ascent_full);
					}
				}
			}
		}
	}

	// Pass 3: Hover highlight & Wire placement preview
	if (has_hover_tile && wire_grid.find(hover_tile) != wire_grid.end()) {
		Vector2 hc = wire_tile_to_pos(hover_tile);
		draw_rect(Rect2(hc - Vector2(8.0f, 8.0f), Vector2(16.0f, 16.0f)), Color(0.65f, 0.92f, 1.0f, 0.60f), false, 1.2f);
	}

	int safe_dir_idx = ((current_wire_dir_index % 8) + 8) % 8;
	Vector2i default_dir = WIRE_DIRS[static_cast<size_t>(safe_dir_idx)];

	if (preview_points.size() > 0) {
		for (int i = 0; i < preview_points.size(); i++) {
			Variant pv = preview_points[i];
			if (pv.get_type() != Variant::VECTOR2I && pv.get_type() != Variant::VECTOR2) {
				continue;
			}
			Vector2i p = pv;
			Vector2i out_dir = default_dir;
			if (preview_points.size() > 1) {
				if (i < preview_points.size() - 1) {
					Vector2i next_p = preview_points[i + 1];
					out_dir = sanitize_dir(next_p - p);
				} else if (i > 0) {
					Vector2i prev_p = preview_points[i - 1];
					out_dir = sanitize_dir(p - prev_p);
				}
			}
			Vector2i in_dir = out_dir;
			if (i > 0) {
				Vector2i prev_p = preview_points[i - 1];
				in_dir = sanitize_dir(p - prev_p);
			}
			draw_wire_preview(p, in_dir, out_dir);
		}
	} else if (is_previewing && has_hover_tile) {
		draw_wire_preview(hover_tile, default_dir, default_dir);
	}
}

} // namespace godot
