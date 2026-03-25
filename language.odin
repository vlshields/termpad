package termpad

import "core:path/filepath"

// ── Language Detection ──────────────────────────────────────────────────────────

Language :: enum {
	UNKNOWN,
	ODIN,
	CHUCK,
}

detect_language :: proc(filename: string) -> Language {
	ext := filepath.ext(filename)
	if ext == ".odin" { return .ODIN }
	if ext == ".ck" { return .CHUCK }
	return .UNKNOWN
}

// ── Syntax Highlighting ───────────────────────────────────────────────────────

Hl_Kind :: enum u8 {
	NORMAL,
	KEYWORD,
	TYPE,
	BUILTIN,
	STRING,
	COMMENT,
	NUMBER,
	OPERATOR,
	DIRECTIVE,
	ATTRIBUTE,
}

// ANSI color codes for each highlight kind
hl_color :: proc(kind: Hl_Kind) -> string {
	switch kind {
	case .KEYWORD:   return "\x1b[33m"       // yellow
	case .TYPE:      return "\x1b[32m"       // green
	case .BUILTIN:   return "\x1b[36m"       // cyan
	case .STRING:    return "\x1b[36m"       // cyan
	case .COMMENT:   return "\x1b[90m"       // bright black (gray)
	case .NUMBER:    return "\x1b[35m"       // magenta
	case .OPERATOR:  return "\x1b[91m"       // bright red
	case .DIRECTIVE: return "\x1b[31m"       // red
	case .ATTRIBUTE: return "\x1b[34m"       // blue
	case .NORMAL:    return "\x1b[39m"       // default
	}
	return "\x1b[39m"
}

// ── Odin Language Tables ─────────────────────────────────────────────────────

ODIN_KEYWORDS := [?]string{
	"if", "else", "when", "for", "in", "not_in",
	"switch", "case", "break", "continue", "fallthrough",
	"return", "proc", "struct", "union", "enum", "bit_set", "bit_field",
	"map", "dynamic", "defer", "using", "import", "package",
	"where", "distinct", "opaque", "foreign",
	"or_else", "or_return", "or_break", "or_continue",
	"context", "typeid", "any",
	"cast", "auto_cast", "transmute",
}

ODIN_TYPES := [?]string{
	"int", "uint", "i8", "i16", "i32", "i64", "i128",
	"u8", "u16", "u32", "u64", "u128",
	"f16", "f32", "f64",
	"complex32", "complex64", "complex128",
	"quaternion64", "quaternion128", "quaternion256",
	"bool", "b8", "b16", "b32", "b64",
	"string", "cstring", "rune",
	"rawptr", "uintptr",
	"byte",
	"typeid",
}

ODIN_BUILTINS := [?]string{
	"len", "cap", "size_of", "align_of", "offset_of", "type_of",
	"type_info_of",
	"append", "delete", "make", "new", "free",
	"copy", "close", "clear",
	"assert", "panic",
	"min", "max", "abs", "clamp",
	"true", "false", "nil",
	"inject_at", "ordered_remove", "unordered_remove",
}

// ── ChucK Language Tables ────────────────────────────────────────────────────

CHUCK_KEYWORDS := [?]string{
	"if", "else", "while", "for", "do", "until", "repeat",
	"break", "continue", "return",
	"class", "extends", "public", "private", "static", "pure",
	"this", "super", "interface", "implements", "protected",
	"new", "function", "fun", "spork",
	"null", "NULL", "true", "false", "maybe",
	"const", "now", "me",
	"dac", "adc", "blackhole", "cherr", "chout",
	"Machine", "Math", "Std",
	"second", "ms", "minute", "hour", "day", "week", "samp",
}

CHUCK_TYPES := [?]string{
	"int", "float", "time", "dur", "void", "string",
	"complex", "polar", "vec3", "vec4",
	"Object", "Event", "UGen", "array",
}

