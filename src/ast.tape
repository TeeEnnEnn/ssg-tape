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
    // list item, potentially containing paragraphs and nested blocks
    ListItem: struct {
        blocks: Array[AST],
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
