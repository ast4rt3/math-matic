class_name MathValue
extends RefCounted

enum Kind {
	INT = 0,
	RATIONAL = 1,
	FLOAT = 2,
	ERROR = 3,
}

enum ErrorCode {
	NONE = 0,
	DIV_ZERO = 1,
	DOMAIN = 2,
	OVERFLOW = 3,
	NAN_VAL = 4,
}

const INT64_MAX: int = 9223372036854775807
const INT64_MIN: int = -9223372036854775807 - 1
const MAX_SAFE_FLOAT_INT: float = 9007199254740991.0 # 2^53 - 1
const MILLER_RABIN_BASES: Array[int] = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]

var kind: int = Kind.INT
var num: int = 0
var den: int = 1
var fval: float = 0.0
var error_code: int = ErrorCode.NONE
var complexity: int = 0


# --- Static Constructors ---

static func from_int(v: int, comp: int = 0) -> MathValue:
	var mv := MathValue.new()
	mv.kind = Kind.INT
	mv.num = v
	mv.den = 1
	mv.fval = float(v)
	mv.error_code = ErrorCode.NONE
	mv.complexity = maxi(0, comp)
	return mv


@warning_ignore("integer_division")
static func from_rational(n: int, d: int, comp: int = 0) -> MathValue:
	if d == 0:
		return from_error(ErrorCode.DIV_ZERO, comp)
	if n == 0:
		return from_int(0, comp)

	var nn: int = n
	var dd: int = d

	# Handle INT64_MIN safely before sign normalization / abs
	if nn == INT64_MIN or dd == INT64_MIN:
		while (nn & 1) == 0 and (dd & 1) == 0:
			nn >>= 1
			dd >>= 1
		if dd == INT64_MIN or (dd < 0 and nn == INT64_MIN):
			return from_float(float(n) / float(d), comp)

	if dd < 0:
		nn = -nn
		dd = -dd

	var g: int = _gcd_int(nn, dd)
	if g > 1:
		nn = nn / g
		dd = dd / g

	if dd == 1:
		return from_int(nn, comp)

	var mv := MathValue.new()
	mv.kind = Kind.RATIONAL
	mv.num = nn
	mv.den = dd
	mv.fval = float(nn) / float(dd)
	mv.error_code = ErrorCode.NONE
	mv.complexity = maxi(0, comp)
	return mv


static func from_float(f: float, comp: int = 0) -> MathValue:
	if is_nan(f) or is_inf(f):
		return from_error(ErrorCode.NAN_VAL, comp)
	var clean_f: float = 0.0 if f == 0.0 else f
	var mv := MathValue.new()
	mv.kind = Kind.FLOAT
	mv.num = 0
	mv.den = 1
	mv.fval = clean_f
	mv.error_code = ErrorCode.NONE
	mv.complexity = maxi(0, comp)
	return mv


static func from_error(code: int, comp: int = 0) -> MathValue:
	var mv := MathValue.new()
	mv.kind = Kind.ERROR
	mv.num = 0
	mv.den = 1
	mv.fval = NAN
	mv.error_code = code if code != ErrorCode.NONE else ErrorCode.NAN_VAL
	mv.complexity = maxi(0, comp)
	return mv


static func from_wire_tuple(
	p_kind: int,
	p_num: int,
	p_den: int,
	p_fval: float,
	p_err: int,
	p_comp: int
) -> MathValue:
	match p_kind:
		Kind.INT:
			return from_int(p_num, p_comp)
		Kind.RATIONAL:
			return from_rational(p_num, p_den, p_comp)
		Kind.FLOAT:
			return from_float(p_fval, p_comp)
		Kind.ERROR:
			return from_error(p_err, p_comp)
		_:
			return from_error(ErrorCode.NAN_VAL, p_comp)


static func from_dict(d: Dictionary) -> MathValue:
	var p_kind: int = int(d.get("kind", Kind.INT))
	var p_num: int = int(d.get("num", 0))
	var p_den: int = int(d.get("den", 1))
	var p_fval: float = float(d.get("fval", 0.0))
	var p_err: int = int(d.get("error_code", ErrorCode.NONE))
	var p_comp: int = int(d.get("complexity", 0))
	return from_wire_tuple(p_kind, p_num, p_den, p_fval, p_err, p_comp)


