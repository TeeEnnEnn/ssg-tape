pub error ScannerError {
    UnknownToken,
}

pub struct Span {
    pub file_id: Int,
    pub start_offset: Int,
    pub end_offset: Int,
}

pub enum TokenType {
    // h1
    ONE_HASH,
    // h2
    TWO_HASH,
    // h3
    THREE_HASH,
    // h4
    FOUR_HASH,
    // h5
    FIVE_HASH,
    // h6
    SIX_HASH,
    // - (for ul)
    DASH,
    // --- (for horizontal line)
    TRIPLE_DASH,
    // * (for ul)
    ASTERISK,
    // ** (for bold)
    DOUBLE_ASTERISK,
    // _ (for italic)
    UNDERSCORE,
    // __ (for bold)
    DOUBLE_UNDERSCORE,
    // 1.
    NUMBER_DOT,
    // words
    STRING,
    // ` (for inline code)
    BACKTICK,
    // ``` (for code block)
    TRIPLE_BACKTICK,
    // > (for blockquote)
    GREATER_THAN,
    // [ for link)
    LEFT_BRACKET,
    // ] for link)
    RIGHT_BRACKET,
    // ( for link)
    LEFT_PAREN,
    // ) for link)
    RIGHT_PAREN,
    // " "
    WHITESPACE,
    // \n
    NEWLINE,
    // ! (for images)
    BANG,
    // Eof
    EOF,
}

pub struct Token {
    pub token_type: TokenType,
    pub span: Span,
    pub lexeme: String,

    pub fn type_name(self) -> String {
        return match (self.token_type) {
            TokenType.ONE_HASH => give "ONE_HASH";
            TokenType.TWO_HASH => give "TWO_HASH";
            TokenType.THREE_HASH => give "THREE_HASH";
            TokenType.FOUR_HASH => give "FOUR_HASH";
            TokenType.FIVE_HASH => give "FIVE_HASH";
            TokenType.SIX_HASH => give "SIX_HASH";
            TokenType.DASH => give "DASH";
            TokenType.TRIPLE_DASH => give "TRIPLE_DASH";
            TokenType.ASTERISK => give "ASTERISK";
            TokenType.DOUBLE_ASTERISK => give "DOUBLE_ASTERISK";
            TokenType.UNDERSCORE => give "UNDERSCORE";
            TokenType.DOUBLE_UNDERSCORE => give "DOUBLE_UNDERSCORE";
            TokenType.NUMBER_DOT => give "NUMBER_DOT";
            TokenType.STRING => give "STRING";
            TokenType.BACKTICK => give "BACKTICK";
            TokenType.TRIPLE_BACKTICK => give "TRIPLE_BACKTICK";
            TokenType.GREATER_THAN => give "GREATER_THAN";
            TokenType.LEFT_BRACKET => give "LEFT_BRACKET";
            TokenType.RIGHT_BRACKET => give "RIGHT_BRACKET";
            TokenType.LEFT_PAREN => give "LEFT_PAREN";
            TokenType.RIGHT_PAREN => give "RIGHT_PAREN";
            TokenType.WHITESPACE => give "WHITESPACE";
            TokenType.NEWLINE => give "NEWLINE";
            TokenType.BANG => give "BANG";
            TokenType.EOF => give "EOF";
        };
    }
}

pub struct Scanner {
    pub source: String,
    pub current: Int,
    pub start: Int,
    pub file_id: Int,

    fn is_at_end(self) -> Bool {
        return self.current >= self.source.len();
    }

    fn peek(self) -> ?String {
        if (self.is_at_end()) return nil;
        return self.source[self.current];
    }

    fn peek_next(self) -> ?String {
        if (self.current + 1 >= self.source.len()) return nil;
        return self.source[self.current + 1];
    }

    fn advance(self) -> String {
        self.current += 1;
        const c = self.source[self.current - 1];
        return c;
    }

    fn match_lexeme(self, expected: String) -> Bool {
        if (self.is_at_end()) return false;
        if (self.source[self.current] != expected) return false;
        self.current += 1;
        return true;
    }

    fn make_token(self, token_type: TokenType) -> Token {
        return new Token {
        token_type = token_type,
        lexeme = self.source.slice(self.start, self.current),
        span = self.current_span()
        };
    }