CHUCK_BUILTINS := [?]string{
	"SinOsc", "SawOsc", "SqrOsc", "TriOsc", "Noise", "Impulse", "Step",
	"Gain", "Pan2", "SndBuf", "SndBuf2",
	"Envelope", "ADSR",
	"Delay", "DelayL", "DelayA", "Echo",
	"JCRev", "NRev", "PRCRev", "Chorus", "PitShift",
	"Blit", "BlitSaw", "BlitSquare",
	"WvIn", "WvOut", "LiSa",
	"Phasor", "PulseOsc",
	"Mandolin", "Moog", "Rhodey", "Wurley", "BeeThree", "Shakers", "StifKarp",
	"Dyno",
	"LPF", "HPF", "BPF", "BRF", "ResonZ", "BiQuad",
	"OnePole", "TwoPole", "OneZero", "TwoZero", "PoleZero",
	"FFT", "IFFT", "DCT", "IDCT", "Flip", "pilF", "UAnaBlob",
}

// ── Highlighting Helpers ─────────────────────────────────────────────────────

is_ident_char :: proc(c: u8) -> bool {
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'
}

match_word_list :: proc(line: string, pos: int, words: []string) -> (length: int, found: bool) {
	for w in words {
		wl := len(w)
		if pos + wl > len(line) { continue }
		if line[pos:pos + wl] == w {
			// Must not be followed by an ident char
			if pos + wl < len(line) && is_ident_char(line[pos + wl]) { continue }
			// Must not be preceded by an ident char
			if pos > 0 && is_ident_char(line[pos - 1]) { continue }
			return wl, true
		}
	}
	return 0, false
}

// ── Odin Highlighter ─────────────────────────────────────────────────────────