static func parse_literal(text: String) -> MathValue:
	var s: String = text.strip_edges()
	if s.is_empty():
		return from_error(ErrorCode.NAN_VAL)

	if s.begins_with("ERR:"):
		match s:
			"ERR:DIV0":
				return from_error(ErrorCode.DIV_ZERO)
			"ERR:DOMAIN":
				return from_error(ErrorCode.DOMAIN)
			"ERR:OVF":
				return from_error(ErrorCode.OVERFLOW)
			_:
				return from_error(ErrorCode.NAN_VAL)

	if s.begins_with("~"):
		var fpart: String = s.substr(1).strip_edges()
		if fpart.is_valid_float():
			return from_float(fpart.to_float())
		return from_error(ErrorCode.NAN_VAL)

	var slash_idx: int = s.find("/")
	if slash_idx != -1:
		var left: String = s.substr(0, slash_idx).strip_edges()
		var right: String = s.substr(slash_idx + 1).strip_edges()
		if left.is_valid_int() and right.is_valid_int():
			var ln: Variant = _try_parse_int64(left)
			var rd: Variant = _try_parse_int64(right)
			if ln != null and rd != null:
				return from_rational(int(ln), int(rd))
			var fl: float = left.to_float()
			var fr: float = right.to_float()
			if fr == 0.0:
				return from_error(ErrorCode.DIV_ZERO)
			return from_float(fl / fr)
		return from_error(ErrorCode.NAN_VAL)

	if s.is_valid_int():
		var parsed: Variant = _try_parse_int64(s)
		if parsed != null:
			return from_int(int(parsed))
		return from_float(s.to_float())

	if s.is_valid_float():
		return from_float(s.to_float())

	return from_error(ErrorCode.NAN_VAL)


# --- Instance Methods ---

func duplicate_val() -> MathValue:
	var mv := MathValue.new()
	mv.kind = kind
	mv.num = num
	mv.den = den
	mv.fval = fval
	mv.error_code = error_code
	mv.complexity = complexity
	return mv


func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"num": num,
		"den": den,
		"fval": fval,
		"error_code": error_code,
		"complexity": complexity,
	}


func canonical_key() -> String:
	match kind:
		Kind.INT:
			return str(num)
		Kind.RATIONAL:
			return "%d/%d" % [num, den]
		Kind.FLOAT:
			var clean_f: float = 0.0 if absf(fval) < 0.00005 else fval
			var abs_v: float = absf(fval)
			if abs_v >= 1e12 or (abs_v > 0.0 and abs_v < 1e-4):
				return "~%.4e" % fval
			return "~%.4f" % clean_f
		Kind.ERROR:
			match error_code:
				ErrorCode.DIV_ZERO:
					return "ERR:DIV0"
				ErrorCode.DOMAIN:
					return "ERR:DOMAIN"
				ErrorCode.OVERFLOW:
					return "ERR:OVF"
				_:
					return "ERR:NAN"
		_:
			return "ERR:NAN"


func display_short(max_chars: int = 6) -> String:
	var limit: int = maxi(2, max_chars)
	match kind:
		Kind.ERROR:
			if limit < 4:
				return "ERR".substr(0, limit)
			match error_code:
				ErrorCode.DIV_ZERO:
					return "DIV0"
				ErrorCode.DOMAIN:
					return "DOM!"
				ErrorCode.OVERFLOW:
					return "OVF!"
				_:
					return "NaN"
		Kind.INT:
			var s: String = str(num)
			if s.length() <= limit:
				return s
			return _format_compact_float(float(num), limit)
		Kind.RATIONAL:
			var s: String = "%d/%d" % [num, den]
			if s.length() <= limit:
				return s
			return _format_compact_float(to_float(), limit)
		Kind.FLOAT:
			return _format_compact_float(fval, limit)
		_:
			return "ERR"


func display_full() -> String:
	match kind:
		Kind.INT:
			return str(num)
		Kind.RATIONAL:
			return "%d/%d" % [num, den]
		Kind.FLOAT:
			return _format_float_trimmed(fval, 6)
		Kind.ERROR:
			return canonical_key()
		_:
			return "ERR:NAN"


func to_float() -> float:
	match kind:
		Kind.INT:
			return float(num)
		Kind.RATIONAL:
			return float(num) / float(den)
		Kind.FLOAT:
			return fval
		_:
			return NAN


