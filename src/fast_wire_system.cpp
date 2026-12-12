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

inline int floor_div_chunk(int v, int chunk) noexcept {
	int q = v / chunk;
	int r = v % chunk;
	if (r < 0) {
		q -= 1;
	}
	return q;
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
		font_checked = true;
	}
}

void FastWireSystem::_process(double /*delta*/) {
	Transform2D ct = get_canvas_transform();
	if (ct != last_canvas_transform || visual_dirty) {
		last_canvas_transform = ct;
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
	return Vector2i(floor_div_chunk(tile.x, CHUNK_SIZE), floor_div_chunk(tile.y, CHUNK_SIZE));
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
	auto &vec = chunks[ck];
	for (const Vector2i &existing : vec) {
		if (existing == tile) {
			return;
		}
	}
	vec.push_back(tile);
}

void FastWireSystem::chunk_remove(Vector2i tile) {
	Vector2i ck = tile_to_chunk(tile);
	auto it = chunks.find(ck);
	if (it == chunks.end()) {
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
		chunks.erase(it);
	}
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
	if (pending_deliveries.is_empty()) {
		return Array();
	}
	Array out = pending_deliveries;
	pending_deliveries = Array();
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
	if (cell.type != WIRE_CLASSIC) {
		return;
	}

	cell.cache_in_dir = cell.dir;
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
	cell.cache_pts = get_bezier_points(cell.cache_p0, cell.cache_p1, cell.cache_p2, 6);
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
		active_wires.insert(cell.tile);
	} else {
		active_wires.erase(cell.tile);
	}
}

// Item transport & stepping

