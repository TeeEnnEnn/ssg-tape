use AST, HeadingLevel from "ast.tape";
use Io, StringBuilder from "@std/io.tape";
use rewrite_link, with_base_url from "links.tape";

pub struct HtmlRenderer {
    buf: StringBuilder,
    source_rel: ?String,
    base_url: String,

    pub fn render(node: AST) -> String {
        var r = new HtmlRenderer {
            buf = StringBuilder.create(),
            source_rel = nil,
            base_url = ""
        };
        r.render_node(node);
        return r.buf.to_string();
    }

    pub fn render_page(node: AST, source_rel: String, base_url: String) -> String {
        var r = new HtmlRenderer {
            buf = StringBuilder.create(),
            source_rel = source_rel,
            base_url = base_url
        };
        r.render_node(node);
        return r.buf.to_string();
    }

    fn heading_tag(self, level: HeadingLevel) -> String {
        return match (level) {
            HeadingLevel.Heading1 => give "h1";
            HeadingLevel.Heading2 => give "h2";
            HeadingLevel.Heading3 => give "h3";
            HeadingLevel.Heading4 => give "h4";
            HeadingLevel.Heading5 => give "h5";
            HeadingLevel.Heading6 => give "h6";
        };
    }

    fn escape(self, s: String) -> String {
        var sb = StringBuilder.create();
        for (s) bind (ch) {
            var esc = match (ch) {
                "&" => give "&amp;";
                "<" => give "&lt;";
                ">" => give "&gt;";
                "\"" => give "&quot;";
                "'" => give "&#39;";
                else => give ch;
            };
            sb = sb.append(esc);
        }
        return sb.to_string();
    }

    fn plain_text(self, nodes: Array[AST]) -> String {
        var sb = StringBuilder.create();
        for (nodes) bind (n) {
            match (n) {
                AST.Text => bind (s) { sb = sb.append(s); },
                AST.InlineCode => bind (s) { sb = sb.append(s); },
                AST.Bold => bind (inner) { sb = sb.append(self.plain_text(inner)); },
                AST.Italic => bind (inner) { sb = sb.append(self.plain_text(inner)); },
                AST.Link => bind (l) { sb = sb.append(self.plain_text(l.text)); },
                else => {},
            };
        }
        return sb.to_string();
    }

    fn slugify(self, text: String) -> String {
        var lower = text.to_lower();
        var sb = StringBuilder.create();
        var prev_dash = false;
        for (lower) bind (ch) {
            if (ch.is_alphanum()) {
                sb = sb.append(ch);
                prev_dash = false;
            } else if (not prev_dash and sb.len() > 0) {
                sb = sb.append("-");
                prev_dash = true;
            }
        }
        return sb.to_string().strip_suffix("-");
    }

    fn write(self, s: String) -> Nil {
        self.buf = self.buf.append(s);
    }

    fn render_node(self, node: AST) -> Nil {
        match (node) {
            AST.Document => bind (blocks) {
                for (blocks) bind (block) {
                    self.render_node(block);
                }
            },
            AST.Text => bind (s) {
                self.write(self.escape(s));
            },
            AST.Heading => bind (h) {
                var tag = self.heading_tag(h.level);
                var id = self.slugify(self.plain_text(h.text));
                self.write(Io.fmt("<{} id=\"{}\">", [tag, id]));
                for (h.text) bind (inner) {
                    self.render_node(inner);
                }
                self.write(Io.fmt("</{}>\n", [tag]));
            },
            AST.ListItem => bind (item) {
                self.write("<li>");
                var paragraph_count = 0;
                for (item.blocks) bind (block) {
                    match (block) {
                        AST.Paragraph => bind (inlines) {
                            paragraph_count += 1;
                            if (paragraph_count > 1) self.write("\n");
                            for (inlines) bind (inner) {
                                self.render_node(inner);
                            }
                        },
                        else => {
                            self.write("\n");
                            self.render_node(block);
                        },
                    };
                }
                self.write("</li>\n");
            },
            AST.Paragraph => bind (inlines) {
                self.write("<p>");
                for (inlines) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</p>\n");
            },
            AST.UnorderedList => bind (items) {
                self.write("<ul>\n");
                for (items) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</ul>\n");
            },
            AST.OrderedList => bind (items) {
                self.write("<ol>\n");
                for (items) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</ol>\n");
            },
            AST.InlineCode => bind (s) {
                self.write(Io.fmt("<code>{}</code>", [self.escape(s)]));
            },
            AST.CodeBlock => bind (block) {
                if (block.language) bind (lang) {
                    self.write(Io.fmt("<pre><code class=\"language-{}\">", [self.escape(lang)]));
                } else {
                    self.write("<pre><code>");
                }
                self.write(self.escape(block.text));
                self.write("</code></pre>\n");
            },
            AST.Link => bind (link) {
                var href = link.link;
                var source = self.source_rel;
                if (source) bind (rel) {
                    href = rewrite_link(rel, href);
                }
                href = with_base_url(self.base_url, href);
                self.write(Io.fmt("<a href=\"{}\">", [self.escape(href)]));
                for (link.text) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</a>");
            },
            AST.Bold => bind (inlines) {
                self.write("<strong>");
                for (inlines) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</strong>");
            },
            AST.Italic => bind (inlines) {
                self.write("<em>");
                for (inlines) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</em>");
            },
            AST.Image => bind (img) {
                var src = img.link;
                var source = self.source_rel;
                if (source) bind (rel) {
                    src = rewrite_link(rel, src);
                }
                src = with_base_url(self.base_url, src);
                self.write(Io.fmt("<img src=\"{}\" alt=\"{}\" />", [
                    self.escape(src),
                    self.escape(img.text)
                ]));
            },
            AST.HorizontalRule => {
                self.write("<hr>\n");
            },
            AST.Blockquote => bind (blocks) {
                self.write("<blockquote>\n");
                for (blocks) bind (inner) {
                    self.render_node(inner);
                }
                self.write("</blockquote>\n");
            },
        };
    }
}
