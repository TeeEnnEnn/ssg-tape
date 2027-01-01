pub struct PageMeta {
    pub title: String,
    pub layout: String,
    pub section: String,
    pub order: Int,
    pub draft: Bool,
}

pub struct FrontmatterResult {
    pub meta: PageMeta,
    pub body: String,
}

pub struct Frontmatter {
    pub fn parse(raw_source: String, default_title: String) -> FrontmatterResult {
        var source = raw_source.replace("\r\n", "\n");
        var meta = new PageMeta {
            title = default_title,
            layout = "docs",
            section = "Docs",
            order = 9999,
            draft = false
        };

        if (not source.starts_with("---\n")) {
            return new FrontmatterResult { meta = meta, body = source };
        }

        var rest = source.slice(4, source.len());
        var end_idx = rest.index_of("\n---");
        if (end_idx == nil) {
            return new FrontmatterResult { meta = meta, body = source };
        }

        var close = end_idx orelse 0;
        var header = rest.slice(0, close);
        var body = rest.slice(close + 4, rest.len()).trim_start();

        var lines = header.split("\n");
        for (lines) bind (line) {
            var trimmed = line.trim();
            if (trimmed.is_empty() or trimmed.starts_with("#")) continue;

            var colon = trimmed.index_of(":");
            if (colon) bind (c) {
                var key = trimmed.slice(0, c).trim();
                var val = trimmed.slice(c + 1, trimmed.len()).trim();
                if (val.starts_with("\"") and val.ends_with("\"") and val.len() >= 2) {
                    val = val.slice(1, val.len() - 1);
                }

                match (key) {
                    "title" => { meta.title = val; },
                    "layout" => { meta.layout = val; },
                    "section" => { meta.section = val; },
                    "order" => { meta.order = val.to_int() orelse 9999; },
                    "draft" => { meta.draft = (val == "true"); },
                    else => {},
                };
            }
        }

        return new FrontmatterResult { meta = meta, body = body };
    }
}
