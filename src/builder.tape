use Dir, File, Io, IoError, StringBuilder, read_file, write_file from "@std/io.tape";
use Scanner from "scanner.tape";
use Parser from "parser.tape";
use HtmlRenderer from "html_renderer.tape";
use Frontmatter, PageMeta from "frontmatter.tape";
use route_url as route_for_rel, base_prefix, with_base_url from "links.tape";

pub error BuildError {
    IoFailed,
    ParseFailed,
}

pub struct SiteConfig {
    pub site_title: String,
    pub base_url: String,
    pub content_dir: String,
    pub layouts_dir: String,
    pub static_dir: String,
    pub output_dir: String
}

struct Page {
    pub meta: PageMeta,
    pub url: String,
    pub output_path: String,
    pub body_html: String
}

pub struct Builder {
    config: SiteConfig,
    layout_cache: Table[String, String],

    pub fn create(config: SiteConfig) -> Builder {
        return new Builder {
            config = config,
            layout_cache = {}
        };
    }

    pub fn build(self) -> BuildError!Nil {
        // 1. Clean and recreate output directory
        if (Dir.exists(self.config.output_dir)) {
            Dir.remove_all(self.config.output_dir) catch bind (_e) {
                return BuildError.IoFailed;
            };
        }
        Dir.create_all(self.config.output_dir) catch bind (_e) {
            return BuildError.IoFailed;
        };

        // 2. Copy content assets (images, styles, downloads, etc.) and static files
        if (Dir.exists(self.config.content_dir)) {
            try self.copy_tree(self.config.content_dir, true);
        }
        if (Dir.exists(self.config.static_dir)) {
            try self.copy_tree(self.config.static_dir, false);
        }

        // 3. Pass 1: Read & compile all Markdown pages
        var pages = try self.parse_all_pages();

        // 4. Sort docs pages for sidebar ordering
        var doc_pages: Array[Page] = [];
        for (pages) bind (p) {
            if (p.meta.layout == "docs") {
                doc_pages.push(p);
            }
        }
        doc_pages.sort_by(fn(a: Page, b: Page) -> Int {
            return a.meta.order - b.meta.order;
        });

        // 5. Pass 2: Wrap each page in its layout and write HTML
        for (pages) bind (page) {
            var layout_html = try self.load_layout(page.meta.layout);
            var sidebar_html = self.render_sidebar(doc_pages, page.url);

            var full_html = layout_html
                .replace("{{ site_title }}", self.config.site_title)
                .replace("{{ base_url }}", base_prefix(self.config.base_url))
                .replace("{{ title }}", page.meta.title)
                .replace("{{ sidebar }}", sidebar_html)
                .replace("{{ content }}", page.body_html);

            var parent = self.parent_dir(page.output_path);
            Dir.create_all(parent) catch bind (_e) {
                return BuildError.IoFailed;
            };
            write_file(page.output_path, full_html) catch bind (_e) {
                Io.eprintln("Failed to write: " ++ page.output_path);
                return BuildError.IoFailed;
            };
        }

        Io.printfln("Built {} pages into {}", [
            Io.int_to_str(pages.len()),
            self.config.output_dir
        ]);
    }

    fn copy_tree(self, source_dir: String, skip_markdown: Bool) -> BuildError!Nil {
        var entries = Dir.walk(source_dir) catch bind (_e) {
            Io.eprintln("Could not walk directory: " ++ source_dir);
            return BuildError.IoFailed;
        };
        for (entries) bind (entry) {
            var src = entry.replace("\\", "/");
            if (not Dir.is_file(src)) continue;
            if (skip_markdown and src.ends_with(".md")) continue;

            var rel = self.rel_path(source_dir, src);
            var dst = self.join_path(self.config.output_dir, rel);
            Dir.create_all(self.parent_dir(dst)) catch bind (_e) {
                return BuildError.IoFailed;
            };
            File.copy(src, dst) catch bind (_e) {
                Io.eprintln("Failed to copy asset: " ++ src);
                return BuildError.IoFailed;
            };
        }
    }