func is_error() -> bool:
	return kind == Kind.ERROR


func is_int() -> bool:
	return kind == Kind.INT


func is_rational() -> bool:
	return kind == Kind.RATIONAL


func is_zero() -> bool:
	match kind:
		Kind.INT, Kind.RATIONAL:
			return num == 0
		Kind.FLOAT:
			return fval == 0.0
		_:
			return false


func is_even() -> bool:
	return kind == Kind.INT and (num % 2 == 0)


@warning_ignore("integer_division")
func is_prime() -> bool:
	if kind != Kind.INT or num < 2:
		return false
	if num == 2 or num == 3:
		return true
	if (num & 1) == 0 or (num % 3) == 0:
		return false
	if num < 10000:
		var d: int = 5
		while d * d <= num:
			if (num % d) == 0 or (num % (d + 2)) == 0:
				return false
			d += 6
		return true

	# Deterministic Miller-Rabin for all 64-bit signed integers
	var d_val: int = num - 1
	var s_val: int = 0
	while (d_val & 1) == 0:
		d_val >>= 1
		s_val += 1

	for base in MILLER_RABIN_BASES:
		if base >= num:
			break
		if not _miller_rabin_witness(base, d_val, s_val, num):
			return false
	return true


func is_perfect_square() -> bool:
	if kind != Kind.INT or num < 0:
		return false
	return _isqrt_exact(num) >= 0


func equals(other: MathValue, eps: float = 1e-6) -> bool:
	if other == null or is_error() or other.is_error():
		return false
	if kind == Kind.INT and other.kind == Kind.INT:
		return num == other.num
	if kind == Kind.RATIONAL and other.kind == Kind.RATIONAL:
		return num == other.num and den == other.den
	if (kind == Kind.INT and other.kind == Kind.RATIONAL) or (kind == Kind.RATIONAL and other.kind == Kind.INT):
		# Normalized rationals always have den > 1, so they cannot equal an integer
		return false
	return absf(to_float() - other.to_float()) <= eps


@warning_ignore("integer_division")
func compare_to(other: MathValue) -> int:
	if other == null:
		return 1
	if is_error() and other.is_error():
		return -1 if error_code < other.error_code else (1 if error_code > other.error_code else 0)
	if is_error():
		return 1
	if other.is_error():
		return -1

	if kind == Kind.INT and other.kind == Kind.INT:
		return -1 if num < other.num else (1 if num > other.num else 0)

	if (kind == Kind.INT or kind == Kind.RATIONAL) and (other.kind == Kind.INT or other.kind == Kind.RATIONAL):
		var a_n: int = num
		var a_d: int = den if kind == Kind.RATIONAL else 1
		var b_n: int = other.num
		var b_d: int = other.den if other.kind == Kind.RATIONAL else 1

		if not _would_mul_overflow(a_n, b_d) and not _would_mul_overflow(b_n, a_d):
			var lhs: int = a_n * b_d
			var rhs: int = b_n * a_d
			return -1 if lhs < rhs else (1 if lhs > rhs else 0)

		# Overflow-safe exact comparison via integer floor + fractional remainder
		var a_q: int = _floor_div(a_n, a_d)
		var b_q: int = _floor_div(b_n, b_d)
		if a_q != b_q:
			return -1 if a_q < b_q else 1
		var a_r: int = a_n - a_q * a_d
		var b_r: int = b_n - b_q * b_d
		if not _would_mul_overflow(a_r, b_d) and not _would_mul_overflow(b_r, a_d):
			var rl: int = a_r * b_d
			var rr: int = b_r * a_d
			return -1 if rl < rr else (1 if rl > rr else 0)
		var fa_r: float = float(a_r) / float(a_d)
		var fb_r: float = float(b_r) / float(b_d)
		return -1 if fa_r < fb_r else (1 if fa_r > fb_r else 0)

	var fa: float = to_float()
	var fb: float = other.to_float()
	return -1 if fa < fb else (1 if fa > fb else 0)


# --- Safe Overflow Helpers ---

static func _would_add_overflow(a: int, b: int) -> bool:
	if b > 0 and a > INT64_MAX - b:
		return true
	if b < 0 and a < INT64_MIN - b:
		return true
	return false


