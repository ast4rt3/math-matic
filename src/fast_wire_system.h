#ifndef FAST_WIRE_SYSTEM_H
#define FAST_WIRE_SYSTEM_H

#include <godot_cpp/classes/font.hpp>
#include <godot_cpp/classes/node2d.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/transform2d.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector2i.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

#ifdef ERROR
#undef ERROR
#endif
#ifdef DOMAIN
#undef DOMAIN
#endif
#ifdef OVERFLOW
#undef OVERFLOW
#endif

namespace godot {

struct Vector2iHash {
	size_t operator()(const Vector2i &v) const noexcept {
		uint64_t k = (static_cast<uint64_t>(static_cast<uint32_t>(v.x)) << 32) |
				static_cast<uint64_t>(static_cast<uint32_t>(v.y));
		k += 0x9e3779b97f4a7c15ULL;
		k = (k ^ (k >> 30)) * 0xbf58476d1ce4e5b9ULL;
		k = (k ^ (k >> 27)) * 0x94d049bb133111ebULL;
		k = k ^ (k >> 31);
		return static_cast<size_t>(k);
	}
};

enum class MathKind : uint8_t {
	INT = 0,
	RATIONAL = 1,
	FLOAT = 2,
	ERROR = 3,
};

enum class MathError : uint8_t {
	NONE = 0,
	DIV_ZERO = 1,
	DOMAIN = 2,
	OVERFLOW = 3,
	NAN_VAL = 4,
};

struct MathValuePOD {
	MathKind kind = MathKind::INT;
	MathError err = MathError::NONE;
	uint16_t complexity = 0;
	union {
		struct {
			int64_t num;
			int64_t den;
		} rat;
		double fval;
	};

	MathValuePOD() noexcept : kind(MathKind::INT), err(MathError::NONE), complexity(0) {
		rat.num = 0;
		rat.den = 1;
	}

	static MathValuePOD make(int p_kind, int64_t p_num, int64_t p_den, double p_fval, int p_err, int p_complexity) noexcept {
		MathValuePOD v;
		v.complexity = static_cast<uint16_t>(std::clamp(p_complexity, 0, 65535));
		int k = std::clamp(p_kind, 0, 3);
		int e = std::clamp(p_err, 0, 4);
		v.kind = static_cast<MathKind>(k);
		v.err = static_cast<MathError>(e);

		if (v.kind == MathKind::INT) {
			v.err = MathError::NONE;
			v.rat.num = p_num;
			v.rat.den = 1;
		} else if (v.kind == MathKind::RATIONAL) {
			if (p_den == 0) {
				v.kind = MathKind::ERROR;
				v.err = MathError::DIV_ZERO;
				v.rat.num = 0;
				v.rat.den = 1;
			} else if (p_den < 0) {
				if (p_num == std::numeric_limits<int64_t>::min() || p_den == std::numeric_limits<int64_t>::min()) {
					v.kind = MathKind::FLOAT;
					v.err = MathError::NONE;
					v.fval = static_cast<double>(p_num) / static_cast<double>(p_den);
				} else {
					v.err = MathError::NONE;
					v.rat.num = -p_num;
					v.rat.den = -p_den;
					if (v.rat.den == 1) {
						v.kind = MathKind::INT;
					}
				}
			} else {
				v.err = MathError::NONE;
				v.rat.num = p_num;
				v.rat.den = p_den;
				if (v.rat.den == 1) {
					v.kind = MathKind::INT;
				}
			}
		} else if (v.kind == MathKind::FLOAT) {
			if (!std::isfinite(p_fval)) {
				v.kind = MathKind::ERROR;
				v.err = MathError::NAN_VAL;
				v.rat.num = 0;
				v.rat.den = 1;
			} else {
				v.err = MathError::NONE;
				v.fval = p_fval;
			}
		} else {
			v.kind = MathKind::ERROR;
			if (v.err == MathError::NONE) {
				v.err = MathError::NAN_VAL;
			}
			v.rat.num = 0;
			v.rat.den = 1;
		}
		return v;
	}

