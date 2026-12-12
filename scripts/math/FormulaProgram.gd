class_name FormulaProgram
extends RefCounted

enum Op {
	PUSH_CONST = 0,
	LOAD_VAR = 1,
	ADD = 2,
	SUB = 3,
	MUL = 4,
	DIV = 5,
	MOD = 6,
	POW = 7,
	NEG = 8,
	CMP_EQ = 9,
	CMP_NEQ = 10,
	CMP_LT = 11,
	CMP_LTE = 12,
	CMP_GT = 13,
	CMP_GTE = 14,
	FN_ABS = 15,
	FN_FLOOR = 16,
	FN_CEIL = 17,
	FN_ROUND = 18,
	FN_SQRT = 19,
	FN_MIN = 20,
	FN_MAX = 21,
	FN_GCD = 22,
	FN_LCM = 23,
	FN_POW = 24,
	FN_LOG10 = 25,
	FN_LN = 26,
	FN_EXP = 27,
	FN_SIN = 28,
	FN_COS = 29,
	JUMP_IF_FALSE_OR_ERR = 30,
	JUMP = 31,
}

var source: String = ""
var opcodes: PackedInt32Array = PackedInt32Array()
var operands: PackedInt32Array = PackedInt32Array()
var constants: Array[MathValue] = []
var used_vars_mask: int = 0
var complexity: int = 0
var used_ops: Array[StringName] = []
var is_valid: bool = false
var error_message: String = ""
var error_column: int = -1


func get_used_var_indices() -> Array[int]:
	var result: Array[int] = []
	for i in range(4):
		if (used_vars_mask & (1 << i)) != 0:
			result.append(i)
	return result


func emit(op: int, operand: int = 0) -> int:
	var idx: int = opcodes.size()
	opcodes.append(op)
	operands.append(operand)
	return idx


func patch_operand(instr_idx: int, operand: int) -> void:
	if instr_idx >= 0 and instr_idx < operands.size():
		operands[instr_idx] = operand


func add_constant(val: MathValue) -> int:
	var idx: int = constants.size()
	constants.append(val)
	return idx


func record_op(op_name: StringName) -> void:
	if not used_ops.has(op_name):
		used_ops.append(op_name)
