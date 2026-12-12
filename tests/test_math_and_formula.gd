extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	_run_all_tests()
	print("==========================================")
	print("Math & Formula Engine Tests: %d passed, %d failed" % [_passed, _failed])
	print("==========================================")
	quit(0 if _failed == 0 else 1)


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s | expected=%s actual=%s" % [msg, str(expected), str(actual)])


func _assert_approx(actual: float, expected: float, eps: float, msg: String) -> void:
	if not is_nan(actual) and absf(actual - expected) <= eps:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s | expected~=%f actual=%f" % [msg, expected, actual])


func _run_all_tests() -> void:
	_test_math_value_constructors_and_reduction()
	_test_math_value_overflow_and_promotion()
	_test_math_value_predicates()
	_test_math_value_formatting_and_serialization()
	_test_math_value_operations()
	_test_formula_recipe()
	_test_formula_lexer()
	_test_formula_precedence_and_unary()
	_test_formula_variables_and_masks()
	_test_formula_functions_and_short_circuit_if()
	_test_formula_complexity_and_tech_gating()
	_test_formula_runtime_errors_and_vm_safety()
	_test_preset_recipes()


func _test_math_value_constructors_and_reduction() -> void:
	var r1 := MathValue.from_rational(6, 8)
	_assert_eq(r1.kind, MathValue.Kind.RATIONAL, "6/8 is RATIONAL")
	_assert_eq(r1.num, 3, "6/8 reduces num to 3")
	_assert_eq(r1.den, 4, "6/8 reduces den to 4")

	var r2 := MathValue.from_rational(6, -8)
	_assert_eq(r2.num, -3, "6/-8 moves sign to numerator")
	_assert_eq(r2.den, 4, "6/-8 normalizes den > 0")

	var r3 := MathValue.from_rational(-6, -8)
	_assert_eq(r3.num, 3, "-6/-8 cancels signs num")
	_assert_eq(r3.den, 4, "-6/-8 cancels signs den")

	var r_demote := MathValue.from_rational(12, 4)
	_assert_true(r_demote.is_int(), "12/4 demotes to INT")
	_assert_eq(r_demote.num, 3, "12/4 demoted value is 3")

	var r_zero := MathValue.from_rational(0, -9)
	_assert_true(r_zero.is_int() and r_zero.is_zero(), "0/-9 demotes to INT 0")

	var r_div0 := MathValue.from_rational(5, 0)
	_assert_true(r_div0.is_error(), "5/0 is ERROR")
	_assert_eq(r_div0.error_code, MathValue.ErrorCode.DIV_ZERO, "5/0 error code DIV_ZERO")

	var f_nan := MathValue.from_float(NAN)
	_assert_true(f_nan.is_error(), "from_float(NAN) is ERROR")
	_assert_eq(f_nan.error_code, MathValue.ErrorCode.NAN_VAL, "from_float(NAN) -> NAN_VAL")

	var f_inf := MathValue.from_float(INF)
	_assert_true(f_inf.is_error(), "from_float(INF) is ERROR")
	_assert_eq(f_inf.error_code, MathValue.ErrorCode.NAN_VAL, "from_float(INF) -> NAN_VAL")

	var f_ninf := MathValue.from_float(-INF)
	_assert_true(f_ninf.is_error(), "from_float(-INF) is ERROR")