    fn parse_all_pages(self) -> BuildError!Array[Page] {
        var entries = Dir.walk(self.config.content_dir) catch bind (_e) {
            Io.eprintln("Could not walk content dir: " ++ self.config.content_dir);
            return BuildError.IoFailed;
        };

        var pages: Array[Page] = [];
        for (entries) bind (entry) {
            var src = entry.replace("\\", "/");
            if (not Dir.is_file(src) or not src.ends_with(".md")) continue;

            var raw = read_file(src) catch bind (_e) {
                Io.eprintln("Failed to read: " ++ src);
                return BuildError.IoFailed;
            };

            var rel = self.rel_path(self.config.content_dir, src);
            var stem = self.file_stem(rel);
            var fm = Frontmatter.parse(raw, stem);
            if (fm.meta.draft) continue;

            var scanner = new Scanner {
                source = fm.body,
                current = 0,
                start = 0,
                file_id = 0
            };
            var tokens = scanner.scan() catch bind (_e) {
                Io.eprintln("Scanner error in: " ++ src);
                return BuildError.ParseFailed;
            };
            var parser = new Parser {
                tokens = tokens,
                source = fm.body,
                current = 0
            };
            var ast = parser.parse() catch bind (_e) {
                Io.eprintln("Parser error in: " ++ src);
                return BuildError.ParseFailed;
            };

            var body_html = HtmlRenderer.render_page(ast, rel, self.config.base_url);
            var url = self.route_url(rel);
            var out_path = self.route_output_path(rel);

            pages.push(new Page {
                meta = fm.meta,
                url = url,
                output_path = out_path,
                body_html = body_html
            });
        }
        return pages;
    }

    fn load_layout(self, layout_name: String) -> BuildError!String {
        var cached = self.layout_cache.get(layout_name);
        if (cached) bind (html) {
            return html;
        }
        var path = self.join_path(self.config.layouts_dir, layout_name ++ ".html");
        var html = read_file(path) catch bind (_e) {
            Io.eprintln("Missing layout: " ++ path);
            return BuildError.IoFailed;
        };
        self.layout_cache.set(layout_name, html);
        return html;
    }

    fn render_sidebar(self, doc_pages: Array[Page], current_url: String) -> String {
        // Collect unique sections in order of first appearance
        var sections: Array[String] = [];
        for (doc_pages) bind (p) {
            if (not sections.contains(p.meta.section)) {
                sections.push(p.meta.section);
            }
        }

        var sb = StringBuilder.create().append("<nav class=\"sidebar\">\n");
        for (sections) bind (sec) {
            sb = sb.append_fmt("  <h3>{}</h3>\n  <ul>\n", [sec]);
            for (doc_pages) bind (p) {
                if (p.meta.section != sec) continue;
                var cls = "";
                if (p.url == current_url) {
                    cls = " class=\"active\"";
                }
                var href = with_base_url(self.config.base_url, p.url);
                sb = sb.append_fmt("    <li><a href=\"{}\"{}>{}</a></li>\n", [
                    href,
                    cls,
                    p.meta.title
                ]);
            }
            sb = sb.append("  </ul>\n");
        }
        sb = sb.append("</nav>\n");
        return sb.to_string();
    }

    fn rel_path(self, base_dir: String, full_path: String) -> String {
        var clean_base = base_dir.replace("\\", "/").strip_suffix("/");
        if (full_path.starts_with(clean_base ++ "/")) {
            return full_path.slice(clean_base.len() + 1, full_path.len());
        }
        return full_path;
    }

    fn join_path(self, a: String, b: String) -> String {
        return a.strip_suffix("/") ++ "/" ++ b.strip_prefix("/");
    }

    fn parent_dir(self, path: String) -> String {
        var idx = path.last_index_of("/");
        if (idx) bind (i) {
            if (i == 0) return "/";
            return path.slice(0, i);
        }
        return ".";
    }

    fn file_stem(self, rel: String) -> String {
        var name = rel;
        var slash = rel.last_index_of("/");
        if (slash) bind (i) {
            name = rel.slice(i + 1, rel.len());
        }
        return name.strip_suffix(".md");
    }

    fn route_url(self, rel: String) -> String {
        return route_for_rel(rel);
    }

    fn route_output_path(self, rel: String) -> String {
        if (rel == "index.md" or rel.ends_with("/index.md")) {
            return self.join_path(self.config.output_dir, rel.strip_suffix(".md") ++ ".html");
        }
        return self.join_path(self.config.output_dir, rel.strip_suffix(".md") ++ "/index.html");
    }
}
