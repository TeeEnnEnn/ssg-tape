use Scanner, Token, TokenType from "scanner.tape";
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

    fn parse_list(self, list_type: ListType) -> ParserError!AST {
        var raw_lines = self.source.split("\n");
        var lines: Array[String] = [];
        for (raw_lines) bind (line) {
            lines.push(line.strip_suffix("\r"));
        }

        var start_offset = self.peek().span.start_offset;
        var start_line = line_index_at_offset(lines, start_offset);
        if (start_line >= lines.len()) return ParserError.UnexpectedToken;

        var base_indent = leading_whitespace(lines[start_line]);
        var first_marker = marker_length(lines[start_line], base_indent, list_type);
        if (first_marker == 0) return ParserError.UnexpectedToken;

        var list_items: Array[AST] = [];
        var line_idx = start_line;
        var consumed_until = start_line;

        while (line_idx < lines.len()) {
            var line = lines[line_idx];
            if (is_blank_line(line)) break;

            var indent = leading_whitespace(line);
            var marker = marker_length(line, indent, list_type);
            if (indent != base_indent or marker == 0) break;

            var content_start = item_content_start(line, indent, marker);
            var item_lines: Array[String] = [];
            item_lines.push(line.slice(content_start, line.len()));

            var i = line_idx + 1;
            while (i < lines.len()) {
                var next_line = lines[i];

                if (is_blank_line(next_line)) {
                    var next_nonblank = i + 1;
                    while (next_nonblank < lines.len() and
                           is_blank_line(lines[next_nonblank])) {
                        next_nonblank += 1;
                    }

                    if (next_nonblank >= lines.len()) {
                        i = next_nonblank;
                        break;
                    }

                    var next_indent = leading_whitespace(lines[next_nonblank]);
                    if (next_indent > base_indent) {
                        // Blank line inside the item, e.g. before a nested list
                        // or a second paragraph.
                        item_lines.push("");
                        i = next_nonblank;
                        continue;
                    }

                    // Blank line before a sibling item or the end of the list.
                    break;
                }

                var next_indent = leading_whitespace(next_line);
                if (next_indent > base_indent) {
                    item_lines.push(dedent_line(next_line, content_start));
                    i += 1;
                    continue;
                }

                if (next_indent < base_indent) break;

                // At the same indentation: a list marker starts another item or
                // another list, and block starters end the current list item.
                if (marker_length(next_line, next_indent, list_type) > 0) break;
                if (has_any_list_marker(next_line, next_indent)) break;
                if (starts_non_list_block(next_line, next_indent)) break;

                // Lazy continuation of the item's paragraph.
                item_lines.push(dedent_line(next_line, content_start));
                i += 1;
            }

            while (item_lines.len() > 0 and
                   is_blank_line(item_lines[item_lines.len() - 1])) {
                var dropped = item_lines.pop();
            }

            var content = "\n".join(item_lines);
            var blocks = try parse_fragment_blocks(content);
            list_items.push(AST.ListItem(new { blocks = blocks }));

            line_idx = i;
            consumed_until = i;

            // Blank lines may separate sibling items of the same list.
            while (line_idx < lines.len() and is_blank_line(lines[line_idx])) {
                var next_item = line_idx + 1;
                while (next_item < lines.len() and is_blank_line(lines[next_item])) {
                    next_item += 1;
                }
                if (next_item >= lines.len()) {
                    line_idx = next_item;
                    break;
                }
                var next_indent = leading_whitespace(lines[next_item]);
                if (next_indent == base_indent and
                    marker_length(lines[next_item], next_indent, list_type) > 0) {
                    line_idx = next_item;
                } else {
                    break;
                }
            }

            if (line_idx >= lines.len() or is_blank_line(lines[line_idx])) break;
        }

        self.current = token_index_at_offset(self.tokens, self.current, line_start_offset(lines, consumed_until));

        if (list_type == ListType.Ordered) {
            return AST.OrderedList(list_items);
        }
        return AST.UnorderedList(list_items);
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
        var inner_lines: Array[String] = [];
        while (self.check(TokenType.GREATER_THAN)) {
            try self.advance(); // '>'
            if (self.check(TokenType.WHITESPACE)) {
                try self.advance(); // optional single leading space
            }
            var line = "";
            while (not self.check(TokenType.NEWLINE) and not self.check(TokenType.EOF)) {
                var tok = try self.advance();
                line ++= tok.lexeme;
            }
            inner_lines.push(line);
            if (self.check(TokenType.NEWLINE)) {
                try self.advance();
            }
        }

        // Re-scan the quoted content so block parsing (including lists) sees
        // source text whose offsets match the inner token stream.
        var inner_source = "\n".join(inner_lines);
        var scanner = new Scanner {
            source = inner_source,
            current = 0,
            start = 0,
            file_id = 0
        };
        var inner_tokens = scanner.scan() catch bind (_e) {
            return ParserError.UnexpectedToken;
        };

        var inner_parser = new Parser {
            tokens = inner_tokens,
            source = inner_source,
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

    // Detects a list marker at `idx`, optionally preceded by indentation.
    fn list_kind_at(self, idx: Int) -> ?BlockKind {
        var i = idx;
        while (i < self.tokens.len() and self.tokens[i].token_type == TokenType.WHITESPACE) {
            i += 1;
        }
        if (i + 1 >= self.tokens.len()) return nil;
        if (self.tokens[i + 1].token_type != TokenType.WHITESPACE) return nil;

        var token_type = self.tokens[i].token_type;
        if (token_type == TokenType.DASH) return BlockKind.UnorderedList;
        if (token_type == TokenType.NUMBER_DOT) return BlockKind.OrderedList;
        if (token_type == TokenType.ASTERISK_RUN and self.tokens[i].lexeme == "*") {
            return BlockKind.UnorderedList;
        }
        return nil;
    }

    // Only looks at tokens, never consumes them
    fn block_kind_at(self, idx: Int) -> BlockKind {
        if (idx >= self.tokens.len()) return BlockKind.Paragraph;
        var token_type = self.tokens[idx].token_type;

        if (token_type == TokenType.EOF) return BlockKind.Paragraph;

        var maybe_list = self.list_kind_at(idx);
        if (maybe_list) bind (kind) {
            return kind;
        }

        if (token_type == TokenType.TRIPLE_BACKTICK) return BlockKind.CodeBlock;
        if (token_type == TokenType.GREATER_THAN) return BlockKind.Blockquote;
        if (token_type == TokenType.TRIPLE_DASH) {
            var next_type = self.tokens[idx + 1].token_type;
            if (next_type == TokenType.NEWLINE or next_type == TokenType.EOF) {
                return BlockKind.Rule;
            }
            return BlockKind.Paragraph;
        }

        // Headings need a space after the hashes
        if (self.tokens[idx + 1].token_type != TokenType.WHITESPACE) return BlockKind.Paragraph;
        if (self.heading_level_at(idx) != nil) return BlockKind.Heading;

        return BlockKind.Paragraph;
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
            BlockKind.UnorderedList => give try self.parse_list(ListType.Unordered);
            BlockKind.OrderedList => give try self.parse_list(ListType.Ordered);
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

fn parse_fragment_blocks(source: String) -> ParserError!Array[AST] {
    var scanner = new Scanner {
        source = source,
        current = 0,
        start = 0,
        file_id = 0
    };
    var tokens = scanner.scan() catch bind (_e) {
        return ParserError.UnexpectedToken;
    };
    var parser = new Parser {
        tokens = tokens,
        source = source,
        current = 0
    };
    var doc = try parser.parse();
    var blocks: Array[AST] = [];
    match (doc) {
        AST.Document => bind (inner_blocks) {
            blocks = inner_blocks;
        },
        else => {
            blocks.push(doc);
        },
    };
    return blocks;
}

fn is_space_char(ch: String) -> Bool {
    return ch == " " or ch == "\t";
}

fn is_blank_line(line: String) -> Bool {
    return line.trim().is_empty();
}

fn leading_whitespace(line: String) -> Int {
    var i = 0;
    while (i < line.len() and is_space_char(line[i])) {
        i += 1;
    }
    return i;
}

fn marker_length(line: String, indent: Int, list_type: ListType) -> Int {
    if (indent >= line.len()) return 0;

    if (list_type == ListType.Unordered) {
        var ch = line[indent];
        if (ch != "-" and ch != "*") return 0;
        if (indent + 1 >= line.len()) return 0;
        if (not is_space_char(line[indent + 1])) return 0;
        return 1;
    }

    var i = indent;
    while (i < line.len() and line[i].is_digit()) {
        i += 1;
    }
    if (i == indent) return 0;
    if (i >= line.len() or line[i] != ".") return 0;
    i += 1;
    if (i >= line.len()) return 0;
    if (not is_space_char(line[i])) return 0;
    return i - indent;
}

fn has_any_list_marker(line: String, indent: Int) -> Bool {
    if (marker_length(line, indent, ListType.Unordered) > 0) return true;
    return marker_length(line, indent, ListType.Ordered) > 0;
}

fn item_content_start(line: String, indent: Int, marker_len: Int) -> Int {
    var i = indent + marker_len;
    while (i < line.len() and is_space_char(line[i])) {
        i += 1;
    }
    return i;
}

fn dedent_line(line: String, max_remove: Int) -> String {
    var i = 0;
    while (i < line.len() and i < max_remove and is_space_char(line[i])) {
        i += 1;
    }
    return line.slice(i, line.len());
}

fn starts_non_list_block(line: String, indent: Int) -> Bool {
    var rest = line.slice(indent, line.len());
    if (rest.starts_with("```") or rest.starts_with(">")) return true;
    if (rest.trim() == "---") return true;

    if (rest.starts_with("#")) {
        var i = 0;
        while (i < rest.len() and rest[i] == "#") {
            i += 1;
        }
        if (i > 0 and i <= 6 and i < rest.len() and is_space_char(rest[i])) {
            return true;
        }
    }
    return false;
}

fn line_index_at_offset(lines: Array[String], offset: Int) -> Int {
    var pos = 0;
    var i = 0;
    while (i < lines.len()) {
        var line_end = pos + lines[i].len();
        if (offset <= line_end) return i;
        pos = line_end + 1;
        i += 1;
    }
    return lines.len();
}

fn line_start_offset(lines: Array[String], target: Int) -> Int {
    var limit = target;
    if (limit > lines.len()) limit = lines.len();

    var pos = 0;
    var i = 0;
    while (i < limit) {
        pos += lines[i].len();
        if (i + 1 < lines.len()) pos += 1;
        i += 1;
    }
    return pos;
}

fn token_index_at_offset(tokens: Array[Token], start_idx: Int, offset: Int) -> Int {
    var i = start_idx;
    while (i + 1 < tokens.len() and tokens[i].span.start_offset < offset) {
        i += 1;
    }
    return i;
}
