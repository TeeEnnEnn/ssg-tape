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
    // Eof
    EOF,
}

pub struct Token {
    pub token_type: TokenType,
    pub span: Span,
    pub lexeme: String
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


    fn skip_whitespace(self) -> Nil{
        while (true) {
            var s = self.peek();
            if (s == nil) return;
            match (s) {
                "\r" => self.advance();
                "\t" => self.advance();
                else => return;
            };
        }
        return;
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
        self.skip_whitespace();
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
            "\n" => give self.make_token(TokenType.NEWLINE);
            ")" => give self.make_token(TokenType.RIGHT_PAREN);
            "(" => give self.make_token(TokenType.LEFT_PAREN);
            "[" => give self.make_token(TokenType.LEFT_BRACKET);
            "]" => give self.make_token(TokenType.RIGHT_BRACKET);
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
