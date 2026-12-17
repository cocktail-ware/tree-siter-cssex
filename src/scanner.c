#include "tree_sitter/parser.h"

#include <wctype.h>

enum TokenType {
    DESCENDANT_OP,
    PSEUDO_CLASS_SELECTOR_COLON,
    ERROR_RECOVERY,
    ASSIGN_BODY,
    FUNCTION_BODY,
    EEX_BODY,
    DECLARATION_END,
    FUNCTION_END,
};

static inline void advance(TSLexer *lexer) { lexer->advance(lexer, false); }

static inline void skip(TSLexer *lexer) { lexer->advance(lexer, true); }

void *tree_sitter_cssex_external_scanner_create() { return NULL; }

void tree_sitter_cssex_external_scanner_destroy(void *payload) {}

unsigned tree_sitter_cssex_external_scanner_serialize(void *payload, char *buffer) { return 0; }

void tree_sitter_cssex_external_scanner_deserialize(void *payload, const char *buffer, unsigned length) {}

// CSSEx itself terminates assigns on semicolon + newline, functions on
// "end;" + newline, and EEx by counting template tags. Keep these regions
// opaque: the host grammar must not interpret Elixir maps or string braces.
static bool line_end(TSLexer *lexer) {
    return lexer->eof(lexer) || lexer->lookahead == '\n' || lexer->lookahead == '\r' ||
           lexer->lookahead == 0x2028 || lexer->lookahead == 0x2029;
}

// Keep identifier suffixes such as "legend;" and "undo %>" in the body.
// Include non-ASCII characters regardless of the process's character locale.
static bool word_character(int32_t c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '_' ||
           (c >= 0x80 && !iswspace(c) && c != 0x2028 && c != 0x2029);
}

static void advance_body(TSLexer *lexer, bool *word_boundary) {
    *word_boundary = !word_character(lexer->lookahead);
    advance(lexer);
}

static bool scan_body(TSLexer *lexer, bool function) {
    bool consumed = false;
    bool word_boundary = true;
    for (;;) {
        lexer->mark_end(lexer);
        if (lexer->eof(lexer)) return consumed;
        if (function && word_boundary && lexer->lookahead == 'e') {
            advance_body(lexer, &word_boundary);
            if (lexer->lookahead == 'n') {
                advance_body(lexer, &word_boundary);
                if (lexer->lookahead == 'd') {
                    advance_body(lexer, &word_boundary);
                    if (lexer->lookahead == ';') {
                        advance_body(lexer, &word_boundary);
                        if (line_end(lexer)) {
                            if (!consumed) {
                                lexer->mark_end(lexer);
                                lexer->result_symbol = FUNCTION_END;
                            }
                            return true;
                        }
                    }
                }
            }
        } else if (!function && lexer->lookahead == ';') {
            advance_body(lexer, &word_boundary);
            if (line_end(lexer)) {
                if (!consumed) {
                    lexer->mark_end(lexer);
                    lexer->result_symbol = DECLARATION_END;
                }
                return true;
            }
        } else {
            advance_body(lexer, &word_boundary);
        }
        consumed = true;
    }
}

static bool scan_eex(TSLexer *lexer) {
    unsigned depth = 1;
    bool consumed = false;
    bool word_boundary = true;
    for (;;) {
        lexer->mark_end(lexer);
        if (lexer->eof(lexer)) return consumed;
        if (lexer->lookahead == '%') {
            advance_body(lexer, &word_boundary);
            if (lexer->lookahead == '>') {
                if (--depth == 0) return consumed;
                advance_body(lexer, &word_boundary);
            }
        } else if (lexer->lookahead == '<') {
            advance_body(lexer, &word_boundary);
            if (lexer->lookahead == '%') {
                advance_body(lexer, &word_boundary);
                // The exact closing tag does not open another template level.
                bool closing = false;
                if (lexer->lookahead == ' ') {
                    advance_body(lexer, &word_boundary);
                    if (lexer->lookahead == 'e') {
                        advance_body(lexer, &word_boundary);
                        if (lexer->lookahead == 'n') {
                            advance_body(lexer, &word_boundary);
                            if (lexer->lookahead == 'd') {
                                advance_body(lexer, &word_boundary);
                                if (lexer->lookahead == ' ') closing = true;
                            }
                        }
                    }
                }
                if (!closing) ++depth;
            }
        } else if (word_boundary && lexer->lookahead == 'd') {
            // In CSSEx, "do %>" continues the current template block.
            advance_body(lexer, &word_boundary);
            if (lexer->lookahead == 'o') {
                advance_body(lexer, &word_boundary);
                if (lexer->lookahead == ' ') {
                    advance_body(lexer, &word_boundary);
                    if (lexer->lookahead == '%') {
                        advance_body(lexer, &word_boundary);
                        if (lexer->lookahead == '>') advance_body(lexer, &word_boundary);
                    }
                }
            }
        } else {
            advance_body(lexer, &word_boundary);
        }
        consumed = true;
    }
}