static func _would_sub_overflow(a: int, b: int) -> bool:
	if b < 0 and a > INT64_MAX + b:
		return true
	if b > 0 and a < INT64_MIN + b:
		return true
	return false


@warning_ignore("integer_division")
static func _would_mul_overflow(a: int, b: int) -> bool:
	if a == 0 or b == 0:
		return false
	if a == INT64_MIN:
		return b != 1
	if b == INT64_MIN:
		return a != 1
	var aa: int = absi(a)
	var bb: int = absi(b)
	if (a > 0) == (b > 0):
		return aa > (INT64_MAX / bb)
	var max_aa: int = (INT64_MAX / bb) + (1 if (INT64_MAX % bb) == bb - 1 else 0)
	return aa > max_aa


# --- Static Math Operations ---

@warning_ignore("integer_division")
static func add(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 1)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err

	if a.kind == Kind.INT and b.kind == Kind.INT:
		if not _would_add_overflow(a.num, b.num):
			return from_int(a.num + b.num, comp)
		return from_float(float(a.num) + float(b.num), comp)

	if (a.kind == Kind.INT or a.kind == Kind.RATIONAL) and (b.kind == Kind.INT or b.kind == Kind.RATIONAL):
		var a_d: int = a.den if a.kind == Kind.RATIONAL else 1
		var b_d: int = b.den if b.kind == Kind.RATIONAL else 1
		var g: int = _gcd_int(a_d, b_d)
		var a_scale: int = b_d / g
		var b_scale: int = a_d / g
		if not _would_mul_overflow(a.num, a_scale) \
				and not _would_mul_overflow(b.num, b_scale) \
				and not _would_mul_overflow(a_d, a_scale):
			var t1: int = a.num * a_scale
			var t2: int = b.num * b_scale
			var new_den: int = a_d * a_scale
			if not _would_add_overflow(t1, t2):
				return from_rational(t1 + t2, new_den, comp)
		return from_float(a.to_float() + b.to_float(), comp)

	return from_float(a.to_float() + b.to_float(), comp)


@warning_ignore("integer_division")
static func sub(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 1)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err

	if a.kind == Kind.INT and b.kind == Kind.INT:
		if not _would_sub_overflow(a.num, b.num):
			return from_int(a.num - b.num, comp)
		return from_float(float(a.num) - float(b.num), comp)

	if (a.kind == Kind.INT or a.kind == Kind.RATIONAL) and (b.kind == Kind.INT or b.kind == Kind.RATIONAL):
		var a_d: int = a.den if a.kind == Kind.RATIONAL else 1
		var b_d: int = b.den if b.kind == Kind.RATIONAL else 1
		var g: int = _gcd_int(a_d, b_d)
		var a_scale: int = b_d / g
		var b_scale: int = a_d / g
		if not _would_mul_overflow(a.num, a_scale) \
				and not _would_mul_overflow(b.num, b_scale) \
				and not _would_mul_overflow(a_d, a_scale):
			var t1: int = a.num * a_scale
			var t2: int = b.num * b_scale
			var new_den: int = a_d * a_scale
			if not _would_sub_overflow(t1, t2):
				return from_rational(t1 - t2, new_den, comp)
		return from_float(a.to_float() - b.to_float(), comp)

	return from_float(a.to_float() - b.to_float(), comp)


@warning_ignore("integer_division")
static func mul(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 2)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err

	if a.kind == Kind.INT and b.kind == Kind.INT:
		if not _would_mul_overflow(a.num, b.num):
			return from_int(a.num * b.num, comp)
		return from_float(float(a.num) * float(b.num), comp)

	if (a.kind == Kind.INT or a.kind == Kind.RATIONAL) and (b.kind == Kind.INT or b.kind == Kind.RATIONAL):
		var a_n: int = a.num
		var a_d: int = a.den if a.kind == Kind.RATIONAL else 1
		var b_n: int = b.num
		var b_d: int = b.den if b.kind == Kind.RATIONAL else 1
		if a_n == 0 or b_n == 0:
			return from_int(0, comp)
		# Cross-reduce before multiplying to avoid unnecessary overflow
		var g1: int = _gcd_int(a_n, b_d)
		var g2: int = _gcd_int(b_n, a_d)
		a_n = a_n / g1
		b_d = b_d / g1
		b_n = b_n / g2
		a_d = a_d / g2
		if not _would_mul_overflow(a_n, b_n) and not _would_mul_overflow(a_d, b_d):
			return from_rational(a_n * b_n, a_d * b_d, comp)
		return from_float(a.to_float() * b.to_float(), comp)

	return from_float(a.to_float() * b.to_float(), comp)