// Highlight a single line (Odin). in_block_comment is the state coming into this line.
// Returns the highlight array and whether we're still inside a block comment at line end.
highlight_line_odin :: proc(line: string, in_block_comment: bool) -> (hl: [dynamic]Hl_Kind, out_block_comment: bool) {
	hl = make([dynamic]Hl_Kind, len(line))
	in_block := in_block_comment
	i := 0

	for i < len(line) {
		// Block comment continuation/start
		if in_block {
			if i + 1 < len(line) && line[i] == '*' && line[i + 1] == '/' {
				hl[i] = .COMMENT
				hl[i + 1] = .COMMENT
				i += 2
				in_block = false
			} else {
				hl[i] = .COMMENT
				i += 1
			}
			continue
		}

		// Line comment
		if i + 1 < len(line) && line[i] == '/' && line[i + 1] == '/' {
			for j in i ..< len(line) {
				hl[j] = .COMMENT
			}
			return hl, false
		}

		// Block comment start
		if i + 1 < len(line) && line[i] == '/' && line[i + 1] == '*' {
			hl[i] = .COMMENT
			hl[i + 1] = .COMMENT
			i += 2
			in_block = true
			continue
		}

		// Directives: #keyword
		if line[i] == '#' {
			start := i
			i += 1
			for i < len(line) && is_ident_char(line[i]) {
				i += 1
			}
			for j in start ..< i {
				hl[j] = .DIRECTIVE
			}
			continue
		}

		// Attribute: @
		if line[i] == '@' {
			start := i
			i += 1
			// @(...)  or @word
			if i < len(line) && line[i] == '(' {
				for i < len(line) && line[i] != ')' {
					hl[i] = .ATTRIBUTE
					i += 1
				}
				if i < len(line) {
					hl[i] = .ATTRIBUTE
					i += 1
				}
			} else {
				for i < len(line) && is_ident_char(line[i]) {
					i += 1
				}
			}
			for j in start ..< i {
				hl[j] = .ATTRIBUTE
			}
			continue
		}

		// Strings (double-quoted)
		if line[i] == '"' {
			start := i
			hl[i] = .STRING
			i += 1
			for i < len(line) {
				if line[i] == '\\' && i + 1 < len(line) {
					hl[i] = .STRING
					hl[i + 1] = .STRING
					i += 2
					continue
				}
				hl[i] = .STRING
				if line[i] == '"' {
					i += 1
					break
				}
				i += 1
			}
			_ = start
			continue
		}

		// Raw strings (backtick)
		if line[i] == '`' {
			hl[i] = .STRING
			i += 1
			for i < len(line) && line[i] != '`' {
				hl[i] = .STRING
				i += 1
			}
			if i < len(line) {
				hl[i] = .STRING
				i += 1
			}
			continue
		}

		// Char literals
		if line[i] == '\'' {
			hl[i] = .STRING
			i += 1
			for i < len(line) {
				if line[i] == '\\' && i + 1 < len(line) {
					hl[i] = .STRING
					hl[i + 1] = .STRING
					i += 2
					continue
				}
				hl[i] = .STRING
				if line[i] == '\'' {
					i += 1
					break
				}
				i += 1
			}
			continue
		}

		// Numbers
		if (line[i] >= '0' && line[i] <= '9') ||
		   (line[i] == '.' && i + 1 < len(line) && line[i + 1] >= '0' && line[i + 1] <= '9') {
			// Don't highlight if preceded by ident char (part of identifier)
			if i > 0 && (is_ident_char(line[i - 1]) && line[i - 1] != '_') {
				hl[i] = .NORMAL
				i += 1
				continue
			}
			for i < len(line) && (line[i] >= '0' && line[i] <= '9' ||
			                      line[i] == '.' || line[i] == 'x' || line[i] == 'X' ||
			                      line[i] == 'o' || line[i] == 'b' || line[i] == '_' ||
			                      (line[i] >= 'a' && line[i] <= 'f') ||
			                      (line[i] >= 'A' && line[i] <= 'F') ||
			                      line[i] == 'e' || line[i] == 'E' ||
			                      line[i] == '+' || line[i] == '-') {
				hl[i] = .NUMBER
				i += 1
			}
			continue
		}

		// Identifiers / keywords / types / builtins
		if is_ident_char(line[i]) && !(line[i] >= '0' && line[i] <= '9') {
			start := i
			for i < len(line) && is_ident_char(line[i]) {
				i += 1
			}
			word := line[start:i]

			kind := Hl_Kind.NORMAL
			// Check keywords
			for kw in ODIN_KEYWORDS {
				if word == kw {
					kind = .KEYWORD
					break
				}
			}
			if kind == .NORMAL {
				for t in ODIN_TYPES {
					if word == t {
						kind = .TYPE
						break
					}
				}
			}
			if kind == .NORMAL {
				for b in ODIN_BUILTINS {
					if word == b {
						kind = .BUILTIN
						break
					}
				}
			}
			for j in start ..< i {
				hl[j] = kind
			}
			continue
		}

		// Operators
		switch line[i] {
		case '+', '-', '*', '/', '%', '&', '|', '^', '~', '!', '=', '<', '>', ':', ';', ',':
			hl[i] = .OPERATOR
		}

		i += 1
	}

	return hl, in_block
}

// ── ChucK Highlighter ────────────────────────────────────────────────────────