func _test_math_value_overflow_and_promotion() -> void:
	_assert_true(MathValue._would_add_overflow(MathValue.INT64_MAX, 1), "INT64_MAX + 1 overflows")
	_assert_true(MathValue._would_add_overflow(MathValue.INT64_MIN, -1), "INT64_MIN + -1 overflows")
	_assert_true(not MathValue._would_add_overflow(MathValue.INT64_MAX, -1), "INT64_MAX + -1 safe")
	_assert_true(MathValue._would_mul_overflow(MathValue.INT64_MAX, 2), "INT64_MAX * 2 overflows")
	_assert_true(MathValue._would_mul_overflow(MathValue.INT64_MIN, -1), "INT64_MIN * -1 overflows")
	_assert_true(not MathValue._would_mul_overflow(MathValue.INT64_MIN, 1), "INT64_MIN * 1 safe")
	_assert_true(not MathValue._would_mul_overflow(1000000, 1000000), "1e6 * 1e6 safe")

	var big_a := MathValue.from_int(MathValue.INT64_MAX)
	var one := MathValue.from_int(1)
	var sum_ovf := MathValue.add(big_a, one)
	_assert_eq(sum_ovf.kind, MathValue.Kind.FLOAT, "INT64_MAX + 1 promotes to FLOAT")
	_assert_approx(sum_ovf.to_float(), float(MathValue.INT64_MAX) + 1.0, 1e10, "INT64_MAX + 1 float approx")

	var mul_ovf := MathValue.mul(big_a, MathValue.from_int(2))
	_assert_eq(mul_ovf.kind, MathValue.Kind.FLOAT, "INT64_MAX * 2 promotes to FLOAT")

	# Rational cross-multiplication overflow promotion
	var big_r1 := MathValue.from_rational(1, 5000000003)
	var big_r2 := MathValue.from_rational(1, 5000000029)
	var big_r_sum := MathValue.add(big_r1, big_r2)
	_assert_eq(big_r_sum.kind, MathValue.Kind.FLOAT, "Huge coprime rational sum promotes to FLOAT")
	_assert_approx(big_r_sum.to_float(), 1.0 / 5000000003.0 + 1.0 / 5000000029.0, 1e-18, "Huge rational sum accurate")

	# Exact power within 64-bit vs overflow promotion
	var p_exact := MathValue.power(MathValue.from_int(2), MathValue.from_int(60))
	_assert_true(p_exact.is_int(), "2^60 stays exact INT")
	_assert_eq(p_exact.num, 1152921504606846976, "2^60 exact value")

	var p_ovf := MathValue.power(MathValue.from_int(10), MathValue.from_int(25))
	_assert_eq(p_ovf.kind, MathValue.Kind.FLOAT, "10^25 promotes to FLOAT")
	_assert_approx(p_ovf.to_float(), 1e25, 1e18, "10^25 float value")

	# INT64_MIN negation promotes safely instead of wrapping
	var min_neg := MathValue.neg(MathValue.from_int(MathValue.INT64_MIN))
	_assert_eq(min_neg.kind, MathValue.Kind.FLOAT, "-INT64_MIN promotes to FLOAT")


func _test_math_value_predicates() -> void:
	# Primes
	for p in [2, 3, 5, 7, 11, 97, 7919, 1000003, 1000000007, 2305843009213693951]:
		_assert_true(MathValue.from_int(p).is_prime(), "%d should be prime" % p)
	for np in [-7, -2, 0, 1, 4, 9, 15, 561, 1729, 341550071728321]:
		_assert_true(not MathValue.from_int(np).is_prime(), "%d should not be prime" % np)
	_assert_true(not MathValue.from_rational(3, 2).is_prime(), "rational is not prime")
	_assert_true(not MathValue.from_float(5.0).is_prime(), "float is not prime")

	# Even
	_assert_true(MathValue.from_int(0).is_even(), "0 is even")
	_assert_true(MathValue.from_int(-42).is_even(), "-42 is even")
	_assert_true(not MathValue.from_int(7).is_even(), "7 is odd")
	_assert_true(not MathValue.from_rational(4, 3).is_even(), "rational not even")

	# Perfect squares (including beyond 2^53 float precision!)
	for sq in [0, 1, 4, 9, 144, 100000000, 9223372030926249001]: # 3037000499^2
		_assert_true(MathValue.from_int(sq).is_perfect_square(), "%d is perfect square" % sq)
	for nsq in [-4, 2, 3, 5, 143, 145, 9223372030926249002]:
		_assert_true(not MathValue.from_int(nsq).is_perfect_square(), "%d is not perfect square" % nsq)


