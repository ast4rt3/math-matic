class_name FormulaCompiler
extends RefCounted

const VAR_MAP: Dictionary = {
	"a": 0,
	"b": 1,
	"c": 2,
	"d": 3,
}

# Function specs: name -> { "arity": int, "op": FormulaProgram.Op, "cost": int }
const FUNC_SPECS: Dictionary = {
	"abs": { "arity": 1, "op": FormulaProgram.Op.FN_ABS, "cost": 4 },
	"floor": { "arity": 1, "op": FormulaProgram.Op.FN_FLOOR, "cost": 4 },
	"ceil": { "arity": 1, "op": FormulaProgram.Op.FN_CEIL, "cost": 4 },
	"round": { "arity": 1, "op": FormulaProgram.Op.FN_ROUND, "cost": 4 },
	"sqrt": { "arity": 1, "op": FormulaProgram.Op.FN_SQRT, "cost": 4 },
	"min": { "arity": 2, "op": FormulaProgram.Op.FN_MIN, "cost": 4 },
	"max": { "arity": 2, "op": FormulaProgram.Op.FN_MAX, "cost": 4 },
	"gcd": { "arity": 2, "op": FormulaProgram.Op.FN_GCD, "cost": 4 },
	"lcm": { "arity": 2, "op": FormulaProgram.Op.FN_LCM, "cost": 4 },
	"pow": { "arity": 2, "op": FormulaProgram.Op.FN_POW, "cost": 6 },
	"log": { "arity": 1, "op": FormulaProgram.Op.FN_LOG10, "cost": 6 },
	"ln": { "arity": 1, "op": FormulaProgram.Op.FN_LN, "cost": 6 },
	"exp": { "arity": 1, "op": FormulaProgram.Op.FN_EXP, "cost": 6 },
	"sin": { "arity": 1, "op": FormulaProgram.Op.FN_SIN, "cost": 6 },
	"cos": { "arity": 1, "op": FormulaProgram.Op.FN_COS, "cost": 6 },
}