@warning_ignore("integer_division")
static func div(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 2)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	if b.is_zero():
		return from_error(ErrorCode.DIV_ZERO, comp)

	if (a.kind == Kind.INT or a.kind == Kind.RATIONAL) and (b.kind == Kind.INT or b.kind == Kind.RATIONAL):
		var a_n: int = a.num
		var a_d: int = a.den if a.kind == Kind.RATIONAL else 1
		var b_n: int = b.num
		var b_d: int = b.den if b.kind == Kind.RATIONAL else 1
		if a_n == 0:
			return from_int(0, comp)
		# a / b = (a_n * b_d) / (a_d * b_n) with cross-reduction
		var g1: int = _gcd_int(a_n, b_n)
		var g2: int = _gcd_int(b_d, a_d)
		a_n = a_n / g1
		b_n = b_n / g1
		b_d = b_d / g2
		a_d = a_d / g2
		if not _would_mul_overflow(a_n, b_d) and not _would_mul_overflow(a_d, b_n):
			return from_rational(a_n * b_d, a_d * b_n, comp)
		return from_float(a.to_float() / b.to_float(), comp)

	return from_float(a.to_float() / b.to_float(), comp)


@warning_ignore("integer_division")
static func divmod(a: MathValue, b: MathValue) -> Array[MathValue]:
	var comp: int = _bin_comp(a, b, 2)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return [err, err.duplicate_val()]
	if b.is_zero():
		var dz := from_error(ErrorCode.DIV_ZERO, comp)
		return [dz, dz.duplicate_val()]

	if a.kind == Kind.INT and b.kind == Kind.INT:
		if a.num == INT64_MIN and b.num == -1:
			return [from_float(-float(INT64_MIN), comp), from_int(0, comp)]
		var q: int = a.num / b.num
		var r: int = a.num % b.num
		# Euclidean normalization: 0 <= r < |b|
		if r < 0:
			if b.num > 0:
				r += b.num
				q -= 1
			else:
				r -= b.num
				q += 1
		return [from_int(q, comp), from_int(r, comp)]

	var quot_mv: MathValue = div(a, b)
	if quot_mv.is_error():
		return [quot_mv, quot_mv.duplicate_val()]
	var q_int: MathValue = floor_val(quot_mv) if b.to_float() > 0.0 else ceil_val(quot_mv)
	if q_int.is_error():
		return [q_int, q_int.duplicate_val()]
	q_int.complexity = comp
	var prod: MathValue = mul(q_int, b)
	var rem: MathValue = sub(a, prod)
	rem.complexity = comp
	return [q_int, rem]


static func mod(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 2)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	if b.is_zero():
		return from_error(ErrorCode.DIV_ZERO, comp)

	if a.kind == Kind.INT and b.kind == Kind.INT:
		var dm: Array[MathValue] = divmod(a, b)
		return dm[1]

	if (a.kind == Kind.INT or a.kind == Kind.RATIONAL) and (b.kind == Kind.INT or b.kind == Kind.RATIONAL):
		var dm_r: Array[MathValue] = divmod(a, b)
		return dm_r[1]

	var fb: float = absf(b.to_float())
	var r_f: float = fposmod(a.to_float(), fb)
	return from_float(r_f, comp)