func _test_math_value_formatting_and_serialization() -> void:
	_assert_eq(MathValue.from_int(42).canonical_key(), "42", "canonical_key INT")
	_assert_eq(MathValue.from_rational(6, 8).canonical_key(), "3/4", "canonical_key RATIONAL")
	_assert_eq(MathValue.from_float(sqrt(2.0)).canonical_key(), "~1.4142", "canonical_key FLOAT sqrt(2)")
	_assert_eq(MathValue.from_error(MathValue.ErrorCode.DIV_ZERO).canonical_key(), "ERR:DIV0", "canonical_key DIV0")
	_assert_eq(MathValue.from_error(MathValue.ErrorCode.DOMAIN).canonical_key(), "ERR:DOMAIN", "canonical_key DOMAIN")
	_assert_eq(MathValue.from_error(MathValue.ErrorCode.OVERFLOW).canonical_key(), "ERR:OVF", "canonical_key OVF")
	_assert_eq(MathValue.from_error(MathValue.ErrorCode.NAN_VAL).canonical_key(), "ERR:NAN", "canonical_key NAN")

	_assert_true(MathValue.from_int(123456789).display_short(6).length() <= 6, "display_short respects max_chars")
	_assert_eq(MathValue.from_rational(3, 4).display_short(6), "3/4", "display_short rational fits")
	_assert_eq(MathValue.from_rational(3, 4).display_full(), "3/4", "display_full rational")

	# Dict & wire tuple roundtrips
	var orig := MathValue.from_rational(-7, 12, 5)
	var rt_dict := MathValue.from_dict(orig.to_dict())
	_assert_true(orig.equals(rt_dict) and rt_dict.complexity == 5, "dict roundtrip preserves value & complexity")

	var rt_wire := MathValue.from_wire_tuple(orig.kind, orig.num, orig.den, orig.fval, orig.error_code, orig.complexity)
	_assert_true(orig.equals(rt_wire) and rt_wire.complexity == 5, "wire tuple roundtrip preserves value & complexity")

	# parse_literal
	_assert_eq(MathValue.parse_literal("42").canonical_key(), "42", "parse_literal int")
	_assert_eq(MathValue.parse_literal(" -6 / 8 ").canonical_key(), "-3/4", "parse_literal rational")
	_assert_eq(MathValue.parse_literal("~1.4142").canonical_key(), "~1.4142", "parse_literal ~float")
	_assert_eq(MathValue.parse_literal("ERR:DIV0").error_code, MathValue.ErrorCode.DIV_ZERO, "parse_literal ERR:DIV0")
	_assert_true(MathValue.parse_literal("not_a_number").is_error(), "parse_literal invalid -> error")

	# equals & compare_to
	_assert_true(MathValue.from_rational(1, 2).equals(MathValue.from_float(0.5)), "1/2 equals 0.5")
	_assert_eq(MathValue.from_rational(2, 3).compare_to(MathValue.from_rational(3, 4)), -1, "2/3 < 3/4")
	_assert_eq(MathValue.from_int(1).compare_to(MathValue.from_rational(3, 4)), 1, "1 > 3/4")