bool tree_sitter_cssex_external_scanner_scan(void *payload, TSLexer *lexer, const bool *valid_symbols) {
    if (valid_symbols[ERROR_RECOVERY]) {
        return false;
    }

    if (valid_symbols[ASSIGN_BODY]) {
        lexer->result_symbol = ASSIGN_BODY;
        return scan_body(lexer, false);
    }
    if (valid_symbols[FUNCTION_BODY]) {
        lexer->result_symbol = FUNCTION_BODY;
        return scan_body(lexer, true);
    }
    if (valid_symbols[EEX_BODY]) {
        lexer->result_symbol = EEX_BODY;
        return scan_eex(lexer);
    }
    if (valid_symbols[DECLARATION_END] && lexer->lookahead == ';') {
        advance(lexer);
        lexer->mark_end(lexer);
        if (line_end(lexer)) {
            lexer->result_symbol = DECLARATION_END;
            return true;
        }
        return false;
    }
    if (valid_symbols[FUNCTION_END]) {
        const char *end = "end;";
        for (unsigned i = 0; end[i]; ++i) {
            if (lexer->lookahead != end[i]) return false;
            advance(lexer);
        }
        lexer->mark_end(lexer);
        if (!line_end(lexer)) return false;
        lexer->result_symbol = FUNCTION_END;
        return true;
    }

    if (iswspace(lexer->lookahead) && valid_symbols[DESCENDANT_OP]) {
        lexer->result_symbol = DESCENDANT_OP;

        skip(lexer);
        while (iswspace(lexer->lookahead)) {
            skip(lexer);
        }
        lexer->mark_end(lexer);

        if (lexer->lookahead == '#' || lexer->lookahead == '.' || lexer->lookahead == '[' || lexer->lookahead == '-' ||
            lexer->lookahead == '*' || lexer->lookahead == '<' || lexer->lookahead == '&' || iswalnum(lexer->lookahead)) {
            return true;
        }

        if (lexer->lookahead == ':') {
            advance(lexer);
            if (iswspace(lexer->lookahead)) {
                return false;
            }
            for (;;) {
                if (lexer->lookahead == ';' || lexer->lookahead == '}' || lexer->eof(lexer)) {
                    return false;
                }
                if (lexer->lookahead == '{') {
                    return true;
                }
                advance(lexer);
            }
        }
    }

    if (valid_symbols[PSEUDO_CLASS_SELECTOR_COLON]) {
        while (iswspace(lexer->lookahead)) {
            skip(lexer);
        }
        if (lexer->lookahead == ':') {
            advance(lexer);
            if (lexer->lookahead == ':') {
                return false;
            }
            lexer->mark_end(lexer);
            lexer->result_symbol = PSEUDO_CLASS_SELECTOR_COLON;
            // We need a { to be a pseudo class selector, a ; indicates a property
            while (lexer->lookahead != ';' && lexer->lookahead != '}' && !lexer->eof(lexer)) {
                advance(lexer);
                if (lexer->lookahead == '{') {
                    return true;
                }
            }

            // If we're at eof, and we happened to *not* find an opening brace to indicate we have a pseudo class
            // selector, we should *still* return one at EOF. This will improve error recovery, and the malformed code
            // can be parsed as an erroneous pseudo-class selector, rather than an erroneous property.
            return lexer->eof(lexer);
        }
    }

    return false;
}