@warning_ignore("integer_division")
static func power(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 4)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err

	if b.kind == Kind.INT and b.num != INT64_MIN and absi(b.num) <= 64 \
			and (a.kind == Kind.INT or a.kind == Kind.RATIONAL):
		var exp_i: int = b.num
		if exp_i == 0:
			return from_int(1, comp)
		var base_n: int = a.num
		var base_d: int = a.den if a.kind == Kind.RATIONAL else 1
		if exp_i < 0:
			if base_n == 0:
				return from_error(ErrorCode.DIV_ZERO, comp)
			var tmp: int = base_n
			base_n = base_d
			base_d = tmp
			if base_d < 0:
				if base_d == INT64_MIN or base_n == INT64_MIN:
					return from_float(pow(a.to_float(), float(exp_i)), comp)
				base_n = -base_n
				base_d = -base_d
			exp_i = -exp_i

		var res_n: int = 1
		var res_d: int = 1
		var cur_n: int = base_n
		var cur_d: int = base_d
		var e: int = exp_i
		var overflowed: bool = false

		while e > 0:
			if (e & 1) == 1:
				if _would_mul_overflow(res_n, cur_n) or _would_mul_overflow(res_d, cur_d):
					overflowed = true
					break
				res_n *= cur_n
				res_d *= cur_d
			e >>= 1
			if e > 0:
				if _would_mul_overflow(cur_n, cur_n) or _would_mul_overflow(cur_d, cur_d):
					overflowed = true
					break
				cur_n *= cur_n
				cur_d *= cur_d

		if not overflowed:
			return from_rational(res_n, res_d, comp)
		return from_float(pow(a.to_float(), float(b.num)), comp)

	var fa: float = a.to_float()
	var fb: float = b.to_float()
	if fa == 0.0 and fb < 0.0:
		return from_error(ErrorCode.DIV_ZERO, comp)
	if fa < 0.0 and not b.is_int():
		return from_error(ErrorCode.DOMAIN, comp)
	return from_float(pow(fa, fb), comp)


static func neg(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 1)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			if a.num == INT64_MIN:
				return from_float(-float(a.num), comp)
			return from_int(-a.num, comp)
		Kind.RATIONAL:
			if a.num == INT64_MIN:
				return from_float(-a.to_float(), comp)
			return from_rational(-a.num, a.den, comp)
		Kind.FLOAT:
			return from_float(-a.fval, comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


static func abs_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 4)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			if a.num == INT64_MIN:
				return from_float(-float(a.num), comp)
			return from_int(absi(a.num), comp)
		Kind.RATIONAL:
			if a.num == INT64_MIN:
				return from_float(absf(a.to_float()), comp)
			return from_rational(absi(a.num), a.den, comp)
		Kind.FLOAT:
			return from_float(absf(a.fval), comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


static func sqrt_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 4)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			if a.num < 0:
				return from_error(ErrorCode.DOMAIN, comp)
			var r: int = _isqrt_exact(a.num)
			if r >= 0:
				return from_int(r, comp)
			return from_float(sqrt(float(a.num)), comp)
		Kind.RATIONAL:
			if a.num < 0:
				return from_error(ErrorCode.DOMAIN, comp)
			var rn: int = _isqrt_exact(a.num)
			var rd: int = _isqrt_exact(a.den)
			if rn >= 0 and rd > 0:
				return from_rational(rn, rd, comp)
			return from_float(sqrt(a.to_float()), comp)
		Kind.FLOAT:
			if a.fval < 0.0:
				return from_error(ErrorCode.DOMAIN, comp)
			return from_float(sqrt(a.fval), comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


@warning_ignore("integer_division")
static func floor_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 4)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			return from_int(a.num, comp)
		Kind.RATIONAL:
			return from_int(_floor_div(a.num, a.den), comp)
		Kind.FLOAT:
			var f: float = floor(a.fval)
			if absf(f) <= MAX_SAFE_FLOAT_INT:
				return from_int(int(f), comp)
			return from_float(f, comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


@warning_ignore("integer_division")
static func ceil_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 4)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			return from_int(a.num, comp)
		Kind.RATIONAL:
			var q: int = a.num / a.den
			if a.num > 0 and (a.num % a.den) != 0:
				q += 1
			return from_int(q, comp)
		Kind.FLOAT:
			var f: float = ceil(a.fval)
			if absf(f) <= MAX_SAFE_FLOAT_INT:
				return from_int(int(f), comp)
			return from_float(f, comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


@warning_ignore("integer_division")
static func round_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 4)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	match a.kind:
		Kind.INT:
			return from_int(a.num, comp)
		Kind.RATIONAL:
			var neg_sign: bool = a.num < 0
			var q: int = absi(a.num / a.den)
			var r: int = absi(a.num % a.den)
			if r >= a.den - r:
				q += 1
			return from_int(-q if neg_sign else q, comp)
		Kind.FLOAT:
			var f: float = round(a.fval)
			if absf(f) <= MAX_SAFE_FLOAT_INT:
				return from_int(int(f), comp)
			return from_float(f, comp)
		_:
			return from_error(ErrorCode.NAN_VAL, comp)