func _test_math_value_operations() -> void:
	var half := MathValue.from_rational(1, 2, 1)
	var third := MathValue.from_rational(1, 3, 2)

	var s := MathValue.add(half, third)
	_assert_eq(s.canonical_key(), "5/6", "1/2 + 1/3 = 5/6")
	_assert_eq(s.complexity, 3, "add complexity = max(1, 2) + 1")

	var d := MathValue.sub(half, third)
	_assert_eq(d.canonical_key(), "1/6", "1/2 - 1/3 = 1/6")

	var p := MathValue.mul(MathValue.from_rational(3, 4), MathValue.from_rational(8, 9))
	_assert_eq(p.canonical_key(), "2/3", "3/4 * 8/9 = 2/3")

	var q := MathValue.div(MathValue.from_int(3), MathValue.from_int(6))
	_assert_eq(q.canonical_key(), "1/2", "3 / 6 = 1/2 exact rational")

	# Euclidean divmod & mod
	var dm1: Array[MathValue] = MathValue.divmod(MathValue.from_int(17), MathValue.from_int(5))
	_assert_eq(dm1[0].num, 3, "divmod(17, 5).q = 3")
	_assert_eq(dm1[1].num, 2, "divmod(17, 5).r = 2")

	var dm2: Array[MathValue] = MathValue.divmod(MathValue.from_int(-7), MathValue.from_int(3))
	_assert_eq(dm2[0].num, -3, "divmod(-7, 3).q = -3")
	_assert_eq(dm2[1].num, 2, "divmod(-7, 3).r = 2")
	_assert_eq(MathValue.mod(MathValue.from_int(-7), MathValue.from_int(3)).num, 2, "mod(-7, 3) = 2")

	# Power exact rational & negative exp
	var pw1 := MathValue.power(MathValue.from_rational(2, 3), MathValue.from_int(-2))
	_assert_eq(pw1.canonical_key(), "9/4", "(2/3)^-2 = 9/4")

	var pw_dom := MathValue.power(MathValue.from_int(-4), MathValue.from_rational(1, 2))
	_assert_eq(pw_dom.error_code, MathValue.ErrorCode.DOMAIN, "(-4)^(1/2) -> DOMAIN")

	var pw_div0 := MathValue.power(MathValue.from_int(0), MathValue.from_int(-1))
	_assert_eq(pw_div0.error_code, MathValue.ErrorCode.DIV_ZERO, "0^-1 -> DIV_ZERO")

	# Sqrt exact int & rational & domain error
	var sq_i := MathValue.sqrt_val(MathValue.from_int(144))
	_assert_true(sq_i.is_int() and sq_i.num == 12, "sqrt(144) exact INT 12")
	var sq_r := MathValue.sqrt_val(MathValue.from_rational(9, 16))
	_assert_eq(sq_r.canonical_key(), "3/4", "sqrt(9/16) exact RATIONAL 3/4")
	var sq_f := MathValue.sqrt_val(MathValue.from_int(2))
	_assert_eq(sq_f.kind, MathValue.Kind.FLOAT, "sqrt(2) -> FLOAT")
	var sq_neg := MathValue.sqrt_val(MathValue.from_int(-1))
	_assert_eq(sq_neg.error_code, MathValue.ErrorCode.DOMAIN, "sqrt(-1) -> DOMAIN")

	# Floor / Ceil / Round
	_assert_eq(MathValue.floor_val(MathValue.from_rational(-7, 4)).num, -2, "floor(-7/4) = -2")
	_assert_eq(MathValue.ceil_val(MathValue.from_rational(5, 4)).num, 2, "ceil(5/4) = 2")
	_assert_eq(MathValue.round_val(MathValue.from_rational(5, 2)).num, 3, "round(5/2) = 3")
	_assert_eq(MathValue.round_val(MathValue.from_rational(-5, 2)).num, -3, "round(-5/2) = -3")

	# GCD / LCM / Transcendentals / Min / Max
	_assert_eq(MathValue.gcd_val(MathValue.from_int(48), MathValue.from_int(18)).num, 6, "gcd(48, 18) = 6")
	_assert_eq(MathValue.lcm_val(MathValue.from_int(12), MathValue.from_int(18)).num, 36, "lcm(12, 18) = 36")
	_assert_eq(MathValue.gcd_val(MathValue.from_rational(1, 2), MathValue.from_int(4)).error_code, MathValue.ErrorCode.DOMAIN, "gcd non-int -> DOMAIN")
	_assert_approx(MathValue.log10_val(MathValue.from_int(1000)).to_float(), 3.0, 1e-9, "log10(1000) = 3")
	_assert_eq(MathValue.log10_val(MathValue.from_int(0)).error_code, MathValue.ErrorCode.DOMAIN, "log10(0) -> DOMAIN")
	_assert_approx(MathValue.ln_val(MathValue.from_float(exp(1.0))).to_float(), 1.0, 1e-9, "ln(e) = 1")
	_assert_approx(MathValue.exp_val(MathValue.from_int(0)).to_float(), 1.0, 1e-9, "exp(0) = 1")
	_assert_approx(MathValue.sin_val(MathValue.from_float(PI * 0.5)).to_float(), 1.0, 1e-9, "sin(pi/2) = 1")
	_assert_approx(MathValue.cos_val(MathValue.from_int(0)).to_float(), 1.0, 1e-9, "cos(0) = 1")
	_assert_eq(MathValue.min_val(half, third).canonical_key(), "1/3", "min(1/2, 1/3) = 1/3")
	_assert_eq(MathValue.max_val(half, third).canonical_key(), "1/2", "max(1/2, 1/3) = 1/2")


