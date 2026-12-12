#include "fast_wire_system.h"

#include <godot_cpp/classes/theme_db.hpp>
#include <godot_cpp/classes/viewport.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <cstdio>

namespace godot {

namespace {

constexpr double PI_VAL = 3.14159265358979323846;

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
	if (ThemeDB::get_singleton() != nullptr) {
		cached_font = ThemeDB::get_singleton()->get_fallback_font();
	}
	last_canvas_transform = get_canvas_transform();
	visual_dirty = true;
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
			return Color(0.20f, 0.72f, 0.92f, 1.0f); // Mk1 Steel/Cyan
		case 2:
			return Color(0.95f, 0.70f, 0.18f, 1.0f); // Mk2 Gold/Amber
		case 3:
			return Color(0.74f, 0.36f, 1.00f, 1.0f); // Mk3 Violet/Neon
		default:
			return Color(0.20f, 0.72f, 0.92f, 1.0f);
	}
}

Color FastWireSystem::tier_outline_color(uint8_t tier) noexcept {
	switch (tier) {
		case 1:
			return Color(0.08f, 0.12f, 0.18f, 1.0f);
		case 2:
			return Color(0.20f, 0.13f, 0.04f, 1.0f);
		case 3:
			return Color(0.14f, 0.06f, 0.22f, 1.0f);
		default:
			return Color(0.08f, 0.12f, 0.18f, 1.0f);
	}
}

Color FastWireSystem::tier_pulse_color(uint8_t tier) noexcept {
	switch (tier) {
		case 1:
			return Color(0.75f, 0.97f, 1.00f, 1.0f);
		case 2:
			return Color(1.00f, 0.95f, 0.72f, 1.0f);
		case 3:
			return Color(0.96f, 0.82f, 1.00f, 1.0f);
		default:
			return Color(0.75f, 0.97f, 1.00f, 1.0f);
	}
}