static func gcd_val(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 4)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	if not a.is_int() or not b.is_int():
		return from_error(ErrorCode.DOMAIN, comp)
	if (a.num == INT64_MIN and b.num == 0) or (b.num == INT64_MIN and a.num == 0) \
			or (a.num == INT64_MIN and b.num == INT64_MIN):
		return from_float(-float(INT64_MIN), comp)
	return from_int(_gcd_int(a.num, b.num), comp)


@warning_ignore("integer_division")
static func lcm_val(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 4)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	if not a.is_int() or not b.is_int():
		return from_error(ErrorCode.DOMAIN, comp)
	if a.num == 0 or b.num == 0:
		return from_int(0, comp)
	if a.num == INT64_MIN or b.num == INT64_MIN:
		var g_min: int = _gcd_int(a.num, b.num)
		return from_float(absf(float(a.num) / float(g_min)) * absf(float(b.num)), comp)
	var g: int = _gcd_int(a.num, b.num)
	var aa: int = absi(a.num) / g
	var bb: int = absi(b.num)
	if not _would_mul_overflow(aa, bb):
		return from_int(aa * bb, comp)
	return from_float(float(aa) * float(bb), comp)


static func log10_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 6)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	var fa: float = a.to_float()
	if fa <= 0.0:
		return from_error(ErrorCode.DOMAIN, comp)
	return from_float(log(fa) / log(10.0), comp)


static func ln_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 6)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	var fa: float = a.to_float()
	if fa <= 0.0:
		return from_error(ErrorCode.DOMAIN, comp)
	return from_float(log(fa), comp)


static func exp_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 6)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	return from_float(exp(a.to_float()), comp)


static func sin_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 6)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	return from_float(sin(a.to_float()), comp)


static func cos_val(a: MathValue) -> MathValue:
	var comp: int = _un_comp(a, 6)
	if a == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	return from_float(cos(a.to_float()), comp)


static func min_val(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 4)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	var res: MathValue = a.duplicate_val() if a.compare_to(b) <= 0 else b.duplicate_val()
	res.complexity = comp
	return res


static func max_val(a: MathValue, b: MathValue) -> MathValue:
	var comp: int = _bin_comp(a, b, 4)
	var err: MathValue = _check_bin_errors(a, b, comp)
	if err != null:
		return err
	var res: MathValue = a.duplicate_val() if a.compare_to(b) >= 0 else b.duplicate_val()
	res.complexity = comp
	return res


# --- Private Helpers ---

static func _bin_comp(a: MathValue, b: MathValue, op_cost: int) -> int:
	var ca: int = a.complexity if a != null else 0
	var cb: int = b.complexity if b != null else 0
	return maxi(ca, cb) + op_cost


static func _un_comp(a: MathValue, op_cost: int) -> int:
	return (a.complexity if a != null else 0) + op_cost


static func _check_bin_errors(a: MathValue, b: MathValue, comp: int) -> MathValue:
	if a == null or b == null:
		return from_error(ErrorCode.NAN_VAL, comp)
	if a.is_error():
		return from_error(a.error_code, comp)
	if b.is_error():
		return from_error(b.error_code, comp)
	return null


@warning_ignore("integer_division")
static func _floor_div(n: int, d: int) -> int:
	# Assumes d > 0
	var q: int = n / d
	if n < 0 and (n % d) != 0:
		q -= 1
	return q


static func _gcd_int(a: int, b: int) -> int:
	var x: int = a
	var y: int = b
	# Avoid absi(INT64_MIN) by performing one Euclidean step first if needed
	if x == INT64_MIN:
		if y == 0 or y == INT64_MIN:
			return 1
		x = x % y
	if y == INT64_MIN:
		if x == 0:
			return 1
		y = y % x
	x = absi(x)
	y = absi(y)
	while y != 0:
		var t: int = x % y
		x = y
		y = t
	return x