func _test_formula_recipe() -> void:
	var rec := FormulaRecipe.create(&"linear", "Linear", "2*a + 3", "Doubles and adds 3", 1)
	_assert_eq(rec.id, &"linear", "FormulaRecipe id")
	_assert_eq(rec.expression, "2*a + 3", "FormulaRecipe expression")
	_assert_eq(rec.required_tier, 1, "FormulaRecipe tier")


func _test_formula_lexer() -> void:
	var ok := FormulaLexer.tokenize("a + 3.14 * (b <= 10)")
	_assert_true(ok.is_valid, "valid expression tokenizes")
	_assert_eq(ok.tokens[0].column, 0, "token 0 column")
	_assert_eq(ok.tokens[2].text, "3.14", "decimal token text")
	_assert_eq(ok.tokens[2].column, 4, "decimal token column")
	_assert_eq(ok.tokens[6].type, FormulaLexer.TokenType.LTE, "<= token type")
	_assert_eq(ok.tokens[6].column, 14, "<= token column")

	var bad_char := FormulaLexer.tokenize("a + @b")
	_assert_true(not bad_char.is_valid, "invalid char fails lex")
	_assert_eq(bad_char.error_column, 4, "invalid char exact column 4")

	var bad_eq := FormulaLexer.tokenize("a = 2")
	_assert_true(not bad_eq.is_valid, "single '=' fails lex")
	_assert_eq(bad_eq.error_column, 2, "single '=' exact column 2")

	var bad_bang := FormulaLexer.tokenize("a ! 2")
	_assert_true(not bad_bang.is_valid, "single '!' fails lex")
	_assert_eq(bad_bang.error_column, 2, "single '!' exact column 2")

	var bad_dot := FormulaLexer.tokenize("1.2.3 + a")
	_assert_true(not bad_dot.is_valid, "double decimal fails lex")
	_assert_eq(bad_dot.error_column, 3, "double decimal exact column 3")


func _eval(expr: String, inputs: Array[MathValue] = []) -> MathValue:
	var prog := FormulaCompiler.compile(expr)
	if not prog.is_valid:
		_failed += 1
		printerr("[FAIL] Failed to compile '%s': %s (col %d)" % [expr, prog.error_message, prog.error_column])
		return MathValue.from_error(MathValue.ErrorCode.NAN_VAL)
	return FormulaVM.evaluate(prog, inputs)