class _ParserState extends RefCounted:
	var tokens: Array[FormulaLexer.Token] = []
	var pos: int = 0
	var program: FormulaProgram = null
	var max_vars: int = 4
	var allowed_lookup: Dictionary = {}
	var enforce_allowed: bool = false
	var nesting_depth: int = 0
	var failed: bool = false

	func peek(offset: int = 0) -> FormulaLexer.Token:
		var idx: int = pos + offset
		if idx < 0:
			idx = 0
		if idx >= tokens.size():
			return tokens[tokens.size() - 1]
		return tokens[idx]

	func advance() -> FormulaLexer.Token:
		var tok: FormulaLexer.Token = peek()
		if pos < tokens.size() - 1:
			pos += 1
		return tok

	func fail(msg: String, col: int) -> void:
		if failed:
			return
		failed = true
		program.is_valid = false
		program.error_message = msg
		program.error_column = col

	func use_op(op_name: StringName, cost: int, col: int) -> bool:
		if enforce_allowed and not allowed_lookup.has(op_name):
			fail("Operator or function '%s' is not unlocked" % String(op_name), col)
			return false
		program.record_op(op_name)
		program.complexity += cost
		return true

	func push_nesting() -> void:
		nesting_depth += 1
		if nesting_depth > 3:
			program.complexity += 1

	func pop_nesting() -> void:
		nesting_depth = maxi(0, nesting_depth - 1)

	func parse_comparison() -> void:
		parse_additive()
		if failed:
			return
		while not failed:
			var t: FormulaLexer.Token = peek()
			var op_code: int = -1
			var op_name: StringName = &""
			match t.type:
				FormulaLexer.TokenType.EQ:
					op_code = FormulaProgram.Op.CMP_EQ
					op_name = &"=="
				FormulaLexer.TokenType.NEQ:
					op_code = FormulaProgram.Op.CMP_NEQ
					op_name = &"!="
				FormulaLexer.TokenType.LT:
					op_code = FormulaProgram.Op.CMP_LT
					op_name = &"<"
				FormulaLexer.TokenType.LTE:
					op_code = FormulaProgram.Op.CMP_LTE
					op_name = &"<="
				FormulaLexer.TokenType.GT:
					op_code = FormulaProgram.Op.CMP_GT
					op_name = &">"
				FormulaLexer.TokenType.GTE:
					op_code = FormulaProgram.Op.CMP_GTE
					op_name = &">="
				_:
					break
			advance()
			if not use_op(op_name, 2, t.column):
				return
			parse_additive()
			if failed:
				return
			program.emit(op_code)

	func parse_additive() -> void:
		parse_multiplicative()
		if failed:
			return
		while not failed:
			var t: FormulaLexer.Token = peek()
			if t.type == FormulaLexer.TokenType.PLUS:
				advance()
				if not use_op(&"+", 1, t.column):
					return
				parse_multiplicative()
				if failed:
					return
				program.emit(FormulaProgram.Op.ADD)
			elif t.type == FormulaLexer.TokenType.MINUS:
				advance()
				if not use_op(&"-", 1, t.column):
					return
				parse_multiplicative()
				if failed:
					return
				program.emit(FormulaProgram.Op.SUB)
			else:
				break

	func parse_multiplicative() -> void:
		parse_unary()
		if failed:
			return
		while not failed:
			var t: FormulaLexer.Token = peek()
			if t.type == FormulaLexer.TokenType.STAR:
				advance()
				if not use_op(&"*", 2, t.column):
					return
				parse_unary()
				if failed:
					return
				program.emit(FormulaProgram.Op.MUL)
			elif t.type == FormulaLexer.TokenType.SLASH:
				advance()
				if not use_op(&"/", 2, t.column):
					return
				parse_unary()
				if failed:
					return
				program.emit(FormulaProgram.Op.DIV)
			elif t.type == FormulaLexer.TokenType.PERCENT:
				advance()
				if not use_op(&"%", 2, t.column):
					return
				parse_unary()
				if failed:
					return
				program.emit(FormulaProgram.Op.MOD)
			else:
				break

	func parse_unary() -> void:
		var t: FormulaLexer.Token = peek()
		if t.type == FormulaLexer.TokenType.MINUS:
			advance()
			if not use_op(&"-", 1, t.column):
				return
			parse_unary()
			if failed:
				return
			program.emit(FormulaProgram.Op.NEG)
			return
		if t.type == FormulaLexer.TokenType.PLUS:
			advance()
			if not use_op(&"+", 1, t.column):
				return
			parse_unary()
			return
		parse_power()

	func parse_power() -> void:
		parse_primary()
		if failed:
			return
		var t: FormulaLexer.Token = peek()
		if t.type == FormulaLexer.TokenType.CARET:
			advance()
			if not use_op(&"^", 4, t.column):
				return
			# Right-associative: exponent allows unary ops and nested '^'
			parse_unary()
			if failed:
				return
			program.emit(FormulaProgram.Op.POW)

	func parse_primary() -> void:
		var t: FormulaLexer.Token = peek()
		match t.type:
			FormulaLexer.TokenType.NUMBER:
				advance()
				var mv: MathValue = MathValue.parse_literal(t.text)
				if mv.is_error():
					fail("Invalid number literal '%s'" % t.text, t.column)
					return
				var cidx: int = program.add_constant(mv)
				program.emit(FormulaProgram.Op.PUSH_CONST, cidx)

			FormulaLexer.TokenType.LPAREN:
				advance()
				push_nesting()
				parse_comparison()
				if failed:
					return
				var close_tok: FormulaLexer.Token = peek()
				if close_tok.type != FormulaLexer.TokenType.RPAREN:
					fail("Expected ')' to close '(' from column %d" % t.column, close_tok.column)
					return
				advance()
				pop_nesting()

			FormulaLexer.TokenType.IDENT:
				var lower_name: String = t.text.to_lower()
				if peek(1).type == FormulaLexer.TokenType.LPAREN:
					_parse_function_call(t, lower_name)
					return
				advance()
				if lower_name == "pi":
					if not use_op(&"pi", 0, t.column):
						return
					var pi_idx: int = program.add_constant(MathValue.from_float(PI))
					program.emit(FormulaProgram.Op.PUSH_CONST, pi_idx)
					return
				if lower_name == "e":
					if not use_op(&"e", 0, t.column):
						return
					var e_idx: int = program.add_constant(MathValue.from_float(exp(1.0)))
					program.emit(FormulaProgram.Op.PUSH_CONST, e_idx)
					return
				if VAR_MAP.has(lower_name):
					var var_idx: int = int(VAR_MAP[lower_name])
					if var_idx >= max_vars:
						fail("Variable '%s' exceeds available input ports (max %d)" % [lower_name, max_vars], t.column)
						return
					program.used_vars_mask |= (1 << var_idx)
					program.emit(FormulaProgram.Op.LOAD_VAR, var_idx)
					return
				fail("Unknown identifier '%s'" % t.text, t.column)

			FormulaLexer.TokenType.EOF:
				fail("Unexpected end of expression", t.column)

			_:
				fail("Unexpected token '%s'" % t.text, t.column)

	func _parse_function_call(name_tok: FormulaLexer.Token, lower_name: String) -> void:
		advance() # ident
		advance() # '('

		if lower_name == "if":
			if not use_op(&"if", 6, name_tok.column):
				return
			push_nesting()
			# arg 1: cond
			parse_comparison()
			if failed:
				return
			if not _expect_comma("if", 3, 1):
				return
			var jump_false_idx: int = program.emit(FormulaProgram.Op.JUMP_IF_FALSE_OR_ERR, 0)
			# arg 2: true branch
			parse_comparison()
			if failed:
				return
			if not _expect_comma("if", 3, 2):
				return
			var jump_end_idx: int = program.emit(FormulaProgram.Op.JUMP, 0)
			var else_pc: int = program.opcodes.size()
			program.patch_operand(jump_false_idx, else_pc)
			# arg 3: false branch
			parse_comparison()
			if failed:
				return
			var end_tok: FormulaLexer.Token = peek()
			if end_tok.type == FormulaLexer.TokenType.COMMA:
				fail("Function 'if' expects exactly 3 arguments", end_tok.column)
				return
			if end_tok.type != FormulaLexer.TokenType.RPAREN:
				fail("Expected ')' after 'if' arguments", end_tok.column)
				return
			advance()
			program.patch_operand(jump_end_idx, program.opcodes.size())
			pop_nesting()
			return

		if not FUNC_SPECS.has(lower_name):
			fail("Unknown function '%s'" % name_tok.text, name_tok.column)
			return

		var spec: Dictionary = FUNC_SPECS[lower_name]
		var arity: int = int(spec["arity"])
		var op_code: int = int(spec["op"])
		var cost: int = int(spec["cost"])

		if not use_op(StringName(lower_name), cost, name_tok.column):
			return

		push_nesting()
		if peek().type == FormulaLexer.TokenType.RPAREN:
			fail("Function '%s' expects %d argument(s), got 0" % [lower_name, arity], peek().column)
			return

		var arg_count: int = 0
		while true:
			parse_comparison()
			if failed:
				return
			arg_count += 1
			var next_t: FormulaLexer.Token = peek()
			if next_t.type == FormulaLexer.TokenType.COMMA:
				advance()
				if arg_count >= arity:
					fail("Function '%s' expects %d argument(s), got more" % [lower_name, arity], next_t.column)
					return
			elif next_t.type == FormulaLexer.TokenType.RPAREN:
				advance()
				break
			else:
				fail("Expected ',' or ')' in call to '%s'" % lower_name, next_t.column)
				return

		if arg_count != arity:
			fail("Function '%s' expects %d argument(s), got %d" % [lower_name, arity, arg_count], name_tok.column)
			return

		pop_nesting()
		program.emit(op_code)

	func _expect_comma(fn_name: String, expected: int, got_so_far: int) -> bool:
		var tok: FormulaLexer.Token = peek()
		if tok.type == FormulaLexer.TokenType.COMMA:
			advance()
			return true
		if tok.type == FormulaLexer.TokenType.RPAREN:
			fail("Function '%s' expects %d arguments, got %d" % [fn_name, expected, got_so_far], tok.column)
		else:
			fail("Expected ',' after argument %d of '%s'" % [got_so_far, fn_name], tok.column)
		return false


