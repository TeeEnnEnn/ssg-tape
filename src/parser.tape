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

    pub fn match_token(self, expected: TokenType) -> ParserError!Bool {
        if (not self.check(expected)) return false;
        try self.advance();
        return true;
    }


    pub fn parse(self) -> ParserError!AST {
        const asts: Array[AST] = [];
        while (not self.check(TokenType.EOF)) {
            while (try self.match_token(TokenType.NEWLINE));
            if (self.check(TokenType.EOF)) break;
            asts.push(try self.parse_block());
        }
        return AST.Document(asts);
    }

    fn parse_heading(self, heading_level: HeadingLevel) -> ParserError!AST {
        // the hash has already been parsed
        try self.consume(TokenType.WHITESPACE, "Expected whitespace between hashes '##...' and heading text");
        var inlines: Array[AST] = [];
        while (not try self.check(TokenType.NEWLINE)) {
            var inline = self.parse_inline();
            inlines.push(inline);
        }
        var ast = AST.Heading(new { level = HeadingLevel.Heading1, text = inlines });
        return ast;
    }

    pub fn parse_block(self) -> ParserError!AST {
        if (try self.match_token(TokenType.ONE_HASH)) {
            return parse_heading(HeadingLevel.Heading1);
        } else if (try self.match_token(TokenType.TWO_HASH)) {
            return parse_heading(HeadingLevel.Heading2);
        } else if (try self.match_token(TokenType.THREE_HASH)) {
            return parse_heading(HeadingLevel.Heading3);
        } else if (try self.match_token(TokenType.FOUR_HASH)) {
            return parse_heading(HeadingLevel.Heading4);
        } else if (try self.match_token(TokenType.FIVE_HASH)) {
            return parse_heading(HeadingLevel.Heading5);
        } else if (try self.match_token(TokenType.SIX_HASH)) {
            return parse_heading(HeadingLevel.Heading6);
        }
        return AST.HorizontalRule;
    }

    pub fn parse_inline(self) -> ParserError!AST {
        // TODO: implement
        return AST.HorizontalRule;
    }
}