func _test_formula_precedence_and_unary() -> void:
	_assert_eq(_eval("2 + 3 * 4").num, 14, "2 + 3 * 4 == 14")
	_assert_eq(_eval("(2 + 3) * 4").num, 20, "(2 + 3) * 4 == 20")
	_assert_eq(_eval("2 ^ 3 ^ 2").num, 512, "2 ^ 3 ^ 2 is right-associative (2^9 = 512)")
	_assert_eq(_eval("-2 ^ 2").num, -4, "-2 ^ 2 == -(2^2) == -4")
	_assert_eq(_eval("(-2) ^ 2").num, 4, "(-2) ^ 2 == 4")
	_assert_eq(_eval("2 ^ -3").canonical_key(), "1/8", "2 ^ -3 == 1/8")
	_assert_eq(_eval("--5").num, 5, "--5 == 5")
	_assert_eq(_eval("+7").num, 7, "+7 == 7")
	_assert_eq(_eval("2 * -3 + 10").num, 4, "2 * -3 + 10 == 4")
	_assert_eq(_eval("10 - 3 - 2").num, 5, "subtraction is left-associative")
	_assert_eq(_eval("24 / 6 / 2").num, 2, "division is left-associative")
	_assert_eq(_eval("2 + 3 == 5").num, 1, "comparison lower precedence than +")
	_assert_eq(_eval("2 + 3 != 6").num, 1, "!= comparison")
	_assert_eq(_eval("3 < 4").num, 1, "< comparison")
	_assert_eq(_eval("4 <= 4").num, 1, "<= comparison")
	_assert_eq(_eval("5 > 4").num, 1, "> comparison")
	_assert_eq(_eval("5 >= 6").num, 0, ">= false")


func _test_formula_variables_and_masks() -> void:
	var prog := FormulaCompiler.compile("a * 2 + c")
	_assert_true(prog.is_valid, "a * 2 + c valid")
	_assert_eq(prog.used_vars_mask, 0b0101, "used_vars_mask for a and c is 0b0101")
	_assert_eq(prog.get_used_var_indices(), [0, 2] as Array[int], "get_used_var_indices returns [0, 2]")

	# Unused port b (index 1) is null — must still evaluate cleanly!
	var inputs: Array[MathValue] = [MathValue.from_int(5, 2), null, MathValue.from_int(7, 4), null]
	var res := FormulaVM.evaluate(prog, inputs)
	_assert_eq(res.num, 17, "a*2 + c with null b evaluates to 17")
	_assert_eq(res.complexity, 4 + prog.complexity, "output complexity = max_used_input_comp + program.complexity")

	# max_vars enforcement
	var restricted := FormulaCompiler.compile("a + c", 2)
	_assert_true(not restricted.is_valid, "max_vars=2 rejects variable c")
	_assert_eq(restricted.error_column, 4, "variable c rejection reports exact column 4")

	# All 4 vars
	var all4 := FormulaCompiler.compile("a + b + c + d", 4)
	_assert_eq(all4.used_vars_mask, 0b1111, "all 4 vars mask 0b1111")
	var r4 := FormulaVM.evaluate(all4, [
		MathValue.from_int(1),
		MathValue.from_int(2),
		MathValue.from_int(3),
		MathValue.from_int(4),
	])
	_assert_eq(r4.num, 10, "a+b+c+d == 10")