	int64_t get_num() const noexcept {
		return (kind == MathKind::INT || kind == MathKind::RATIONAL) ? rat.num : 0;
	}

	int64_t get_den() const noexcept {
		return (kind == MathKind::RATIONAL) ? rat.den : 1;
	}

	double get_fval() const noexcept {
		if (kind == MathKind::FLOAT) {
			return fval;
		}
		if (kind == MathKind::INT) {
			return static_cast<double>(rat.num);
		}
		if (kind == MathKind::RATIONAL && rat.den != 0) {
			return static_cast<double>(rat.num) / static_cast<double>(rat.den);
		}
		return 0.0;
	}
};

static_assert(sizeof(MathValuePOD) == 24, "MathValuePOD must be 24 bytes");

enum WireType {
	WIRE_CLASSIC = 0,
	WIRE_JUNCTION = 1,
	WIRE_CROSSING = 2,
};

struct WireItem {
	float progress = 0.0f; // 0.0 .. 1.0 in tile units
	Vector2i move_dir = Vector2i(1, 0);
	MathValuePOD value;
	String cached_label;
	String cached_label_short;
	bool cached_is_prime = false;
	bool label_dirty = true;
};

struct PendingDelivery {
	int64_t building_id = 0;
	int32_t port_idx = 0;
	MathValuePOD value;
	Vector2i tile;
};

struct PortBinding {
	int64_t building_id = 0;
	int32_t port_idx = 0;
	Vector2i facing_dir = Vector2i(0, 0);
	bool can_accept = true;
};

struct WireCell {
	WireType type = WIRE_CLASSIC;
	uint8_t tier = 1; // 1, 2, 3
	Vector2i tile;

	// CLASSIC
	Vector2i dir = Vector2i(1, 0);
	bool has_item = false;
	WireItem item;

	// JUNCTION
	std::vector<Vector2i> dirs;
	std::vector<WireItem> items;
	int rr_idx = 0;

	// CROSSING (independent X and Y straight-through lanes)
	bool has_x_item = false;
	WireItem x_item;
	bool has_y_item = false;
	WireItem y_item;

	// Rolling 2-second throughput (8 x 0.25s buckets)
	uint64_t tp_last_bucket = 0;
	uint16_t tp_buckets[8] = {};

	// Geometry cache (CLASSIC & JUNCTION)
	Vector2i cache_in_dir = Vector2i(1, 0);
	uint8_t cache_in_mask = 0; // Bitmask of WIRE_DIRS feeding into a JUNCTION
	PackedVector2Array cache_pts;
	Vector2 cache_p0;
	Vector2 cache_p1;
	Vector2 cache_p2;
	Vector2 cache_arrow_pos;
	float cache_arrow_angle = 0.0f;

	bool has_any_item() const noexcept {
		if (type == WIRE_CLASSIC) {
			return has_item;
		}
		if (type == WIRE_CROSSING) {
			return has_x_item || has_y_item;
		}
		if (type == WIRE_JUNCTION) {
			return !items.empty();
		}
		return false;
	}

	int item_count() const noexcept {
		if (type == WIRE_CLASSIC) {
			return has_item ? 1 : 0;
		}
		if (type == WIRE_CROSSING) {
			return (has_x_item ? 1 : 0) + (has_y_item ? 1 : 0);
		}
		if (type == WIRE_JUNCTION) {
			return static_cast<int>(items.size());
		}
		return 0;
	}
};

class FastWireSystem : public Node2D {
	GDCLASS(FastWireSystem, Node2D)

private:
	static constexpr int CHUNK_SIZE = 16;
	static constexpr float TILE_PX = 16.0f;
	static constexpr double DIAG_LEN = 1.4142135623730951;

	std::array<Vector2i, 8> WIRE_DIRS;

	std::unordered_map<Vector2i, WireCell, Vector2iHash> wire_grid;
	std::unordered_set<Vector2i, Vector2iHash> active_wires;
	std::unordered_map<Vector2i, std::vector<Vector2i>, Vector2iHash> chunk_map;

