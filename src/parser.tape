use Token, TokenType from "scanner.tape";
use Io from "@std/io.tape";
use AST, HeadingLevel from "ast.tape";

pub enum ListType {
    Ordered,
    Unordered,
}

enum BlockKind {
    Heading,
    UnorderedList,
    OrderedList,
    CodeBlock,
    Rule,
    Blockquote,
    Paragraph,
}

struct Delimiter {
    pub kind: String,
    pub count: Int,
    pub can_open: Bool,
    pub can_close: Bool,
}

enum InlinePart {
    Node: AST,
    Delim: Delimiter,
}

pub error ParserError {
    UnexpectedToken,
    UnexpectedEof,
    UnclosedLink,
}

pub struct Parser {
    // The entire token stream
    pub tokens: Array[Token],
    // The original source code
    pub source: String,
    // The current token index
    pub current: Int,

    pub fn advance(self) -> ParserError!Token {
        if (self.peek().token_type == TokenType.EOF) {
            return ParserError.UnexpectedEof;
        }
        self.current += 1;
        return self.tokens[self.current - 1];
    }

    pub fn peek(self) -> Token {
        return self.tokens[self.current];
    }

    pub fn peek_next(self) -> Token {
        return self.tokens[self.current + 1];
    }

    pub fn consume(self, expected: TokenType, message: String) -> ParserError!Nil {
        if (self.peek().token_type != expected) {
            // TODO: diagnostics
            Io.eprintln(message);
            return ParserError.UnexpectedToken;
        }
        try self.advance();
    }

    pub fn check(self, expected: TokenType) -> Bool {
        return self.peek().token_type == expected;
    }

    pub fn check_next(self, expected: TokenType) -> Bool {
        return self.peek_next().token_type == expected;
    }

    pub fn match_token(self, expected: TokenType) -> ParserError!Bool {
        if (not self.check(expected)) return false;
        try self.advance();
        return true;
    }

    pub fn parse(self) -> ParserError!AST {
        const asts: Array[AST] = [];
        while (not self.check(TokenType.EOF)) {
            while (try self.match_token(TokenType.NEWLINE)) {}
            if (self.check(TokenType.EOF)) break;
            asts.push(try self.parse_block());
        }
        return AST.Document(asts);
    }

    fn parse_heading(self, heading_level: HeadingLevel) -> ParserError!AST {
        try self.advance(); // The hash(es)
        try self.advance(); // The whitespace after the hash(es)
        var inlines = try self.parse_inlines_before(self.line_end());
        return AST.Heading(new { level = heading_level, text = inlines });
    }

    fn is_list_item_start(self, expected: TokenType) -> Bool {
        if (not self.check(expected)) return false;
        if (not self.check_next(TokenType.WHITESPACE)) return false;
        if (expected == TokenType.ASTERISK_RUN and self.peek().lexeme != "*") {
            return false;
        }
        return true;
    }

    fn parse_list_items(self, token_type: TokenType) -> ParserError!Array[AST] {
        var list_items: Array[AST] = [];
        while (self.is_list_item_start(token_type)) {
            try self.advance(); // the token_type
            try self.advance(); // the whitespace
            var inlines = try self.parse_inlines_before(self.line_end());
            var list_item = AST.ListItem(new { text = inlines });
            list_items.push(list_item);
            if (self.check(TokenType.EOF)) { break; }
            if (self.check(TokenType.NEWLINE)) { try self.advance(); } // go to the next line
        }
        return list_items;
    }

    fn parse_list(self, token_type: TokenType, list_type: ListType) -> ParserError!AST {
        var list_items = try self.parse_list_items(token_type);

        if (list_type == ListType.Ordered) {
            return AST.OrderedList(list_items);
        } else if (list_type == ListType.Unordered) {
            return AST.UnorderedList(list_items);
        } else {
            return ParserError.UnexpectedToken;
        }
    }