func _test_formula_functions_and_short_circuit_if() -> void:
	_assert_eq(_eval("abs(-9)").num, 9, "abs(-9)")
	_assert_eq(_eval("floor(7/2)").num, 3, "floor(7/2)")
	_assert_eq(_eval("ceil(7/2)").num, 4, "ceil(7/2)")
	_assert_eq(_eval("round(7/2)").num, 4, "round(7/2)")
	_assert_eq(_eval("min(9, 4)").num, 4, "min(9, 4)")
	_assert_eq(_eval("max(9, 4)").num, 9, "max(9, 4)")
	_assert_eq(_eval("sqrt(81)").num, 9, "sqrt(81)")
	_assert_eq(_eval("gcd(54, 24)").num, 6, "gcd(54, 24)")
	_assert_eq(_eval("lcm(4, 6)").num, 12, "lcm(4, 6)")
	_assert_eq(_eval("pow(3, 4)").num, 81, "pow(3, 4)")
	_assert_approx(_eval("log(100)").to_float(), 2.0, 1e-9, "log(100)")
	_assert_approx(_eval("ln(e)").to_float(), 1.0, 1e-9, "ln(e)")
	_assert_approx(_eval("exp(1)").to_float(), exp(1.0), 1e-9, "exp(1)")
	_assert_approx(_eval("sin(pi / 2)").to_float(), 1.0, 1e-9, "sin(pi/2)")
	_assert_approx(_eval("cos(pi)").to_float(), -1.0, 1e-9, "cos(pi)")

	# Short-circuit if() prevents DIV_ZERO and DOMAIN errors in untaken branches!
	var safe_div := FormulaCompiler.compile("if(b != 0, a / b, 0)")
	_assert_true(safe_div.is_valid, "if(b != 0, a / b, 0) compiles")
	var res_zero := FormulaVM.evaluate(safe_div, [MathValue.from_int(10), MathValue.from_int(0)])
	_assert_true(not res_zero.is_error() and res_zero.num == 0, "short-circuit if avoids div-by-0")
	var res_ok := FormulaVM.evaluate(safe_div, [MathValue.from_int(10), MathValue.from_int(4)])
	_assert_eq(res_ok.canonical_key(), "5/2", "short-circuit if takes true branch 10/4 = 5/2")

	var safe_sqrt := FormulaCompiler.compile("if(a >= 0, sqrt(a), -1)")
	var res_neg := FormulaVM.evaluate(safe_sqrt, [MathValue.from_int(-9)])
	_assert_true(not res_neg.is_error() and res_neg.num == -1, "short-circuit if avoids sqrt domain error")

	# Condition error propagates out of if()
	var err_cond := _eval("if(1 / 0, 5, 6)")
	_assert_true(err_cond.is_error() and err_cond.error_code == MathValue.ErrorCode.DIV_ZERO, "if() condition error propagates")


func _test_formula_complexity_and_tech_gating() -> void:
	# Complexity score verification:
	# 2 * a + 3 -> * (2) + + (1) = 3
	var p1 := FormulaCompiler.compile("2 * a + 3")
	_assert_eq(p1.complexity, 3, "complexity(2*a + 3) == 3")

	# sqrt(a^2 + b^2) -> sqrt(4) + ^(4) + +(1) + ^(4) = 13
	var p2 := FormulaCompiler.compile("sqrt(a^2 + b^2)")
	_assert_eq(p2.complexity, 13, "complexity(sqrt(a^2 + b^2)) == 13")

	# Nesting > 3 adds +1 per level above 3:
	# ((((a)))) has depth 4 -> +1; (((((a))))) has depth 4 (+1) and depth 5 (+1) -> +2
	var p_nest4 := FormulaCompiler.compile("((((a))))")
	_assert_eq(p_nest4.complexity, 1, "nesting depth 4 adds +1 complexity")
	var p_nest5 := FormulaCompiler.compile("(((((a)))))")
	_assert_eq(p_nest5.complexity, 2, "nesting depth 5 adds +2 complexity")

	# Max complexity enforcement (e.g., Tier 1 cap = 6)
	var too_complex := FormulaCompiler.compile("sqrt(a^2 + b^2)", 4, 6)
	_assert_true(not too_complex.is_valid, "complexity 13 rejected under cap 6")

	# Tech gating via allowed_ops
	var t1_ops: Array[StringName] = [&"+", &"*"]
	var allowed_ok := FormulaCompiler.compile("2 * a + b", 2, 6, t1_ops)
	_assert_true(allowed_ok.is_valid, "2*a + b allowed with [+, *]")

	var blocked_sub := FormulaCompiler.compile("a - b", 2, 6, t1_ops)
	_assert_true(not blocked_sub.is_valid, "a - b blocked when '-' locked")
	_assert_eq(blocked_sub.error_column, 2, "locked '-' error column 2")

	var blocked_fn := FormulaCompiler.compile("sqrt(a)", 2, 10, t1_ops)
	_assert_true(not blocked_fn.is_valid, "sqrt(a) blocked when 'sqrt' locked")
	_assert_eq(blocked_fn.error_column, 0, "locked 'sqrt' error column 0")

	var blocked_pi := FormulaCompiler.compile("pi * a", 2, 10, t1_ops)
	_assert_true(not blocked_pi.is_valid, "pi blocked when 'pi' locked")
	_assert_eq(blocked_pi.error_column, 0, "locked 'pi' error column 0")