// Highlight a single line (ChucK).
highlight_line_chuck :: proc(line: string, in_block_comment: bool) -> (hl: [dynamic]Hl_Kind, out_block_comment: bool) {
	hl = make([dynamic]Hl_Kind, len(line))
	in_block := in_block_comment
	i := 0

	for i < len(line) {
		// Block comment continuation/start
		if in_block {
			if i + 1 < len(line) && line[i] == '*' && line[i + 1] == '/' {
				hl[i] = .COMMENT
				hl[i + 1] = .COMMENT
				i += 2
				in_block = false
			} else {
				hl[i] = .COMMENT
				i += 1
			}
			continue
		}

		// Line comment
		if i + 1 < len(line) && line[i] == '/' && line[i + 1] == '/' {
			for j in i ..< len(line) {
				hl[j] = .COMMENT
			}
			return hl, false
		}

		// Block comment start
		if i + 1 < len(line) && line[i] == '/' && line[i + 1] == '*' {
			hl[i] = .COMMENT
			hl[i + 1] = .COMMENT
			i += 2
			in_block = true
			continue
		}

		// Strings (double-quoted only)
		if line[i] == '"' {
			hl[i] = .STRING
			i += 1
			for i < len(line) {
				if line[i] == '\\' && i + 1 < len(line) {
					hl[i] = .STRING
					hl[i + 1] = .STRING
					i += 2
					continue
				}
				hl[i] = .STRING
				if line[i] == '"' {
					i += 1
					break
				}
				i += 1
			}
			continue
		}

		// ChucK operator => (chuck operator)
		if i + 1 < len(line) && line[i] == '=' && line[i + 1] == '>' {
			hl[i] = .OPERATOR
			hl[i + 1] = .OPERATOR
			i += 2
			continue
		}

		// <<< debug print delimiter
		if i + 2 < len(line) && line[i] == '<' && line[i + 1] == '<' && line[i + 2] == '<' {
			hl[i] = .OPERATOR
			hl[i + 1] = .OPERATOR
			hl[i + 2] = .OPERATOR
			i += 3
			continue
		}

		// >>> debug print delimiter
		if i + 2 < len(line) && line[i] == '>' && line[i + 1] == '>' && line[i + 2] == '>' {
			hl[i] = .OPERATOR
			hl[i + 1] = .OPERATOR
			hl[i + 2] = .OPERATOR
			i += 3
			continue
		}

		// Numbers
		if (line[i] >= '0' && line[i] <= '9') ||
		   (line[i] == '.' && i + 1 < len(line) && line[i + 1] >= '0' && line[i + 1] <= '9') {
			if i > 0 && (is_ident_char(line[i - 1]) && line[i - 1] != '_') {
				hl[i] = .NORMAL
				i += 1
				continue
			}
			for i < len(line) && (line[i] >= '0' && line[i] <= '9' ||
			                      line[i] == '.' || line[i] == 'x' || line[i] == 'X' ||
			                      line[i] == 'o' || line[i] == 'b' || line[i] == '_' ||
			                      (line[i] >= 'a' && line[i] <= 'f') ||
			                      (line[i] >= 'A' && line[i] <= 'F') ||
			                      line[i] == 'e' || line[i] == 'E' ||
			                      line[i] == '+' || line[i] == '-') {
				hl[i] = .NUMBER
				i += 1
			}
			continue
		}

		// Identifiers / keywords / types / builtins
		if is_ident_char(line[i]) && !(line[i] >= '0' && line[i] <= '9') {
			start := i
			for i < len(line) && is_ident_char(line[i]) {
				i += 1
			}
			word := line[start:i]

			kind := Hl_Kind.NORMAL
			for kw in CHUCK_KEYWORDS {
				if word == kw {
					kind = .KEYWORD
					break
				}
			}
			if kind == .NORMAL {
				for t in CHUCK_TYPES {
					if word == t {
						kind = .TYPE
						break
					}
				}
			}
			if kind == .NORMAL {
				for b in CHUCK_BUILTINS {
					if word == b {
						kind = .BUILTIN
						break
					}
				}
			}
			for j in start ..< i {
				hl[j] = kind
			}
			continue
		}

		// Operators
		switch line[i] {
		case '+', '-', '*', '/', '%', '&', '|', '^', '~', '!', '=', '<', '>', ':', ';', ',':
			hl[i] = .OPERATOR
		}

		i += 1
	}

	return hl, in_block
}

// ── Highlight Dispatch ───────────────────────────────────────────────────────

// Dispatch to the appropriate language highlighter.
highlight_line :: proc(line: string, in_block_comment: bool, lang: Language = .ODIN) -> (hl: [dynamic]Hl_Kind, out_block_comment: bool) {
	switch lang {
	case .CHUCK:
		return highlight_line_chuck(line, in_block_comment)
	case .ODIN:
		return highlight_line_odin(line, in_block_comment)
	case .UNKNOWN:
		// No highlighting — return all NORMAL
		hl = make([dynamic]Hl_Kind, len(line))
		return hl, in_block_comment
	}
	return highlight_line_odin(line, in_block_comment)
}