    fn parse_code_block(self) -> ParserError!AST {
        try self.advance(); // the backticks
        var language: ?String = nil;
        if (self.check(TokenType.STRING)) {
            try self.advance(); // language
            language = self.tokens[self.current - 1].lexeme;
        }
        try self.consume(TokenType.NEWLINE, "Expected new line to start code block.");
        var start = self.current;
        var at_line_start = true;
        while (not self.check(TokenType.EOF)) {
            if (at_line_start and self.check(TokenType.TRIPLE_BACKTICK)) break;
            var tok = try self.advance();
            if (tok.token_type == TokenType.NEWLINE) {
                at_line_start = true;
            } else if (at_line_start and tok.token_type == TokenType.WHITESPACE) {
                // still at the start of the line
            } else {
                at_line_start = false;
            }
        }
        if (self.check(TokenType.EOF)) return ParserError.UnexpectedEof;
        var end = self.current;
        var final_string = self.source.slice(
            self.tokens[start].span.start_offset,
            self.tokens[end].span.start_offset
        );
        try self.advance(); // consume the final fence
        return AST.CodeBlock(new { text = final_string, language = language });
    }

    fn parse_blockquote(self) -> ParserError!AST {
        var inner_tokens: Array[Token] = [];
        while (self.check(TokenType.GREATER_THAN)) {
            try self.advance(); // '>'
            if (self.check(TokenType.WHITESPACE)) {
                try self.advance(); // optional single leading space
            }
            while (not self.check(TokenType.NEWLINE) and not self.check(TokenType.EOF)) {
                inner_tokens.push(try self.advance());
            }
            if (self.check(TokenType.NEWLINE)) {
                inner_tokens.push(try self.advance());
            }
        }

        // Append EOF from the outer token stream so the sub-parser terminates cleanly
        inner_tokens.push(self.tokens[self.tokens.len() - 1]);

        var inner_parser = new Parser {
            tokens = inner_tokens,
            source = self.source,
            current = 0
        };
        var doc = try inner_parser.parse();
        var blocks: Array[AST] = [];
        match (doc) {
            AST.Document => bind (inner_blocks) {
                blocks = inner_blocks;
            },
            else => {
                blocks.push(doc);
            },
        };
        return AST.Blockquote(blocks);
    }

    fn heading_level_at(self, idx: Int) -> ?HeadingLevel {
        return match (self.tokens[idx].token_type) {
            TokenType.ONE_HASH => give HeadingLevel.Heading1;
            TokenType.TWO_HASH => give HeadingLevel.Heading2;
            TokenType.THREE_HASH => give HeadingLevel.Heading3;
            TokenType.FOUR_HASH => give HeadingLevel.Heading4;
            TokenType.FIVE_HASH => give HeadingLevel.Heading5;
            TokenType.SIX_HASH => give HeadingLevel.Heading6;
            else => give nil;
        };
    }

    fn heading_level(self) -> ?HeadingLevel {
        return self.heading_level_at(self.current);
    }

    // Only looks at tokens, never consumes them
    fn block_kind_at(self, idx: Int) -> BlockKind {
        if (idx >= self.tokens.len()) return BlockKind.Paragraph;
        var token_type = self.tokens[idx].token_type;

        if (token_type == TokenType.EOF) return BlockKind.Paragraph;
        if (token_type == TokenType.TRIPLE_BACKTICK) return BlockKind.CodeBlock;
        if (token_type == TokenType.GREATER_THAN) return BlockKind.Blockquote;
        if (token_type == TokenType.TRIPLE_DASH) {
            var next_type = self.tokens[idx + 1].token_type;
            if (next_type == TokenType.NEWLINE or next_type == TokenType.EOF) {
                return BlockKind.Rule;
            }
            return BlockKind.Paragraph;
        }

        // Headings and list markers need a space after them
        if (self.tokens[idx + 1].token_type != TokenType.WHITESPACE) return BlockKind.Paragraph;
        if (self.heading_level_at(idx) != nil) return BlockKind.Heading;

        if (token_type == TokenType.ASTERISK_RUN and self.tokens[idx].lexeme == "*") {
            return BlockKind.UnorderedList;
        }

        return match (token_type) {
            TokenType.DASH => give BlockKind.UnorderedList;
            TokenType.NUMBER_DOT => give BlockKind.OrderedList;
            else => give BlockKind.Paragraph;
        };
    }