    fn current_span(self) -> Span {
        return new Span { file_id = self.file_id, start_offset = self.start, end_offset = self.current };
    }


    fn skip_carriage_returns(self) -> Nil {
        while (self.match_lexeme("\r")) {}
    }

    fn try_number_dot(self) -> Token {
        while (true) {
            var next = self.peek();
            var n = next orelse "";
            if (not n.is_digit()) break;

            self.advance();
        }
        if (self.match_lexeme(".")) {
            return self.make_token(TokenType.NUMBER_DOT);
        }
        return self.scan_text();
    }

    fn ends_text(self, c: String) -> Bool {
        return match (c) {
            " " => give true;
            "\t" => give true;
            "\r" => give true;
            "\n" => give true;
            "_" => give true;
            "*" => give true;
            "`" => give true;
            "[" => give true;
            "]" => give true;
            "(" => give true;
            ")" => give true;
            "!" => give true;
            else => give false;
        };
    }

    fn scan_text(self) -> Token {
        while (true) {
            var next = self.peek();
            var n = next orelse " "; // " " breaks text just like nil would have done
            if (self.ends_text(n)) break;
            self.advance();
        }
        return self.make_token(TokenType.STRING);
    }

    fn scan_token(self) -> ScannerError!Token {
        self.skip_carriage_returns();
        self.start = self.current;

        if (self.is_at_end()) return self.make_token(TokenType.EOF);

        const c = self.advance();
        if (c.is_digit()) {
            return self.try_number_dot();
        }

        return match (c) {
            "#" => {
                if (self.match_lexeme("#")) {
                    if (self.match_lexeme("#")) {
                        if (self.match_lexeme("#")) {
                            if (self.match_lexeme("#")) {
                                if (self.match_lexeme("#")) {
                                    give self.make_token(TokenType.SIX_HASH);
                                }
                                give self.make_token(TokenType.FIVE_HASH);
                            }
                            give self.make_token(TokenType.FOUR_HASH);
                        }
                        give self.make_token(TokenType.THREE_HASH);
                    }
                    give self.make_token(TokenType.TWO_HASH);
                }
                give self.make_token(TokenType.ONE_HASH);
            },
            "-"  => {
                if (self.match_lexeme("-")) {
                    if (self.match_lexeme("-")) {
                        give self.make_token(TokenType.TRIPLE_DASH);
                    }
                    give self.make_token(TokenType.STRING);
                }
                give self.make_token(TokenType.DASH);
            },
            "_" => {
                if (self.match_lexeme("_")) {
                    give self.make_token(TokenType.DOUBLE_UNDERSCORE);
                }
                give self.make_token(TokenType.UNDERSCORE);
            },
            "*" => {
                if (self.match_lexeme("*")) {
                    give self.make_token(TokenType.DOUBLE_ASTERISK);
                }
                give self.make_token(TokenType.ASTERISK);
            },

            "`" => {
                if (self.match_lexeme("`")) {
                    if (self.match_lexeme("`")) {
                        give self.make_token(TokenType.TRIPLE_BACKTICK);
                    }
                    give self.make_token(TokenType.STRING);
                }
                give self.make_token(TokenType.BACKTICK);
            },
            ">" => give self.make_token(TokenType.GREATER_THAN);
            " " => give self.make_token(TokenType.WHITESPACE);
            "\t" => give self.make_token(TokenType.WHITESPACE);
            "\n" => give self.make_token(TokenType.NEWLINE);
            ")" => give self.make_token(TokenType.RIGHT_PAREN);
            "(" => give self.make_token(TokenType.LEFT_PAREN);
            "[" => give self.make_token(TokenType.LEFT_BRACKET);
            "]" => give self.make_token(TokenType.RIGHT_BRACKET);
            "!" => give self.make_token(TokenType.BANG);
            else => give self.scan_text();
        };

    }

    pub fn scan(self) -> ScannerError!Array[Token] {
        var tokens: Array[Token] = [];
        while (true) {
            var token = try self.scan_token();
            tokens.push(token);
            if (token.token_type == TokenType.EOF) break;
        }
        return tokens;
    }
}