bool FastWireSystem::accept_item_internal(Vector2i tile, Vector2i from_dir, const MathValuePOD &val, float initial_progress) {
	auto it = wire_grid.find(tile);
	if (it == wire_grid.end()) {
		return false;
	}
	WireCell &cell = it->second;
	float clamped_prog = std::clamp(initial_progress, 0.0f, 0.99f);

	if (cell.type == WIRE_CLASSIC) {
		if (cell.has_item) {
			return false;
		}
		cell.has_item = true;
		cell.item.value = val;
		cell.item.progress = clamped_prog;
		cell.item.move_dir = (from_dir == Vector2i(0, 0)) ? cell.dir : sanitize_dir(from_dir);
		active_wires.insert(tile);
		return true;
	}

	if (cell.type == WIRE_CROSSING) {
		if (from_dir.y == 0 && from_dir.x != 0) {
			if (cell.has_x_item) {
				return false;
			}
			cell.has_x_item = true;
			cell.x_item.value = val;
			cell.x_item.progress = clamped_prog;
			cell.x_item.move_dir = Vector2i((from_dir.x > 0) ? 1 : -1, 0);
			active_wires.insert(tile);
			return true;
		}
		if (from_dir.x == 0 && from_dir.y != 0) {
			if (cell.has_y_item) {
				return false;
			}
			cell.has_y_item = true;
			cell.y_item.value = val;
			cell.y_item.progress = clamped_prog;
			cell.y_item.move_dir = Vector2i(0, (from_dir.y > 0) ? 1 : -1);
			active_wires.insert(tile);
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
		WireItem new_itm;
		new_itm.value = val;
		new_itm.progress = clamped_prog;
		new_itm.move_dir = clean_from;
		cell.items.push_back(new_itm);
		active_wires.insert(tile);
		return true;
	}

	return false;
}

bool FastWireSystem::accept_math_item(
		Vector2i tile, Vector2i from_dir, int kind, int64_t num, int64_t den, double fval, int err, int complexity) {
	MathValuePOD pod = MathValuePOD::make(kind, num, den, fval, err, complexity);
	if (accept_item_internal(tile, from_dir, pod, 0.0f)) {
		mark_dirty();
		return true;
	}
	return false;
}

bool FastWireSystem::try_deliver_or_transfer(Vector2i next_t, Vector2i move_dir, const MathValuePOD &val, double rem_time) {
	// 1. Check C++ PortBinding registry first (ZERO GDScript callbacks!)
	auto pit = port_bindings.find(next_t);
	if (pit != port_bindings.end()) {
		bool matched_any_dir = false;
		for (const PortBinding &b : pit->second) {
			if (b.facing_dir == Vector2i(0, 0) || move_dir == -b.facing_dir) {
				matched_any_dir = true;
				if (b.can_accept) {
					Array delivery;
					delivery.resize(10);
					delivery[0] = b.building_id;
					delivery[1] = b.port_idx;
					delivery[2] = static_cast<int>(val.kind);
					delivery[3] = val.get_num();
					delivery[4] = val.get_den();
					delivery[5] = val.get_fval();
					delivery[6] = static_cast<int>(val.err);
					delivery[7] = static_cast<int>(val.complexity);
					delivery[8] = next_t.x;
					delivery[9] = next_t.y;
					pending_deliveries.push_back(delivery);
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
	return accept_item_internal(next_t, move_dir, val, init_prog);
}

bool FastWireSystem::push_items_for_cell(Vector2i tile) {
	auto it = wire_grid.find(tile);
	if (it == wire_grid.end()) {
		active_wires.erase(tile);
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
		if (try_deliver_or_transfer(next_t, cell.dir, cell.item.value, rem_time)) {
			record_cell_throughput(cell);
			cell.has_item = false;
			active_wires.erase(tile);
			return true;
		}
		return false;
	}

	if (cell.type == WIRE_CROSSING) {
		bool moved = false;
		if (cell.has_x_item && cell.x_item.progress >= 1.0f) {
			double rem_time = std::max(0.0, static_cast<double>(cell.x_item.progress - 1.0f)) / rate;
			Vector2i next_t = cell.tile + cell.x_item.move_dir;
			if (try_deliver_or_transfer(next_t, cell.x_item.move_dir, cell.x_item.value, rem_time)) {
				record_cell_throughput(cell);
				cell.has_x_item = false;
				moved = true;
			}
		}
		if (cell.has_y_item && cell.y_item.progress >= 1.0f) {
			double rem_time = std::max(0.0, static_cast<double>(cell.y_item.progress - 1.0f)) / rate;
			Vector2i next_t = cell.tile + cell.y_item.move_dir;
			if (try_deliver_or_transfer(next_t, cell.y_item.move_dir, cell.y_item.value, rem_time)) {
				record_cell_throughput(cell);
				cell.has_y_item = false;
				moved = true;
			}
		}
		if (!cell.has_x_item && !cell.has_y_item) {
			active_wires.erase(tile);
		}
		return moved;
	}

	if (cell.type == WIRE_JUNCTION) {
		if (cell.items.empty() || cell.dirs.empty()) {
			return false;
		}
		const size_t n_dirs = cell.dirs.size();
		bool moved = false;
		std::vector<size_t> to_remove;
		to_remove.reserve(cell.items.size());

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
				if (try_deliver_or_transfer(next_t, try_dir, itm.value, rem_time)) {
					record_cell_throughput(cell);
					to_remove.push_back(i);
					cell.rr_idx = (idx + 1) % static_cast<int>(n_dirs);
					moved = true;
					break;
				}
			}
		}

		for (int i = static_cast<int>(to_remove.size()) - 1; i >= 0; i--) {
			cell.items.erase(cell.items.begin() + static_cast<std::ptrdiff_t>(to_remove[static_cast<size_t>(i)]));
		}
		if (cell.items.empty()) {
			active_wires.erase(tile);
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

		std::vector<Vector2i> keys;
		keys.reserve(active_wires.size());

		for (int s = 0; s < substeps; s++) {
			keys.clear();
			for (const Vector2i &t : active_wires) {
				keys.push_back(t);
			}
			std::sort(keys.begin(), keys.end(), tile_less);

			// 1. Advance item progress
			for (const Vector2i &t : keys) {
				auto it = wire_grid.find(t);
				if (it == wire_grid.end()) {
					continue;
				}
				WireCell &cell = it->second;
				float delta_prog = static_cast<float>(cell_travel_rate(cell) * sub_dt);
				if (cell.type == WIRE_CLASSIC) {
					if (cell.has_item) {
						cell.item.progress += delta_prog;
					}
				} else if (cell.type == WIRE_CROSSING) {
					if (cell.has_x_item) {
						cell.x_item.progress += delta_prog;
					}
					if (cell.has_y_item) {
						cell.y_item.progress += delta_prog;
					}
				} else if (cell.type == WIRE_JUNCTION) {
					for (WireItem &itm : cell.items) {
						itm.progress += delta_prog;
					}
				}
			}

			// 2. Multi-pass deterministic downstream cascade
			constexpr int MAX_CASCADES = 32;
			for (int pass = 0; pass < MAX_CASCADES; pass++) {
				bool moved_any = false;
				keys.clear();
				for (const Vector2i &t : active_wires) {
					keys.push_back(t);
				}
				std::sort(keys.begin(), keys.end(), tile_less);

				for (const Vector2i &t : keys) {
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
		active_wires.erase(pos);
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
		active_wires.erase(pos);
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
		active_wires.erase(pos);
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
	active_wires.erase(pos);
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
	active_wires.clear();
	chunks.clear();
	port_bindings.clear();
	building_port_tiles.clear();
	pending_deliveries = Array();
	preview_points = Array();
	is_previewing = false;
	has_hover_tile = false;
	anim_time = 0.0;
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
	active_wires.clear();
	chunks.clear();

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
	active_wires.clear();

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
		MathValuePOD pod = MathValuePOD::make(
				static_cast<int>(entry[6]),
				static_cast<int64_t>(entry[7]),
				static_cast<int64_t>(entry[8]),
				static_cast<double>(entry[9]),
				static_cast<int>(entry[10]),
				static_cast<int>(entry[11]));
		accept_item_internal(tile, move_dir, pod, prog);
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
	if (w <= h + 0.25f) {
		draw_circle(center, r, color);
		return;
	}
	if (scratch_pill_pts.size() != 16) {
		scratch_pill_pts.resize(16);
	}
	// Precomputed unit semicircle for 8 evenly spaced angles from -PI/2 to +PI/2
	static constexpr float COS_ARC[8] = {
		0.0000000f, 0.4338837f, 0.7818315f, 0.9749279f,
		0.9749279f, 0.7818315f, 0.4338837f, 0.0000000f
	};
	static constexpr float SIN_ARC[8] = {
		-1.0000000f, -0.9009689f, -0.6234898f, -0.2225209f,
		0.2225209f, 0.6234898f, 0.9009689f, 1.0000000f
	};

	float half_straight = (w - h) * 0.5f;
	Vector2 *dst = scratch_pill_pts.ptrw();
	for (int i = 0; i < 8; i++) {
		dst[i] = Vector2(center.x + half_straight + r * COS_ARC[i], center.y + r * SIN_ARC[i]);
	}
	for (int i = 0; i < 8; i++) {
		dst[8 + i] = Vector2(center.x - half_straight - r * COS_ARC[i], center.y - r * SIN_ARC[i]);
	}
	draw_colored_polygon(scratch_pill_pts, color);
}

void FastWireSystem::draw_math_item(Vector2 pos, const MathValuePOD &val, float zoom) {
	BadgeStyle style;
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
				bool prime = is_prime_i64(val.rat.num);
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

	// Tier 1 LOD (zoom < 0.35): crisp glowing pip with drop shadow
	if (zoom < 0.35f) {
		draw_circle(pos + Vector2(0.8f, 1.2f), 3.4f, BADGE_SHADOW);
		if (style.is_prime_gold) {
			float halo_a = 0.24f + 0.08f * static_cast<float>(std::sin(anim_time * 3.8 + static_cast<double>(pos.x) * 0.05));
			draw_circle(pos, 5.2f, Color(BADGE_PRIME_RIM, halo_a));
		} else if (style.is_error) {
			float err_a = 0.24f + 0.12f * (0.5f + 0.5f * static_cast<float>(std::sin(anim_time * 5.0)));
			draw_circle(pos, 5.0f, Color(BADGE_ERR_RIM, err_a));
		}
		draw_circle(pos, 3.6f, style.rim);
		draw_circle(pos, 2.3f, style.fill);
		draw_circle(pos, 1.0f, style.rim.lightened(0.25f));
		return;
	}

	ensure_cached_font();

	const bool full_lod = (zoom >= 0.75f);
	int max_chars = full_lod ? 5 : 3;
	String text;
	if (style.is_error) {
		text = (!full_lod && font_has_empty_set) ? String::chr(0x2205) : String("ERR");
	} else {
		text = format_value_short(val, max_chars);
	}

	int font_size = full_lod ? 9 : 8;
	float box_h = full_lod ? 12.0f : 10.5f;
	float char_w = full_lod ? 5.6f : 5.1f;
	float min_w = full_lod ? 12.2f : 10.6f;
	float max_w = full_lod ? 36.0f : 28.0f;
	float box_w = std::clamp(std::max(min_w, static_cast<float>(text.length()) * char_w + (full_lod ? 6.2f : 5.2f)), min_w, max_w);
	float rim_pad = full_lod ? 2.0f : 1.8f;

	// Soft drop shadow behind pill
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
	if (full_lod) {
		float sheen_w = std::max(2.0f, box_w - box_h * 0.75f);
		draw_line(
				Vector2(pos.x - sheen_w * 0.5f, pos.y - box_h * 0.5f + 1.3f),
				Vector2(pos.x + sheen_w * 0.5f, pos.y - box_h * 0.5f + 1.3f),
				Color(1.0f, 1.0f, 1.0f, 0.11f),
				1.0f,
				true);
	}

	if (cached_font.is_valid()) {
		float ascent = cached_font->get_ascent(font_size);
		Vector2 text_pos(pos.x - box_w * 0.5f, pos.y + ascent * 0.36f);
		draw_string(cached_font, text_pos, text, HORIZONTAL_ALIGNMENT_CENTER, box_w, font_size, style.text);
	}

	// Subtle golden sparkle glint on upper-right rim for primes at full zoom
	if (full_lod && style.is_prime_gold) {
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

	// Collect visible wire cells using spatial chunk index (reusing scratch buffers)
	scratch_visible_cells.clear();
	if (has_view_rect && !wire_grid.empty()) {
		int min_tx = static_cast<int>(std::floor(view_rect.position.x / TILE_PX));
		int min_ty = static_cast<int>(std::floor(view_rect.position.y / TILE_PX));
		int max_tx = static_cast<int>(std::floor((view_rect.position.x + view_rect.size.x) / TILE_PX));
		int max_ty = static_cast<int>(std::floor((view_rect.position.y + view_rect.size.y) / TILE_PX));

		int min_cx = floor_div_chunk(min_tx, CHUNK_SIZE);
		int min_cy = floor_div_chunk(min_ty, CHUNK_SIZE);
		int max_cx = floor_div_chunk(max_tx, CHUNK_SIZE);
		int max_cy = floor_div_chunk(max_ty, CHUNK_SIZE);

		int64_t chunk_span = static_cast<int64_t>(max_cx - min_cx + 1) * static_cast<int64_t>(max_cy - min_cy + 1);
		if (chunk_span > 0 && static_cast<size_t>(chunk_span) <= chunks.size()) {
			for (int cy = min_cy; cy <= max_cy; cy++) {
				for (int cx = min_cx; cx <= max_cx; cx++) {
					auto cit = chunks.find(Vector2i(cx, cy));
					if (cit == chunks.end()) {
						continue;
					}
					for (const Vector2i &t : cit->second) {
						if (t.x >= min_tx && t.x <= max_tx && t.y >= min_ty && t.y <= max_ty) {
							auto wit = wire_grid.find(t);
							if (wit != wire_grid.end()) {
								scratch_visible_cells.push_back(&wit->second);
							}
						}
					}
				}
			}
		} else {
			for (const auto &kv : wire_grid) {
				const Vector2i &t = kv.first;
				if (t.x >= min_tx && t.x <= max_tx && t.y >= min_ty && t.y <= max_ty) {
					scratch_visible_cells.push_back(&kv.second);
				}
			}
		}
	} else {
		scratch_visible_cells.reserve(wire_grid.size());
		for (const auto &kv : wire_grid) {
			scratch_visible_cells.push_back(&kv.second);
		}
	}

	// Pass 1: Partition visible cells by kind and tier (zero-allocation reuse)
	for (int ti = 0; ti < 3; ti++) {
		scratch_classic_cells[ti].clear();
	}
	scratch_junctions.clear();
	scratch_crossings.clear();
	scratch_cells_with_items.clear();

	for (const WireCell *cell : scratch_visible_cells) {
		if (cell->has_any_item()) {
			scratch_cells_with_items.push_back(cell);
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
			draw_multiline(scratch_classic_batches[ti], Color(core, 0.24f), 4.6f);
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

		// JUNCTION hubs: circular brass-ringed hub node with clear directional exit chevrons
		for (const WireCell *cell : scratch_junctions) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color fill_c = tier_fill_color(cell->tier);
			Color pulse_c = tier_pulse_color(cell->tier);
			Color aura_c(fill_c, 0.24f);

			// Fuse incoming adjacent wires cleanly into the brass hub
			for (const Vector2i &d : WIRE_DIRS) {
				Vector2i nb_tile = cell->tile - d;
				auto nit = wire_grid.find(nb_tile);
				if (nit == wire_grid.end()) {
					continue;
				}
				const WireCell &nw = nit->second;
				bool feeds_in = false;
				if (nw.type == WIRE_CLASSIC) {
					feeds_in = (nw.dir == d);
				} else if (nw.type == WIRE_CROSSING) {
					feeds_in = is_orthogonal_dir(d);
				} else if (nw.type == WIRE_JUNCTION) {
					for (const Vector2i &nd : nw.dirs) {
						if (nd == d) {
							feeds_in = true;
							break;
						}
					}
				}
				if (feeds_in) {
					Vector2 in_pt = center - Vector2(d) * 8.0f;
					draw_line(in_pt, center, CONDUIT_RAIL_EDGE, 8.8f);
					draw_line(in_pt, center, CONDUIT_TRACK_BG, 6.8f);
					draw_line(in_pt, center, aura_c, 4.6f);
					draw_line(in_pt, center, fill_c, 2.4f);
				}
			}

			// Outgoing conduit arms for EVERY outgoing direction
			for (const Vector2i &d : cell->dirs) {
				Vector2 end_pt = center + Vector2(d) * 8.0f;
				draw_line(center, end_pt, CONDUIT_RAIL_EDGE, 8.8f);
				draw_line(center, end_pt, CONDUIT_TRACK_BG, 6.8f);
				draw_line(center, end_pt, aura_c, 4.6f);
				draw_line(center, end_pt, fill_c, 2.4f);
			}

			// Circular brass-ringed hub node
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

			// Clear directional exit chevron for EVERY outgoing dir in cell->dirs
			if (zoom >= 0.30f) {
				for (const Vector2i &d : cell->dirs) {
					Vector2 dv = Vector2(d).normalized();
					Vector2 chev_pos = center + dv * 6.3f;
					float ang = dv.angle();
					draw_chevron(chev_pos, ang, 2.6f, Color(0.04f, 0.07f, 0.12f, 0.80f), 2.5f);
					draw_chevron(chev_pos, ang, 2.6f, pulse_c, 1.4f);
				}
			}
		}

		// CROSSING dual-bridge bars (horizontal underpass + dark underpass shadow + elevated vertical bridge)
		for (const WireCell *cell : scratch_crossings) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color fill_c = tier_fill_color(cell->tier);
			Color pulse_c = tier_pulse_color(cell->tier);
			Color lower_core = fill_c.darkened(0.28f);
			Color upper_core = fill_c.lightened(0.08f);

			// 1. Horizontal X-lane (underpass)
			Vector2 hl = center + Vector2(-8.0f, 0.0f);
			Vector2 hr = center + Vector2(8.0f, 0.0f);
			draw_line(hl, hr, CONDUIT_RAIL_EDGE, 8.8f);
			draw_line(hl, hr, CONDUIT_TRACK_BG, 6.8f);
			draw_line(hl, hr, Color(lower_core, 0.22f), 4.4f);
			draw_line(hl, hr, lower_core, 2.4f);

			if (zoom >= 0.45f) {
				Color under_tick(pulse_c, 0.42f);
				draw_line(center + Vector2(-6.8f, 0.0f), center + Vector2(-5.4f, 0.0f), under_tick, 1.2f);
				draw_line(center + Vector2(5.4f, 0.0f), center + Vector2(6.8f, 0.0f), under_tick, 1.2f);
			}

			// 2. Subtle dark underpass shadow separating horizontal & vertical lanes
			draw_rect(Rect2(center - Vector2(6.2f, 5.0f), Vector2(12.4f, 10.0f)), Color(0.01f, 0.02f, 0.06f, 0.48f), true);
			draw_rect(Rect2(center - Vector2(4.9f, 5.4f), Vector2(9.8f, 10.8f)), UNDERPASS_SHADOW, true);

			// 3. Vertical Y-lane (elevated overpass bridge)
			Vector2 vt = center + Vector2(0.0f, -8.0f);
			Vector2 vb = center + Vector2(0.0f, 8.0f);
			draw_line(vt, vb, BRIDGE_DECK_RAIL, 9.0f);
			draw_line(vt, vb, CONDUIT_TRACK_BG, 6.8f);
			draw_line(vt, vb, Color(upper_core, 0.28f), 4.6f);
			draw_line(vt, vb, upper_core, 2.6f);
			if (zoom >= 0.55f) {
				draw_line(vt, vb, Color(pulse_c, 0.30f), 1.0f);
			}

			// 4. Elevated bridge guard rails & corner rivets
			if (zoom >= 0.35f) {
				draw_line(center + Vector2(-4.2f, -6.2f), center + Vector2(-4.2f, 6.2f), BRIDGE_GUARD_RAIL, 1.3f);
				draw_line(center + Vector2(4.2f, -6.2f), center + Vector2(4.2f, 6.2f), BRIDGE_GUARD_RAIL, 1.3f);
				if (zoom >= 0.65f) {
					Color bolt(0.84f, 0.90f, 0.98f, 0.90f);
					draw_circle(center + Vector2(-4.2f, -5.6f), 0.75f, bolt);
					draw_circle(center + Vector2(4.2f, -5.6f), 0.75f, bolt);
					draw_circle(center + Vector2(-4.2f, 5.6f), 0.75f, bolt);
					draw_circle(center + Vector2(4.2f, 5.6f), 0.75f, bolt);
				}
			}
		}
	}

	// Pass 2: Draw all visible math items (zero Node2Ds, batched with 3-tier zoom LOD)
	for (const WireCell *cell : scratch_cells_with_items) {
		Vector2 center = wire_tile_to_pos(cell->tile);
		if (cell->type == WIRE_CLASSIC && cell->has_item) {
			float frac = std::clamp(cell->item.progress, 0.0f, 1.0f);
			Vector2i in_dir = (cell->item.move_dir == Vector2i(0, 0)) ? cell->dir : cell->item.move_dir;
			Vector2 p0 = center - Vector2(in_dir) * 8.0f;
			Vector2 p1 = center;
			Vector2 p2 = center + Vector2(cell->dir) * 8.0f;
			Vector2 pos = p0.lerp(p1, frac).lerp(p1.lerp(p2, frac), frac);
			draw_math_item(pos, cell->item.value, zoom);
		} else if (cell->type == WIRE_CROSSING) {
			if (cell->has_x_item) {
				float frac = std::clamp(cell->x_item.progress, 0.0f, 1.0f);
				Vector2 d(cell->x_item.move_dir);
				Vector2 pos = (center - d * 8.0f).lerp(center + d * 8.0f, frac);
				draw_math_item(pos, cell->x_item.value, zoom);
			}
			if (cell->has_y_item) {
				float frac = std::clamp(cell->y_item.progress, 0.0f, 1.0f);
				Vector2 d(cell->y_item.move_dir);
				Vector2 pos = (center - d * 8.0f).lerp(center + d * 8.0f, frac);
				draw_math_item(pos, cell->y_item.value, zoom);
			}
		} else if (cell->type == WIRE_JUNCTION) {
			for (const WireItem &itm : cell->items) {
				float frac = std::clamp(itm.progress, 0.0f, 1.0f);
				Vector2 d = (itm.move_dir == Vector2i(0, 0)) ? Vector2(1.0f, 0.0f) : Vector2(itm.move_dir);
				Vector2 pos = (center - d * 8.0f).lerp(center + d * 8.0f, frac);
				draw_math_item(pos, itm.value, zoom);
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