    fn block_kind(self) -> BlockKind {
        return self.block_kind_at(self.current);
    }

    fn paragraph_end(self) -> Int {
        var i = self.current;
        while (i < self.tokens.len()) {
            var t = self.tokens[i].token_type;
            if (t == TokenType.EOF) return i;
            if (t == TokenType.NEWLINE) {
                var next_t = self.tokens[i + 1].token_type;
                if (next_t == TokenType.NEWLINE or next_t == TokenType.EOF) {
                    return i;
                }
                if (self.block_kind_at(i + 1) != BlockKind.Paragraph) {
                    return i;
                }
            }
            i += 1;
        }
        return i;
    }

    fn parse_paragraph(self) -> ParserError!AST {
        var end = self.paragraph_end();
        var inlines = try self.parse_inlines_before(end);
        if (self.check(TokenType.NEWLINE)) {
            try self.advance();
        }
        return AST.Paragraph(inlines);
    }

    fn parse_rule(self) -> ParserError!AST {
        try self.advance(); // ---
        return AST.HorizontalRule;
    }

    pub fn parse_block(self) -> ParserError!AST {
        return match (self.block_kind()) {
            BlockKind.Heading => give try self.parse_heading(self.heading_level() orelse HeadingLevel.Heading1);
            BlockKind.UnorderedList => give try self.parse_list(self.peek().token_type, ListType.Unordered);
            BlockKind.OrderedList => give try self.parse_list(TokenType.NUMBER_DOT, ListType.Ordered);
            BlockKind.CodeBlock => give try self.parse_code_block();
            BlockKind.Rule => give try self.parse_rule();
            BlockKind.Blockquote => give try self.parse_blockquote();
            BlockKind.Paragraph => give try self.parse_paragraph();
        };
    }

    pub fn parse_inline(self) -> ParserError!AST {
        return try self.parse_inline_before(self.line_end());
    }

    // Parses one non-delimiter inline node without reading past `end`
    fn parse_inline_before(self, end: Int) -> ParserError!AST {
        var token_type = self.peek().token_type;

        if (token_type == TokenType.NEWLINE) {
            try self.advance();
            return AST.Text(" ");
        }
        if (token_type == TokenType.BACKTICK) return try self.parse_inline_code(end);
        if (token_type == TokenType.LEFT_BRACKET) return try self.parse_link(end);
        if (token_type == TokenType.BANG) return try self.parse_image(end);
        return try self.parse_text();
    }

    fn parse_inlines_before(self, end: Int) -> ParserError!Array[AST] {
        var parts: Array[InlinePart] = [];
        while (self.current < end) {
            var t = self.peek().token_type;
            if (t == TokenType.ASTERISK_RUN or t == TokenType.UNDERSCORE_RUN) {
                var idx = self.current;
                var tok = try self.advance();
                var kind = "*";
                if (t == TokenType.UNDERSCORE_RUN) { kind = "_"; }
                parts.push(InlinePart.Delim(new Delimiter {
                    kind = kind,
                    count = tok.lexeme.len(),
                    can_open = self.can_open(idx),
                    can_close = self.can_close(idx)
                }));
            } else {
                parts.push(InlinePart.Node(try self.parse_inline_before(end)));
            }
        }
        return self.resolve_emphasis(parts);
    }

