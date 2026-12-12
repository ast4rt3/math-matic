class_name FormulaVM
extends RefCounted

const MAX_STACK_DEPTH: int = 256


static func evaluate(program: FormulaProgram, inputs: Array[MathValue]) -> MathValue:
	if program == null or not program.is_valid or program.opcodes.is_empty():
		return MathValue.from_error(MathValue.ErrorCode.NAN_VAL)

	var max_input_comp: int = 0
	for i in range(4):
		if (program.used_vars_mask & (1 << i)) != 0:
			if i >= inputs.size() or inputs[i] == null:
				return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, program.complexity)
			if inputs[i].complexity > max_input_comp:
				max_input_comp = inputs[i].complexity

	var out_complexity: int = max_input_comp + program.complexity
	var opcodes: PackedInt32Array = program.opcodes
	var operands: PackedInt32Array = program.operands
	var constants: Array[MathValue] = program.constants
	var op_count: int = opcodes.size()

	var stack: Array[MathValue] = []
	var pc: int = 0
	var steps: int = 0
	var max_steps: int = op_count * 2 + 16

	while pc < op_count:
		steps += 1
		if steps > max_steps or stack.size() > MAX_STACK_DEPTH:
			return MathValue.from_error(MathValue.ErrorCode.OVERFLOW, out_complexity)

		var op: int = opcodes[pc]
		var operand: int = operands[pc]
		pc += 1

		match op:
			FormulaProgram.Op.PUSH_CONST:
				if operand < 0 or operand >= constants.size():
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(constants[operand])

			FormulaProgram.Op.LOAD_VAR:
				if operand < 0 or operand >= inputs.size() or inputs[operand] == null:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(inputs[operand])

			FormulaProgram.Op.ADD:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.add(a, b))

			FormulaProgram.Op.SUB:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.sub(a, b))

			FormulaProgram.Op.MUL:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.mul(a, b))

			FormulaProgram.Op.DIV:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.div(a, b))

			FormulaProgram.Op.MOD:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.mod(a, b))

			FormulaProgram.Op.POW, FormulaProgram.Op.FN_POW:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.power(a, b))

			FormulaProgram.Op.NEG:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.neg(a))

			FormulaProgram.Op.CMP_EQ:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(1 if a.equals(b) else 0))

			FormulaProgram.Op.CMP_NEQ:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(0 if a.equals(b) else 1))

			FormulaProgram.Op.CMP_LT:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(1 if (not a.equals(b) and a.compare_to(b) < 0) else 0))

			FormulaProgram.Op.CMP_LTE:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(1 if (a.equals(b) or a.compare_to(b) < 0) else 0))

			FormulaProgram.Op.CMP_GT:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(1 if (not a.equals(b) and a.compare_to(b) > 0) else 0))

			FormulaProgram.Op.CMP_GTE:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				if a.is_error():
					stack.append(MathValue.from_error(a.error_code))
				elif b.is_error():
					stack.append(MathValue.from_error(b.error_code))
				else:
					stack.append(MathValue.from_int(1 if (a.equals(b) or a.compare_to(b) > 0) else 0))

			FormulaProgram.Op.FN_ABS:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.abs_val(stack.pop_back()))

			FormulaProgram.Op.FN_FLOOR:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.floor_val(stack.pop_back()))

			FormulaProgram.Op.FN_CEIL:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.ceil_val(stack.pop_back()))

			FormulaProgram.Op.FN_ROUND:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.round_val(stack.pop_back()))

			FormulaProgram.Op.FN_SQRT:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.sqrt_val(stack.pop_back()))

			FormulaProgram.Op.FN_MIN:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.min_val(a, b))

			FormulaProgram.Op.FN_MAX:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.max_val(a, b))

			FormulaProgram.Op.FN_GCD:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.gcd_val(a, b))

			FormulaProgram.Op.FN_LCM:
				if stack.size() < 2:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var b: MathValue = stack.pop_back()
				var a: MathValue = stack.pop_back()
				stack.append(MathValue.lcm_val(a, b))

			FormulaProgram.Op.FN_LOG10:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.log10_val(stack.pop_back()))

			FormulaProgram.Op.FN_LN:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.ln_val(stack.pop_back()))

			FormulaProgram.Op.FN_EXP:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.exp_val(stack.pop_back()))

			FormulaProgram.Op.FN_SIN:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.sin_val(stack.pop_back()))

			FormulaProgram.Op.FN_COS:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				stack.append(MathValue.cos_val(stack.pop_back()))

			FormulaProgram.Op.JUMP_IF_FALSE_OR_ERR:
				if stack.size() < 1:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				var cond: MathValue = stack.pop_back()
				if cond.is_error():
					return MathValue.from_error(cond.error_code, out_complexity)
				if cond.is_zero():
					if operand < 0 or operand > op_count:
						return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
					pc = operand

			FormulaProgram.Op.JUMP:
				if operand < 0 or operand > op_count:
					return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)
				pc = operand

			_:
				return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)

	if stack.size() != 1:
		return MathValue.from_error(MathValue.ErrorCode.NAN_VAL, out_complexity)

	var final_val: MathValue = stack[0].duplicate_val()
	final_val.complexity = out_complexity
	return final_val