func _test_formula_runtime_errors_and_vm_safety() -> void:
	_assert_eq(_eval("a / 0", [MathValue.from_int(5)]).error_code, MathValue.ErrorCode.DIV_ZERO, "a / 0 -> DIV_ZERO")
	_assert_eq(_eval("a % 0", [MathValue.from_int(5)]).error_code, MathValue.ErrorCode.DIV_ZERO, "a % 0 -> DIV_ZERO")
	_assert_eq(_eval("sqrt(-4)").error_code, MathValue.ErrorCode.DOMAIN, "sqrt(-4) -> DOMAIN")
	_assert_eq(_eval("log(-1)").error_code, MathValue.ErrorCode.DOMAIN, "log(-1) -> DOMAIN")
	_assert_eq(_eval("ln(0)").error_code, MathValue.ErrorCode.DOMAIN, "ln(0) -> DOMAIN")
	_assert_eq(_eval("(-2) ^ 0.5").error_code, MathValue.ErrorCode.DOMAIN, "(-2)^0.5 -> DOMAIN")

	# Invalid program & syntax errors
	var empty_p := FormulaCompiler.compile("   ")
	_assert_true(not empty_p.is_valid, "empty expression invalid")
	_assert_true(FormulaVM.evaluate(empty_p, []).is_error(), "VM returns ERROR for invalid program")
	_assert_true(FormulaVM.evaluate(null, []).is_error(), "VM returns ERROR for null program")

	var unclosed := FormulaCompiler.compile("(a + b")
	_assert_true(not unclosed.is_valid, "unclosed paren fails compile")

	var bad_arity := FormulaCompiler.compile("min(a, b, 3)")
	_assert_true(not bad_arity.is_valid, "wrong arg count fails compile")

	var trailing := FormulaCompiler.compile("a b")
	_assert_true(not trailing.is_valid, "trailing token fails compile")
	_assert_eq(trailing.error_column, 2, "trailing token column 2")

	# Manually crafted underflowing bytecode must safely return ERROR (no crash)
	var corrupt := FormulaProgram.new()
	corrupt.is_valid = true
	corrupt.emit(FormulaProgram.Op.ADD)
	_assert_true(FormulaVM.evaluate(corrupt, []).is_error(), "VM enforces stack bounds on corrupt bytecode")


func _test_preset_recipes() -> void:
	var a := MathValue.from_int(3)
	var b := MathValue.from_int(4)
	_assert_eq(_eval("2*a + 3", [a]).num, 9, "recipe: Linear")
	_assert_eq(_eval("sqrt(a^2 + b^2)", [a, b]).num, 5, "recipe: Pythagorean 3-4-5 exact INT")
	_assert_eq(_eval("(a + b) / 2", [a, b]).canonical_key(), "7/2", "recipe: Average exact rational")
	_assert_eq(_eval("a^2 - b^2", [a, b]).num, -7, "recipe: Difference of Squares")
	_assert_eq(_eval("a^2 + 2*a + 1", [a]).num, 16, "recipe: Quadratic")
	_assert_eq(_eval("2*a*b / (a + b)", [a, b]).canonical_key(), "24/7", "recipe: Harmonic exact rational")
	_assert_eq(_eval("if(a > 0, a, 0)", [MathValue.from_int(-5)]).num, 0, "recipe: Clamp Positive")
	_assert_eq(_eval("(a * 7 + b) % 13", [a, b]).num, 12, "recipe: Modular Hash")
	_assert_approx(_eval("(1 + sqrt(5)) / 2").to_float(), 1.6180339887, 1e-6, "recipe: Golden Ratio")
	_assert_approx(_eval("pi * a^2", [a]).to_float(), PI * 9.0, 1e-6, "recipe: Area of Circle")