static func compile(
	expr: String,
	max_vars: int = 4,
	max_complexity: int = 30,
	allowed_ops: Array[StringName] = []
) -> FormulaProgram:
	var program := FormulaProgram.new()
	program.source = expr

	if expr.strip_edges().is_empty():
		program.is_valid = false
		program.error_message = "Formula expression cannot be empty"
		program.error_column = 0
		return program

	var lex_res: FormulaLexer.LexResult = FormulaLexer.tokenize(expr)
	if not lex_res.is_valid:
		program.is_valid = false
		program.error_message = lex_res.error_message
		program.error_column = lex_res.error_column
		return program

	var state := _ParserState.new()
	state.tokens = lex_res.tokens
	state.program = program
	state.max_vars = clampi(max_vars, 0, 4)
	state.enforce_allowed = not allowed_ops.is_empty()
	for op_name in allowed_ops:
		state.allowed_lookup[StringName(op_name)] = true

	state.parse_comparison()
	if state.failed:
		return program

	var trailing: FormulaLexer.Token = state.peek()
	if trailing.type != FormulaLexer.TokenType.EOF:
		state.fail("Unexpected trailing token '%s'" % trailing.text, trailing.column)
		return program

	if max_complexity > 0 and program.complexity > max_complexity:
		state.fail(
			"Formula complexity %d exceeds tier limit %d" % [program.complexity, max_complexity],
			0
		)
		return program

	program.is_valid = true
	return program
