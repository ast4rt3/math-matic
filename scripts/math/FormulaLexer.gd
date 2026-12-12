class_name FormulaLexer
extends RefCounted

enum TokenType {
	NUMBER = 0,
	IDENT = 1,
	PLUS = 2,
	MINUS = 3,
	STAR = 4,
	SLASH = 5,
	PERCENT = 6,
	CARET = 7,
	EQ = 8,
	NEQ = 9,
	LT = 10,
	LTE = 11,
	GT = 12,
	GTE = 13,
	LPAREN = 14,
	RPAREN = 15,
	COMMA = 16,
	EOF = 17,
}


class Token extends RefCounted:
	var type: int = TokenType.EOF
	var text: String = ""
	var column: int = 0
	var length: int = 0

	func _init(p_type: int, p_text: String, p_column: int, p_length: int) -> void:
		type = p_type
		text = p_text
		column = p_column
		length = p_length


class LexResult extends RefCounted:
	var tokens: Array[Token] = []
	var is_valid: bool = true
	var error_message: String = ""
	var error_column: int = -1


static func tokenize(source: String) -> LexResult:
	var result := LexResult.new()
	var n: int = source.length()
	var i: int = 0

	while i < n:
		var ch: String = source[i]
		var code: int = source.unicode_at(i)

		# Skip whitespace
		if ch == " " or ch == "\t" or ch == "\r" or ch == "\n":
			i += 1
			continue

		# Number literal (integer, decimal, optional scientific notation)
		if _is_digit(code) or (ch == "." and i + 1 < n and _is_digit(source.unicode_at(i + 1))):
			var start: int = i
			var has_dot: bool = false
			while i < n:
				var c: int = source.unicode_at(i)
				if _is_digit(c):
					i += 1
				elif source[i] == ".":
					if has_dot:
						result.is_valid = false
						result.error_message = "Unexpected second decimal point in number literal"
						result.error_column = i
						return result
					has_dot = true
					i += 1
				else:
					break

			# Check scientific notation only if 'e'/'E' is followed by optional +/- and digit
			if i < n and (source[i] == "e" or source[i] == "E"):
				var exp_i: int = i + 1
				if exp_i < n and (source[exp_i] == "+" or source[exp_i] == "-"):
					exp_i += 1
				if exp_i < n and _is_digit(source.unicode_at(exp_i)):
					i = exp_i
					while i < n and _is_digit(source.unicode_at(i)):
						i += 1

			# Catch trailing extra dot like 1e5.2
			if i < n and source[i] == ".":
				result.is_valid = false
				result.error_message = "Unexpected '.' in number literal"
				result.error_column = i
				return result

			var num_text: String = source.substr(start, i - start)
			result.tokens.append(Token.new(TokenType.NUMBER, num_text, start, i - start))
			continue

		# Identifier (variables, constants, function names)
		if _is_ident_start(code):
			var start_id: int = i
			i += 1
			while i < n and _is_ident_part(source.unicode_at(i)):
				i += 1
			var id_text: String = source.substr(start_id, i - start_id)
			result.tokens.append(Token.new(TokenType.IDENT, id_text, start_id, i - start_id))
			continue

		# Two-character comparison operators
		if ch == "=":
			if i + 1 < n and source[i + 1] == "=":
				result.tokens.append(Token.new(TokenType.EQ, "==", i, 2))
				i += 2
				continue
			result.is_valid = false
			result.error_message = "Unexpected '=' at column %d (use '==' for equality)" % i
			result.error_column = i
			return result

		if ch == "!":
			if i + 1 < n and source[i + 1] == "=":
				result.tokens.append(Token.new(TokenType.NEQ, "!=", i, 2))
				i += 2
				continue
			result.is_valid = false
			result.error_message = "Unexpected '!' at column %d (use '!=' for inequality)" % i
			result.error_column = i
			return result

		if ch == "<":
			if i + 1 < n and source[i + 1] == "=":
				result.tokens.append(Token.new(TokenType.LTE, "<=", i, 2))
				i += 2
			else:
				result.tokens.append(Token.new(TokenType.LT, "<", i, 1))
				i += 1
			continue

		if ch == ">":
			if i + 1 < n and source[i + 1] == "=":
				result.tokens.append(Token.new(TokenType.GTE, ">=", i, 2))
				i += 2
			else:
				result.tokens.append(Token.new(TokenType.GT, ">", i, 1))
				i += 1
			continue

		# Single-character operators and punctuation
		match ch:
			"+":
				result.tokens.append(Token.new(TokenType.PLUS, "+", i, 1))
				i += 1
			"-":
				result.tokens.append(Token.new(TokenType.MINUS, "-", i, 1))
				i += 1
			"*":
				result.tokens.append(Token.new(TokenType.STAR, "*", i, 1))
				i += 1
			"/":
				result.tokens.append(Token.new(TokenType.SLASH, "/", i, 1))
				i += 1
			"%":
				result.tokens.append(Token.new(TokenType.PERCENT, "%", i, 1))
				i += 1
			"^":
				result.tokens.append(Token.new(TokenType.CARET, "^", i, 1))
				i += 1
			"(":
				result.tokens.append(Token.new(TokenType.LPAREN, "(", i, 1))
				i += 1
			")":
				result.tokens.append(Token.new(TokenType.RPAREN, ")", i, 1))
				i += 1
			",":
				result.tokens.append(Token.new(TokenType.COMMA, ",", i, 1))
				i += 1
			_:
				result.is_valid = false
				result.error_message = "Unexpected character '%s' at column %d" % [ch, i]
				result.error_column = i
				return result

	result.tokens.append(Token.new(TokenType.EOF, "", n, 0))
	return result


static func _is_digit(code: int) -> bool:
	return code >= 48 and code <= 57


static func _is_ident_start(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95


static func _is_ident_part(code: int) -> bool:
	return _is_ident_start(code) or _is_digit(code)