    fn resolve_emphasis(self, parts: Array[InlinePart]) -> Array[AST] {
        var current_parts = parts;
        var closer_idx = 0;

        while (closer_idx < current_parts.len()) {
            var maybe_closer: ?Delimiter = nil;
            match (current_parts[closer_idx]) {
                InlinePart.Delim => bind (d) {
                    if (d.can_close and d.count > 0) {
                        maybe_closer = d;
                    }
                },
                InlinePart.Node => bind (n) {},
            };

            if (maybe_closer == nil) {
                closer_idx += 1;
                continue;
            }
            var closer = maybe_closer orelse new Delimiter { kind = "*", count = 0, can_open = false, can_close = false };

            // Find nearest matching opener before closer_idx
            var found_opener: ?Int = nil;
            var i = closer_idx - 1;
            while (i >= 0) {
                match (current_parts[i]) {
                    InlinePart.Delim => bind (d) {
                        if (d.can_open and d.count > 0 and d.kind == closer.kind) {
                            found_opener = i;
                        }
                    },
                    InlinePart.Node => bind (n) {},
                };
                if (found_opener != nil) break;
                i -= 1;
            }

            if (found_opener == nil) {
                closer_idx += 1;
                continue;
            }
            var opener_idx = found_opener orelse 0;

            var opener = new Delimiter { kind = "*", count = 0, can_open = false, can_close = false };
            match (current_parts[opener_idx]) {
                InlinePart.Delim => bind (d) { opener = d; },
                InlinePart.Node => bind (n) {},
            };

            var use_count = 1;
            if (opener.count >= 2 and closer.count >= 2) {
                use_count = 2;
            }

            opener.count -= use_count;
            closer.count -= use_count;

            var children: Array[AST] = [];
            var k = opener_idx + 1;
            while (k < closer_idx) {
                match (current_parts[k]) {
                    InlinePart.Node => bind (ast) {
                        children.push(ast);
                    },
                    InlinePart.Delim => bind (d) {
                        if (d.count > 0) {
                            children.push(AST.Text(d.kind.repeat(d.count)));
                        }
                    },
                };
                k += 1;
            }

            var wrapped = AST.Italic(children);
            if (use_count == 2) {
                wrapped = AST.Bold(children);
            }

            var next_parts: Array[InlinePart] = [];
            var idx = 0;
            while (idx < opener_idx) {
                next_parts.push(current_parts[idx]);
                idx += 1;
            }
            if (opener.count > 0) {
                next_parts.push(InlinePart.Delim(opener));
            }
            next_parts.push(InlinePart.Node(wrapped));

            var next_closer_idx = next_parts.len();
            if (closer.count > 0) {
                next_parts.push(InlinePart.Delim(closer));
            }

            idx = closer_idx + 1;
            while (idx < current_parts.len()) {
                next_parts.push(current_parts[idx]);
                idx += 1;
            }

            current_parts = next_parts;
            closer_idx = next_closer_idx;
        }

        var out: Array[AST] = [];
        for (current_parts) bind (part) {
            match (part) {
                InlinePart.Node => bind (ast) {
                    out.push(ast);
                },
                InlinePart.Delim => bind (d) {
                    if (d.count > 0) {
                        out.push(AST.Text(d.kind.repeat(d.count)));
                    }
                },
            };
        }
        return out;
    }

    fn parse_text(self) -> ParserError!AST {
        var token = try self.advance();
        return AST.Text(token.lexeme);
    }

    fn parse_inline_code(self, end: Int) -> ParserError!AST {
        var found = self.find_token(TokenType.BACKTICK, self.current + 1, end);
        if (found) bind (close) {
            var text = self.slice_between(self.current, close).replace("\n", " ");
            self.current = close + 1;
            return AST.InlineCode(text);
        }
        return try self.parse_text();
    }

    fn parse_link(self, end: Int) -> ParserError!AST {
        var found_bracket = self.find_matching_bracket(self.current + 1, end);
        if (found_bracket) bind (bracket) {
            if (bracket + 1 < end and self.tokens[bracket + 1].token_type == TokenType.LEFT_PAREN) {
                var found_paren = self.find_matching_paren(bracket + 2, end);
                if (found_paren) bind (paren) {
                    var url = self.slice_between(bracket + 1, paren);
                    try self.advance(); // [
                    var children = try self.parse_inlines_before(bracket);
                    self.current = paren + 1;
                    return AST.Link(new { text = children, link = url });
                }
                Io.eprintln("Unclosed link: expected ')'");
                return ParserError.UnclosedLink;
            }
        }
        return try self.parse_text();
    }