	std::unordered_map<Vector2i, std::vector<PortBinding>, Vector2iHash> port_bindings;
	std::unordered_map<int64_t, std::vector<Vector2i>> building_port_tiles;
	std::vector<PendingDelivery> pending_deliveries;

	// Deterministic simulation scratch & dirty tracking
	std::vector<Vector2i> _sim_order;
	bool _active_order_dirty = true;

	// Simulation & visual state
	double anim_time = 0.0;
	double last_proc_anim_time = -1.0;
	uint64_t sim_tp_bucket = 0;
	bool visual_dirty = false;
	Transform2D last_canvas_transform;

	// Preview & debug state
	Array preview_points;
	bool is_previewing = false;
	int current_wire_dir_index = 0;
	Vector2i hover_tile = Vector2i(0, 0);
	bool has_hover_tile = false;
	bool debug_mode = false;
	int preview_tier = 1;
	int preview_wire_type = WIRE_CLASSIC;

	// Cached drawing resources & zero-allocation draw scratch buffers
	struct DeferredLabel {
		Vector2 pos;
		float box_w = 0.0f;
		const String *text = nullptr;
		Color color;
	};

	Ref<Font> cached_font;
	String cached_empty_set_str;
	bool font_checked = false;
	bool font_has_empty_set = false;
	PackedVector2Array scratch_classic_batches[3];
	PackedVector2Array scratch_chevron_batches[3];
	PackedVector2Array scratch_pill_pts;
	PackedVector2Array scratch_chevron_pts;
	PackedVector2Array scratch_junc_arm_pts;
	PackedColorArray scratch_junc_arm_aura_cols;
	PackedColorArray scratch_junc_arm_core_cols;
	PackedVector2Array scratch_junc_chev_pts;
	PackedColorArray scratch_junc_chev_cols;
	PackedVector2Array scratch_cross_h_pts;
	PackedColorArray scratch_cross_h_aura_cols;
	PackedColorArray scratch_cross_h_core_cols;
	PackedVector2Array scratch_cross_tick_pts;
	PackedColorArray scratch_cross_tick_cols;
	PackedVector2Array scratch_cross_sh_outer_pts;
	PackedVector2Array scratch_cross_sh_inner_pts;
	PackedVector2Array scratch_cross_v_pts;
	PackedColorArray scratch_cross_v_aura_cols;
	PackedColorArray scratch_cross_v_core_cols;
	PackedColorArray scratch_cross_v_spec_cols;
	PackedVector2Array scratch_cross_rail_pts;
	PackedVector2Array scratch_cross_rivet_pts;
	PackedVector2Array scratch_item_prime_pts;
	PackedVector2Array scratch_item_rim_pts;
	PackedColorArray scratch_item_rim_cols;
	PackedVector2Array scratch_item_fill_pts;
	PackedColorArray scratch_item_fill_cols;
	std::vector<DeferredLabel> scratch_item_labels;
	std::vector<const WireCell *> scratch_visible_cells;
	std::vector<const WireCell *> scratch_classic_cells[3];
	std::vector<const WireCell *> scratch_junctions;
	std::vector<const WireCell *> scratch_crossings;
	std::vector<const WireCell *> scratch_cells_with_items;

	// Internal helpers
	void ensure_cached_font();
	static Vector2i sanitize_dir(Vector2i d) noexcept;
	static uint8_t clamp_tier(int t) noexcept;
	static double tier_speed_tps(uint8_t tier) noexcept;
	static double cell_travel_rate(const WireCell &cell) noexcept;
	static Vector2i tile_to_chunk(Vector2i tile) noexcept;
	static bool is_prime_i64(int64_t n) noexcept;
	static String format_value_short(const MathValuePOD &v, int max_chars);
	static void populate_item_cache(WireItem &itm);
	static Color tier_fill_color(uint8_t tier) noexcept;
	static Color tier_outline_color(uint8_t tier) noexcept;
	static Color tier_pulse_color(uint8_t tier) noexcept;
	static Color value_badge_color(const MathValuePOD &v, double anim_t) noexcept;

	void chunk_insert(Vector2i tile);
	void chunk_remove(Vector2i tile);

