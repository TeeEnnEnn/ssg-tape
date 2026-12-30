use Parser from "parser.tape";
use AST, HeadingLevel from "ast.tape";
use Io, StringBuilder, File, IoError from "@std/io.tape";

pub struct CodeGenerator {
    root: AST,
    output_path_name: String,

    output_file: File,

    pub fn create(root: AST, output_path_name: String) -> IoError!CodeGenerator {
        var output_file = try File.create(output_path_name);

        return new CodeGenerator {
            root = root,
            output_path_name = output_path_name,
            output_file = output_file
        };
    }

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

    pub fn generate(self) -> !Nil {
        var header_preamble =
\\<!DOCTYPE html>
\\<html lang="en">
\\<head>
\\  <meta charset="utf-8">
\\  <meta name="viewport" content="width=device-width, initial-scale=1.0">
\\  <title>Page Title</title>
\\</head>
\\<body>
\\<main>
\\
;

        var footer_preamble =
\\</main>
\\</body>
\\</html>
\\
;
        try self.output_file.write_all(header_preamble);
        self.generate_node(self.root);

        try self.output_file.write_all(footer_preamble);

    }

    pub fn generate_node(self, node: AST) -> Nil {
        match (node) {
            AST.Document => bind (blocks) {
                for (blocks) bind (block) {
                    self.generate_node(block);
                }
            },
            AST.Text => bind (string) {
                self.output_file.write_all(self.html_string_escape(string));
            },
            AST.Heading => bind (heading) {
                var heading_level = self.heading_level_to_string(heading.level);
                self.output_file.write_all(Io.fmt("<{}>", [heading_level]));
                for (heading.text) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all(Io.fmt("</{}>\n", [heading_level]));
            },
            AST.ListItem => bind (list_item) {
                self.output_file.write_all("<li>");
                for (list_item.text) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</li>\n");
            },
            AST.Paragraph => bind (text) {
                self.output_file.write_all("<p>");
                for (text) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</p>\n");
            },
            AST.UnorderedList => bind (list) {
                self.output_file.write_all("<ul>\n");
                for (list) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</ul>\n");
            },
            AST.OrderedList => bind (list) {
                self.output_file.write_all("<ol>\n");
                for (list) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</ol>\n");
            },
            AST.InlineCode => bind (string) {
                self.output_file.write_all(Io.fmt("<code>{}</code>", [  self.html_string_escape(string) ]));
            },
            AST.CodeBlock => bind (block) {
                if (block.language) bind (language) {
                    self.output_file.write_all(Io.fmt("<pre><code class=\"language-{}\">", [self.html_string_escape(language)]));
                }else {
                    self.output_file.write_all("<pre><code>");
                }
                var escaped_code = self.html_string_escape(block.text);
                self.output_file.write_all(escaped_code);
                self.output_file.write_all("</code></pre>\n");
            },
            AST.Link => bind (link) {
                self.output_file.write_all(Io.fmt("<a href=\"{}\">", [self.html_string_escape(link.link)]));
                for (link.text) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</a>");
            },
            AST.Bold => bind (bold) {
                self.output_file.write_all("<strong>");
                for (bold) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</strong>");
            },
            AST.Italic => bind (italic) {
                self.output_file.write_all("<em>");
                for (italic) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</em>");
            },
            AST.Image => bind (image) {
                self.output_file.write_all(Io.fmt("<img src=\"{}\" alt=\"{}\" />", [
                    self.html_string_escape(image.link),
                    self.html_string_escape(image.text)
                ]));
            },
            AST.HorizontalRule => {
                self.output_file.write_all("<hr>\n");
            },
            AST.Blockquote => bind (quote) {
                self.output_file.write_all("<blockquote>\n");
                for (quote) bind (inner) {
                    self.generate_node(inner);
                }
                self.output_file.write_all("</blockquote>\n");
            },
        };
    }
}
