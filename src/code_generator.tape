use Parser from "parser.tape";
use AST, HeadingLevel from "ast.tape";
use Io, StringBuilder from "@std/io.tape";

pub struct CodeGenerator {
    pub root: AST,

    fn heading_level_to_string(self, heading_level: HeadingLevel) -> String {
        return match (heading_level) {
            HeadingLevel.Heading1 => give "h1";
            HeadingLevel.Heading2 => give "h2";
            HeadingLevel.Heading3 => give "h3";
            HeadingLevel.Heading4 => give "h4";
            HeadingLevel.Heading5 => give "h5";
            HeadingLevel.Heading6 => give "h6";
        };
    }

    fn html_string_escape(self, string: String) -> String {
        var string_builder = StringBuilder.create();
        for (string) bind (s) {
            var escaped = match (s) {
                "&" => give "&amp;";
                "<" => give "&lt;";
                ">" => give "&gt;";
                "\"" => give "&quot;";
                "'" => give "&#39;";
                else => give s;
            };
            string_builder = string_builder.append(escaped);
        }
        return string_builder.to_string();
    }

    pub fn generate(self) -> Nil {
        self.generate_node(self.root);
    }

    pub fn generate_node(self, node: AST) -> Nil {
        match (node) {
            AST.Document => bind (blocks) {
                for (blocks) bind (block) {
                    self.generate_node(block);
                }
            },
            AST.Text => bind (string) {
                Io.print(self.html_string_escape(string));
            },
            AST.Heading => bind (heading) {
                var heading_level = self.heading_level_to_string(heading.level);
                Io.printf("<{}>", [heading_level]);
                for (heading.text) bind (inner) {
                    self.generate_node(inner);
                }
                Io.printfln("</{}>", [heading_level]);
            },
            AST.ListItem => bind (list_item) {
                Io.print("<li>");
                for (list_item.text) bind (inner) {
                    self.generate_node(inner);
                }
                Io.println("</li>");
            },
            AST.Paragraph => bind (text) {
                Io.print("<p>");
                for (text) bind (inner) {
                    self.generate_node(inner);
                }
                Io.println("</p>");
            },
            AST.UnorderedList => bind (list) {
                Io.println("<ul>");
                for (list) bind (inner) {
                    self.generate_node(inner);
                }
                Io.println("</ul>");
            },
            AST.OrderedList => bind (list) {
                Io.println("<ol>");
                for (list) bind (inner) {
                    self.generate_node(inner);
                }
                Io.println("</ol>");
            },
            AST.InlineCode => bind (string) {
                Io.printf("<code>{}</code>", [  self.html_string_escape(string) ]);
            },
            AST.CodeBlock => bind (block) {
                if (block.language) bind (language) {
                    Io.printf("<pre><code class=\"language-{}\">", [self.html_string_escape(language)]);
                }else {
                    Io.print("<pre><code>");
                }
                var escaped_code = self.html_string_escape(block.text);
                Io.print(escaped_code);
                Io.println("</code></pre>");
            },
            AST.Link => bind (link) {
                Io.printf("<a href=\"{}\">", [self.html_string_escape(link.link)]);
                for (link.text) bind (inner) {
                    self.generate_node(inner);
                }
                Io.print("</a>");
            },
            AST.Bold => bind (bold) {
                Io.print("<strong>");
                for (bold) bind (inner) {
                    self.generate_node(inner);
                }
                Io.print("</strong>");
            },
            AST.Italic => bind (italic) {
                Io.print("<em>");
                for (italic) bind (inner) {
                    self.generate_node(inner);
                }
                Io.print("</em>");
            },
            AST.Image => bind (image) {
                Io.printf("<img src=\"{}\" alt=\"{}\" />", [
                    self.html_string_escape(image.link),
                    self.html_string_escape(image.text)
                ]);
            },
            AST.HorizontalRule => {
                Io.println("<hr>");
            },
            AST.Blockquote => bind (quote) {
                Io.println("<blockquote>");
                for (quote) bind (inner) {
                    self.generate_node(inner);
                }
                Io.println("</blockquote>");
            },
        };
    }
}