	void mark_wire_active(Vector2i tile);
	void unmark_wire_active(Vector2i tile);
	void clear_active_wires();
	void refresh_sim_order();

	void advance_cell_tp_buckets(WireCell &cell, uint64_t current_bucket) noexcept;
	void record_cell_throughput(WireCell &cell) noexcept;
	double query_cell_throughput(const WireCell &cell) const noexcept;

	void trigger_cache_update(WireCell &cell);
	void notify_grid_changed(Vector2i t);
	static PackedVector2Array get_bezier_points(Vector2 p0, Vector2 p1, Vector2 p2, int segments);

	bool accept_item_internal(Vector2i tile, Vector2i from_dir, WireItem &src_item, float initial_progress);
	bool try_deliver_or_transfer(Vector2i next_t, Vector2i move_dir, WireItem &src_item, double rem_time);
	bool push_items_for_cell(Vector2i tile);
	void sync_active_flag(const WireCell &cell);

	void draw_chevron(Vector2 pos, float angle, float half_len, Color color, float width);
	void draw_pill(Vector2 center, float w, float h, Color color);
	void draw_math_item_full(Vector2 pos, const WireItem &item, float cached_ascent);
	void draw_wire_preview(Vector2i p, Vector2i in_dir, Vector2i out_dir);

	void mark_dirty();

protected:
	static void _bind_methods();

public:
	FastWireSystem();
	~FastWireSystem() override;

	void _ready() override;
	void _process(double delta) override;
	void _draw() override;

	// Coordinates & directions
	Vector2i pos_to_wire_tile(Vector2 pos) const;
	Vector2 wire_tile_to_pos(Vector2i tile) const;
	Vector2 snap_to_grid(Vector2 pos) const;
	Array get_wire_dirs_const() const;

	// Preview / debug properties
	bool get_debug_mode() const;
	void set_debug_mode(bool p_debug);

	Array get_preview_points() const;
	void set_preview_points(const Array &p_points);

	bool get_is_previewing() const;
	void set_is_previewing(bool p_previewing);

	int get_current_wire_dir_index() const;
	void set_current_wire_dir_index(int p_idx);

	Vector2i get_hover_tile() const;
	void set_hover_tile(Vector2i p_tile);
	void clear_hover_tile();

	int get_preview_tier() const;
	void set_preview_tier(int p_tier);

	int get_preview_wire_type() const;
	void set_preview_wire_type(int p_type);

	// PortBinding registry
	void register_input_port(Vector2i tile, int64_t building_id, int32_t port_idx, Vector2i facing_dir);
	void unregister_building_ports(int64_t building_id);
	void set_port_can_accept(int64_t building_id, int32_t port_idx, bool can_accept);
	Array drain_deliveries();

	// Math item transport & stepping
	bool accept_math_item(Vector2i tile, Vector2i from_dir, int kind, int64_t num, int64_t den, double fval, int err, int complexity);
	void step_sim(double dt_seconds, double speed_mult);

	// Wire editing & queries
	void set_wire(Vector2i pos, Vector2i dir, int tier = 1);
	void set_junction(Vector2i pos, const Variant &dir_or_dirs, int tier = 1);
	void set_crossing(Vector2i pos, int tier = 1);
	void add_junction_dir(Vector2i pos, Vector2i dir);
	void remove_wire(Vector2i pos);

	bool has_wire(Vector2i pos) const;
	String get_wire_type(Vector2i pos) const;
	Vector2i get_wire_dir(Vector2i pos) const;
	Array get_wire_dirs(Vector2i pos) const;
	int get_wire_tier(Vector2i pos) const;
	void set_wire_tier(Vector2i pos, int tier);
	Dictionary inspect_wire(Vector2i tile) const;
	int get_wire_count() const;
	int get_active_item_count() const;
	void clear();

	// Serialization
	Array serialize_wires() const;
	void deserialize_wires(const Array &data);
	Array serialize_items() const;
	void deserialize_items(const Array &data);
};

} // namespace godot

#endif // FAST_WIRE_SYSTEM_H
