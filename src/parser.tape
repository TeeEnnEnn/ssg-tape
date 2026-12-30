use Token, TokenType from "scanner.tape";
use Io from "@std/io.tape";

pub enum HeadingLevel {
    Heading1,
    Heading2,
    Heading3,
    Heading4,
    Heading5,
    Heading6,
}

pub enum ListType {
    Ordered,
    Unordered,
}

pub enum AST {
    Document: Array[AST],
    // parsed inline
    Text: String,
    // parsed block
    Heading: struct {
         level: HeadingLevel,
         text: Array[AST],
    },
    // parsed inline
    ListItem: struct {
        text: Array[AST],
    },
    // parsed block
    Paragraph: Array[AST],
    // parsed block
    UnorderedList: Array[AST],
    // parsed block
    OrderedList: Array[AST],
    // parsed inline
    InlineCode: String,
    // parsed block
    CodeBlock: struct {
        text: String,
        language: ?String
    },
    // parsed inline
    Link: struct {
        text: Array[AST],
        link: String
    },
    // parsed inline
    Bold: Array[AST],
    // parsed inline
    Italic: Array[AST],
    // parsed inline
    Image: struct {
        text: String,
        link: String
    },
    // parsed block
    HorizontalRule,
    // parsed block
    Blockquote: Array[AST],
}

enum BlockKind {
    Heading,
    UnorderedList,
    OrderedList,
    CodeBlock,
    Rule,
    Paragraph,
}

pub error ParserError {
    UnexpectedToken,
    UnexpectedEof,
}

pub struct Parser {
    // The entire token stream
    tokens: Array[Token],
    // The orginal source code
    source: String,
    // The current token index
    current: Int,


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
        var inlines: Array[AST] = [];
        while (not self.check(TokenType.NEWLINE) and not self.check(TokenType.EOF)) {
            var inline = try self.parse_inline();
            inlines.push(inline);
        }
        var ast = AST.Heading(new { level = heading_level, text = inlines });
        return ast;
    }

    fn parse_list_items(self, token_type: TokenType) -> ParserError!Array[AST] {
        var list_items: Array[AST] = [];
        while (self.check(token_type) and self.check_next(TokenType.WHITESPACE)) {
            try self.advance(); // the token_type
            try self.advance(); // the whitespace
            var inlines: Array[AST] = [];
            while (not self.check(TokenType.NEWLINE) and not self.check(TokenType.EOF)) {
                var inline = try self.parse_inline();
                inlines.push(inline);
            }
            var list_item = AST.ListItem(new { text = inlines });
            list_items.push(list_item);
            if (self.check(TokenType.EOF)) { break; }
            if (self.check(TokenType.NEWLINE)) { self.advance(); } // go to the next line
        }
        return list_items;
    }

    fn parse_list(self, token_type: TokenType, list_type: ListType) -> ParserError!AST {
        var list_items = try self.parse_list_items(token_type);

        if (list_type == ListType.Ordered) {
            return AST.OrderedList(list_items);
        } else if (list_type == ListType.Unordered){
            return AST.UnorderedList(list_items);
        }else {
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
        while (not self.check(TokenType.EOF) and not self.check(TokenType.TRIPLE_BACKTICK)) {
            try self.advance();
        }
        if (self.check(TokenType.EOF)) return ParserError.UnexpectedEof;
        var end = self.current;
        var final_string = self.source.slice(
            self.tokens[start].span.start_offset,
            self.tokens[end].span.start_offset
        );
        try self.advance(); // consume the final fence
        var code_block = AST.CodeBlock(new {text = final_string, language = language});
        return code_block;

    }

    fn heading_level(self) -> ?HeadingLevel {
        return match (self.peek().token_type) {
            TokenType.ONE_HASH => give HeadingLevel.Heading1;
            TokenType.TWO_HASH => give HeadingLevel.Heading2;
            TokenType.THREE_HASH => give HeadingLevel.Heading3;
            TokenType.FOUR_HASH => give HeadingLevel.Heading4;
            TokenType.FIVE_HASH => give HeadingLevel.Heading5;
            TokenType.SIX_HASH => give HeadingLevel.Heading6;
            else => give nil;
        };
    }

    // Only looks at tokens, never consumes them
    fn block_kind(self) -> BlockKind {
        var token_type = self.peek().token_type;

        if (token_type == TokenType.EOF) return BlockKind.Paragraph;
        if (token_type == TokenType.TRIPLE_BACKTICK) return BlockKind.CodeBlock;
        if (token_type == TokenType.TRIPLE_DASH) {
            if (self.check_next(TokenType.NEWLINE) or self.check_next(TokenType.EOF)) {
                return BlockKind.Rule;
            }
            return BlockKind.Paragraph;
        }

        // Headings and list markers need a space after them
        if (not self.check_next(TokenType.WHITESPACE)) return BlockKind.Paragraph;
        if (self.heading_level() != nil) return BlockKind.Heading;

        return match (token_type) {
            TokenType.DASH => give BlockKind.UnorderedList;
            TokenType.ASTERISK => give BlockKind.UnorderedList;
            TokenType.NUMBER_DOT => give BlockKind.OrderedList;
            else => give BlockKind.Paragraph;
        };
    }

    fn parse_paragraph(self) -> ParserError!AST {
        var inlines: Array[AST] = [];
        while (not self.check(TokenType.EOF)) {
            if (self.check(TokenType.NEWLINE)) {
                try self.advance();
                // A blank line, end of file or new block ends the paragraph
                if (self.check(TokenType.NEWLINE) or self.check(TokenType.EOF)) break;
                if (self.block_kind() != BlockKind.Paragraph) break;
                inlines.push(AST.Text(" "));
            } else {
                inlines.push(try self.parse_inline());
            }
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
            BlockKind.Paragraph => give try self.parse_paragraph();
        };
    }

    pub fn parse_inline(self) -> ParserError!AST {
        // TODO: implement
        try self.advance();
        return AST.Text(self.tokens[self.current - 1].lexeme);
    }
}