    fn parse_image(self, end: Int) -> ParserError!AST {
        if (self.current + 1 < end and self.check_next(TokenType.LEFT_BRACKET)) {
            var found_bracket = self.find_matching_bracket(self.current + 2, end);
            if (found_bracket) bind (bracket) {
                if (bracket + 1 < end and self.tokens[bracket + 1].token_type == TokenType.LEFT_PAREN) {
                    var found_paren = self.find_matching_paren(bracket + 2, end);
                    if (found_paren) bind (paren) {
                        var alt = self.slice_between(self.current + 1, bracket);
                        var url = self.slice_between(bracket + 1, paren);
                        self.current = paren + 1;
                        return AST.Image(new { text = alt, link = url });
                    }
                    Io.eprintln("Unclosed image: expected ')'");
                    return ParserError.UnclosedLink;
                }
            }
        }
        return try self.parse_text();
    }

    fn line_end(self) -> Int {
        var i = self.current;
        while (self.tokens[i].token_type != TokenType.NEWLINE and
               self.tokens[i].token_type != TokenType.EOF) {
            i += 1;
        }
        return i;
    }

    fn find_token(self, expected: TokenType, from_: Int, end: Int) -> ?Int {
        var i = from_;
        while (i < end) {
            if (self.tokens[i].token_type == expected) return i;
            i += 1;
        }
        return nil;
    }

    fn find_matching_bracket(self, from_: Int, end: Int) -> ?Int {
        var depth = 1;
        var i = from_;
        while (i < end) {
            var t = self.tokens[i].token_type;
            if (t == TokenType.BACKTICK) {
                var code_end = self.find_token(TokenType.BACKTICK, i + 1, end);
                if (code_end) bind (j) {
                    i = j + 1;
                    continue;
                }
            }
            if (t == TokenType.LEFT_BRACKET) {
                depth += 1;
            } else if (t == TokenType.RIGHT_BRACKET) {
                depth -= 1;
                if (depth == 0) return i;
            }
            i += 1;
        }
        return nil;
    }

    fn find_matching_paren(self, from_: Int, end: Int) -> ?Int {
        var depth = 1;
        var i = from_;
        while (i < end) {
            var t = self.tokens[i].token_type;
            if (t == TokenType.NEWLINE) return nil;
            if (t == TokenType.LEFT_PAREN) {
                depth += 1;
            } else if (t == TokenType.RIGHT_PAREN) {
                depth -= 1;
                if (depth == 0) return i;
            }
            i += 1;
        }
        return nil;
    }

    fn slice_between(self, open: Int, close: Int) -> String {
        return self.source.slice(
            self.tokens[open].span.end_offset,
            self.tokens[close].span.start_offset
        );
    }

    fn is_space(self, i: Int) -> Bool {
        var t = self.tokens[i].token_type;
        return t == TokenType.WHITESPACE or t == TokenType.NEWLINE or t == TokenType.EOF;
    }

    fn is_underscore(self, i: Int) -> Bool {
        return self.tokens[i].token_type == TokenType.UNDERSCORE_RUN;
    }

    fn is_word(self, i: Int, at_end: Bool) -> Bool {
        var token = self.tokens[i];
        if (token.token_type != TokenType.STRING and
            token.token_type != TokenType.NUMBER_DOT) return false;

        if (token.lexeme.len() == 0) return false;
        var index = 0;
        if (at_end) { index = token.lexeme.len() - 1; }

        return match (token.lexeme[index]) {
            "." => give false;
            "," => give false;
            ":" => give false;
            ";" => give false;
            "?" => give false;
            "-" => give false;
            "'" => give false;
            "\"" => give false;
            else => give true;
        };
    }

    fn can_open(self, i: Int) -> Bool {
        if (i + 1 >= self.tokens.len()) return false;
        if (self.is_space(i + 1)) return false;
        if (self.is_underscore(i) and i > 0) {
            if (self.is_word(i - 1, true)) return false;
        }
        return true;
    }

    fn can_close(self, i: Int) -> Bool {
        if (i == 0) return false;
        if (self.is_space(i - 1)) return false;
        if (self.is_underscore(i) and i + 1 < self.tokens.len()) {
            if (self.is_word(i + 1, false)) return false;
        }
        return true;
    }
}