Color FastWireSystem::value_badge_color(const MathValuePOD &v, double anim_t) noexcept {
	switch (v.kind) {
		case MathKind::ERROR: {
			float pulse = 0.75f + 0.25f * static_cast<float>(std::sin(anim_t * 8.0));
			return Color(0.96f * pulse, 0.16f, 0.20f, 1.0f);
		}
		case MathKind::FLOAT:
			return Color(0.60f, 0.34f, 0.92f, 1.0f); // Violet
		case MathKind::RATIONAL:
			return Color(0.14f, 0.74f, 0.46f, 1.0f); // Emerald
		case MathKind::INT: {
			if (v.rat.num < 0) {
				return Color(0.92f, 0.40f, 0.34f, 1.0f); // Coral
			}
			if (v.rat.num >= 10) {
				return Color(0.12f, 0.68f, 0.86f, 1.0f); // Cyan
			}
			return Color(0.32f, 0.40f, 0.50f, 1.0f); // Slate (0..9)
		}
		default:
			return Color(0.32f, 0.40f, 0.50f, 1.0f);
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

	Vector2 tip = pos + fwd * (half_len * 0.7f);
	Vector2 wing_a = pos - fwd * (half_len * 0.55f) + right * (half_len * 0.75f);
	Vector2 wing_b = pos - fwd * (half_len * 0.55f) - right * (half_len * 0.75f);

	PackedVector2Array pts;
	pts.resize(3);
	pts.set(0, wing_a);
	pts.set(1, tip);
	pts.set(2, wing_b);
	draw_polyline(pts, color, width, false);
}

void FastWireSystem::draw_math_item(Vector2 pos, const MathValuePOD &val, float zoom) {
	Color bg = value_badge_color(val, anim_time);
	bool is_prime_gold = (val.kind == MathKind::INT && val.rat.num >= 10 && is_prime_i64(val.rat.num));
	Color border = is_prime_gold ? Color(1.0f, 0.84f, 0.20f, 1.0f) : Color(0.06f, 0.08f, 0.12f, 0.95f);

	// Far zoom LOD: crisp 6x6 colored pip
	if (zoom < 0.35f) {
		if (is_prime_gold || val.kind == MathKind::ERROR) {
			draw_rect(Rect2(pos - Vector2(4.0f, 4.0f), Vector2(8.0f, 8.0f)), border, true);
		}
		draw_rect(Rect2(pos - Vector2(3.0f, 3.0f), Vector2(6.0f, 6.0f)), bg, true);
		return;
	}

	if (!cached_font.is_valid() && ThemeDB::get_singleton() != nullptr) {
		cached_font = ThemeDB::get_singleton()->get_fallback_font();
	}

	int max_chars = (zoom >= 0.75f) ? 5 : 3;
	String text = format_value_short(val, max_chars);

	int font_size = (zoom >= 0.75f) ? 9 : 8;
	float box_h = (zoom >= 0.75f) ? 12.0f : 10.0f;
	float box_w = std::max(12.0f, static_cast<float>(text.length()) * (font_size * 0.62f) + 5.0f);
	if (box_w > 34.0f) {
		box_w = 34.0f;
	}

	Rect2 outer(pos - Vector2(box_w * 0.5f + 1.0f, box_h * 0.5f + 1.0f), Vector2(box_w + 2.0f, box_h + 2.0f));
	Rect2 inner(pos - Vector2(box_w * 0.5f, box_h * 0.5f), Vector2(box_w, box_h));
	draw_rect(outer, border, true);
	draw_rect(inner, bg, true);

	if (cached_font.is_valid()) {
		float ascent = cached_font->get_ascent(font_size);
		Vector2 text_pos(pos.x - box_w * 0.5f, pos.y + ascent * 0.36f);
		draw_string(cached_font, text_pos, text, HORIZONTAL_ALIGNMENT_CENTER, box_w, font_size, Color(1.0f, 1.0f, 1.0f, 1.0f));
	}
}

void FastWireSystem::draw_wire_preview(Vector2i p, Vector2i in_dir, Vector2i out_dir) {
	Vector2 center = wire_tile_to_pos(p);
	uint8_t tier = clamp_tier(preview_tier);
	Color c_fill = tier_fill_color(tier);
	c_fill.a = 0.65f;
	Color c_out = tier_outline_color(tier);
	c_out.a = 0.65f;

	if (preview_wire_type == WIRE_CROSSING) {
		draw_line(center + Vector2(-8.0f, 0.0f), center + Vector2(8.0f, 0.0f), c_out, 7.0f);
		draw_line(center + Vector2(-8.0f, 0.0f), center + Vector2(8.0f, 0.0f), c_fill, 3.5f);
		draw_line(center + Vector2(0.0f, -8.0f), center + Vector2(0.0f, 8.0f), c_out, 7.0f);
		draw_line(center + Vector2(0.0f, -8.0f), center + Vector2(0.0f, 8.0f), c_fill, 3.5f);
		return;
	}
	if (preview_wire_type == WIRE_JUNCTION) {
		draw_rect(Rect2(center - Vector2(7.0f, 7.0f), Vector2(14.0f, 14.0f)), c_out, true);
		draw_rect(Rect2(center - Vector2(5.0f, 5.0f), Vector2(10.0f, 10.0f)), c_fill, true);
		draw_chevron(center, Vector2(out_dir).angle(), 4.0f, Color(1.0f, 1.0f, 1.0f, 0.85f), 1.5f);
		return;
	}

	Vector2 p0 = center - Vector2(in_dir) * 8.0f;
	Vector2 p1 = center;
	Vector2 p2 = center + Vector2(out_dir) * 8.0f;
	PackedVector2Array pts = get_bezier_points(p0, p1, p2, 6);
	draw_multiline(pts, c_out, 7.5f);
	draw_multiline(pts, c_fill, 4.0f);
	Vector2 tangent = p2 - p0;
	float ang = (tangent.length_squared() > 0.001f) ? tangent.angle() : Vector2(out_dir).angle();
	draw_chevron(center, ang, 3.8f, Color(1.0f, 1.0f, 1.0f, 0.85f), 1.5f);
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

	// Collect visible wire cells using spatial chunk index
	std::vector<const WireCell *> visible_cells;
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
								visible_cells.push_back(&wit->second);
							}
						}
					}
				}
			}
		} else {
			for (const auto &kv : wire_grid) {
				const Vector2i &t = kv.first;
				if (t.x >= min_tx && t.x <= max_tx && t.y >= min_ty && t.y <= max_ty) {
					visible_cells.push_back(&kv.second);
				}
			}
		}
	} else {
		visible_cells.reserve(wire_grid.size());
		for (const auto &kv : wire_grid) {
			visible_cells.push_back(&kv.second);
		}
	}

	// Pass 1: Batch CLASSIC wire conduits per tier (outline + fill)
	PackedVector2Array classic_batches[3];
	std::vector<const WireCell *> junctions;
	std::vector<const WireCell *> crossings;
	std::vector<const WireCell *> cells_with_items;

	for (const WireCell *cell : visible_cells) {
		if (cell->has_any_item()) {
			cells_with_items.push_back(cell);
		}
		if (cell->type == WIRE_CLASSIC) {
			if (!debug_mode) {
				int tier_idx = std::clamp(static_cast<int>(cell->tier) - 1, 0, 2);
				classic_batches[tier_idx].append_array(cell->cache_pts);
			}
		} else if (cell->type == WIRE_JUNCTION) {
			junctions.push_back(cell);
		} else if (cell->type == WIRE_CROSSING) {
			crossings.push_back(cell);
		}
	}

	if (debug_mode) {
		for (const WireCell *cell : visible_cells) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color c = tier_fill_color(cell->tier);
			draw_rect(Rect2(center - Vector2(4.0f, 4.0f), Vector2(8.0f, 8.0f)), c, true);
			if (cell->type == WIRE_CLASSIC) {
				draw_line(center, center + Vector2(cell->dir) * 8.0f, Color(1.0f, 1.0f, 1.0f), 1.8f);
			}
		}
	} else {
		// Batched outlines then fills for CLASSIC wires (at most 6 draw calls total!)
		for (int ti = 0; ti < 3; ti++) {
			if (classic_batches[ti].is_empty()) {
				continue;
			}
			uint8_t tier = static_cast<uint8_t>(ti + 1);
			draw_multiline(classic_batches[ti], tier_outline_color(tier), 7.5f);
		}
		for (int ti = 0; ti < 3; ti++) {
			if (classic_batches[ti].is_empty()) {
				continue;
			}
			uint8_t tier = static_cast<uint8_t>(ti + 1);
			draw_multiline(classic_batches[ti], tier_fill_color(tier), 4.0f);
		}

		// Animated directional chevrons on CLASSIC wires (skip at very far zoom for perf)
		if (zoom >= 0.35f) {
			for (const WireCell *cell : visible_cells) {
				if (cell->type != WIRE_CLASSIC) {
					continue;
				}
				double spd = tier_speed_tps(cell->tier);
				double frac = std::fmod(anim_time * spd * 0.45 + static_cast<double>(cell->tile.x * 0.17 + cell->tile.y * 0.23), 1.0);
				if (frac < 0.0) {
					frac += 1.0;
				}
				float t = static_cast<float>(frac);
				Vector2 q0 = cell->cache_p0.lerp(cell->cache_p1, t);
				Vector2 q1 = cell->cache_p1.lerp(cell->cache_p2, t);
				Vector2 pos = q0.lerp(q1, t);
				Vector2 deriv = (q1 - q0);
				float ang = (deriv.length_squared() > 0.0001f) ? deriv.angle() : cell->cache_arrow_angle;
				Color pulse = tier_pulse_color(cell->tier);
				pulse.a = 0.85f * std::sin(t * static_cast<float>(PI_VAL));
				if (pulse.a > 0.05f) {
					draw_chevron(pos, ang, 3.2f, pulse, 1.4f);
				}
			}
		}

		// JUNCTION hubs
		for (const WireCell *cell : junctions) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color out_c = tier_outline_color(cell->tier);
			Color fill_c = tier_fill_color(cell->tier);
			Color pulse_c = tier_pulse_color(cell->tier);

			// Draw stub arms toward each exit direction
			for (const Vector2i &d : cell->dirs) {
				Vector2 end_pt = center + Vector2(d) * 8.0f;
				draw_line(center, end_pt, out_c, 7.5f);
				draw_line(center, end_pt, fill_c, 4.0f);
			}
			draw_rect(Rect2(center - Vector2(6.5f, 6.5f), Vector2(13.0f, 13.0f)), out_c, true);
			draw_rect(Rect2(center - Vector2(4.5f, 4.5f), Vector2(9.0f, 9.0f)), fill_c, true);
			draw_rect(Rect2(center - Vector2(2.0f, 2.0f), Vector2(4.0f, 4.0f)), pulse_c, true);
		}

		// CROSSING dual-bridge bars (horizontal under, vertical bridge over)
		for (const WireCell *cell : crossings) {
			Vector2 center = wire_tile_to_pos(cell->tile);
			Color out_c = tier_outline_color(cell->tier);
			Color fill_c = tier_fill_color(cell->tier);
			Color bridge_rail = Color(0.85f, 0.90f, 0.96f, 0.90f);

			// Horizontal X-lane (under)
			draw_line(center + Vector2(-8.0f, 0.0f), center + Vector2(8.0f, 0.0f), out_c, 7.5f);
			draw_line(center + Vector2(-8.0f, 0.0f), center + Vector2(8.0f, 0.0f), fill_c.darkened(0.22f), 4.0f);

			// Dark bridge separation gap in center
			draw_rect(Rect2(center - Vector2(4.5f, 5.5f), Vector2(9.0f, 11.0f)), out_c, true);

			// Vertical Y-lane (over bridge)
			draw_line(center + Vector2(0.0f, -8.0f), center + Vector2(0.0f, 8.0f), out_c, 7.5f);
			draw_line(center + Vector2(0.0f, -8.0f), center + Vector2(0.0f, 8.0f), fill_c, 4.0f);

			// Metallic bridge guard rails on left/right of vertical overpass
			if (zoom >= 0.4f) {
				draw_line(center + Vector2(-3.5f, -4.5f), center + Vector2(-3.5f, 4.5f), bridge_rail, 1.2f);
				draw_line(center + Vector2(3.5f, -4.5f), center + Vector2(3.5f, 4.5f), bridge_rail, 1.2f);
			}
		}
	}

	// Pass 2: Draw all visible math items (zero Node2Ds, batched with zoom LOD)
	for (const WireCell *cell : cells_with_items) {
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
		draw_rect(Rect2(hc - Vector2(8.0f, 8.0f), Vector2(16.0f, 16.0f)), Color(1.0f, 1.0f, 1.0f, 0.55f), false, 1.2f);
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