@warning_ignore("integer_division")
static func _isqrt_exact(n: int) -> int:
	if n < 0:
		return -1
	if n < 2:
		return n
	# Initial estimate via float sqrt, then exact integer Newton refinement
	var x: int = int(sqrt(float(n)))
	if x <= 0:
		x = 1
	# Newton iteration converges to floor(sqrt(n))
	while true:
		var next_x: int = (x + (n / x)) / 2
		if next_x >= x:
			break
		x = next_x
	# Fine-tune around x without squaring overflow
	while x <= INT64_MAX / x and (x + 1) <= INT64_MAX / (x + 1) and (x + 1) * (x + 1) <= n:
		x += 1
	while x > 0 and (x > INT64_MAX / x or x * x > n):
		x -= 1
	if x <= INT64_MAX / x and x * x == n:
		return x
	return -1


static func _add_mod(a: int, b: int, m: int) -> int:
	var am: int = a % m
	var bm: int = b % m
	if am >= m - bm:
		return am - (m - bm)
	return am + bm


static func _mul_mod(a: int, b: int, m: int) -> int:
	var res: int = 0
	var x: int = a % m
	var y: int = b % m
	while y > 0:
		if (y & 1) == 1:
			res = _add_mod(res, x, m)
		x = _add_mod(x, x, m)
		y >>= 1
	return res


static func _pow_mod(base: int, exp_val_i: int, m: int) -> int:
	var res: int = 1
	var b: int = base % m
	var e: int = exp_val_i
	while e > 0:
		if (e & 1) == 1:
			res = _mul_mod(res, b, m)
		b = _mul_mod(b, b, m)
		e >>= 1
	return res


static func _miller_rabin_witness(a: int, d: int, s: int, n: int) -> bool:
	var x: int = _pow_mod(a, d, n)
	if x == 1 or x == n - 1:
		return true
	for _r in range(1, s):
		x = _mul_mod(x, x, n)
		if x == n - 1:
			return true
	return false


static func _try_parse_int64(s: String) -> Variant:
	var neg_sign: bool = false
	var idx: int = 0
	if s.begins_with("-"):
		neg_sign = true
		idx = 1
	elif s.begins_with("+"):
		idx = 1
	if idx >= s.length():
		return null
	var acc: int = 0
	for i in range(idx, s.length()):
		var c: int = s.unicode_at(i) - 48
		if c < 0 or c > 9:
			return null
		if neg_sign:
			# Accumulate negatively so INT64_MIN parses cleanly
			if acc < -922337203685477580 or (acc == -922337203685477580 and c > 8):
				return null
			acc = acc * 10 - c
		else:
			if acc > 922337203685477580 or (acc == 922337203685477580 and c > 7):
				return null
			acc = acc * 10 + c
	return acc


static func _format_float_trimmed(v: float, decimals: int) -> String:
	var clean_v: float = 0.0 if v == 0.0 else v
	var abs_v: float = absf(clean_v)
	if abs_v >= 1e12 or (abs_v > 0.0 and abs_v < 1e-4):
		return "%.4e" % clean_v
	var fmt: String = "%%.%df" % decimals
	var s: String = fmt % clean_v
	if s.find(".") != -1:
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		if s.ends_with("."):
			s = s.substr(0, s.length() - 1)
	if s == "-0":
		return "0"
	return s


static func _format_compact_float(v: float, limit: int) -> String:
	var clean_v: float = 0.0 if v == 0.0 else v
	var abs_v: float = absf(clean_v)
	if abs_v >= 1e9:
		return _fit_sci(clean_v, limit)
	if abs_v >= 1e6:
		var ms: String = _format_float_trimmed(clean_v / 1e6, 1) + "M"
		if ms.length() <= limit:
			return ms
	if abs_v >= 1e4:
		var ks: String = _format_float_trimmed(clean_v / 1e3, 1) + "k"
		if ks.length() <= limit:
			return ks
	for dec in [3, 2, 1, 0]:
		var s: String = _format_float_trimmed(clean_v, dec)
		if s.length() <= limit:
			return s
	return _fit_sci(clean_v, limit)


static func _fit_sci(v: float, limit: int) -> String:
	var s1: String = ("%.1e" % v).replace("e+0", "e").replace("e+", "e").replace("e-0", "e-")
	if s1.length() <= limit:
		return s1
	var s0: String = ("%.0e" % v).replace("e+0", "e").replace("e+", "e").replace("e-0", "e-")
	if s0.length() <= limit:
		return s0
	return s0.substr(0, limit)
