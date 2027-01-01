/// Helpers for resolving Markdown links and mapping content paths to routes.

/// Normalize a configured base URL/path prefix so it has no trailing slash.
/// Returns an empty string for root deployments.
pub fn base_prefix(base_url: String) -> String {
    var prefix = base_url.trim();
    while (prefix.len() > 1 and prefix.ends_with("/")) {
        prefix = prefix.slice(0, prefix.len() - 1);
    }
    if (prefix == "/") return "";
    if (not prefix.is_empty() and not prefix.starts_with("/") and not prefix.contains("://")) {
        prefix = "/" ++ prefix;
    }
    return prefix;
}

/// Prefix a root-relative URL with the site base URL/path.
/// External, protocol-relative, and non-root-relative paths are unchanged.
pub fn with_base_url(base_url: String, path: String) -> String {
    if (path.is_empty()) return path;
    if (not path.starts_with("/")) return path;
    if (path.starts_with("//")) return path;

    var prefix = base_prefix(base_url);
    if (prefix.is_empty()) return path;
    return prefix ++ path;
}

/// Convert a content-relative Markdown path (e.g. `guide/intro.md`) to its
/// generated URL.
pub fn route_url(content_rel: String) -> String {
    if (content_rel == "index.md") return "/";
    if (content_rel.ends_with("/index.md")) {
        return "/" ++ content_rel.strip_suffix("index.md");
    }
    return "/" ++ content_rel.strip_suffix(".md") ++ "/";
}

/// Whether `link` is a local link to a Markdown page.
pub fn is_internal_markdown_link(link: String) -> Bool {
    var cut = suffix_start(link);
    var path = link.slice(0, cut);
    if (should_skip(path)) return false;
    return path.ends_with(".md");
}

/// Resolve an internal Markdown link from `source_rel` to its target page path
/// relative to the content directory. Returns nil if the path escapes the
/// content root.
pub fn resolve_markdown_link(source_rel: String, link: String) -> ?String {
    var cut = suffix_start(link);
    var path = link.slice(0, cut);
    return resolve_target(source_rel, path);
}

/// Resolve a Markdown link or image found on `source_rel` to its generated URL.
///
/// `.md` links are mapped to page routes. Other relative paths (images, styles,
/// downloads, etc.) are resolved relative to the source Markdown file and
/// emitted as root-relative URLs so they survive pretty-route nesting and
/// `base_url` prefixing. External links, anchors, queries, and paths escaping
/// the content root are left untouched.
pub fn rewrite_link(source_rel: String, link: String) -> String {
    var cut = suffix_start(link);
    var path = link.slice(0, cut);
    var suffix = link.slice(cut, link.len());

    if (should_skip(path)) return link;

    var target = resolve_target(source_rel, path);
    if (target == nil) return link;

    var rel = target orelse "";
    if (path.ends_with(".md")) {
        return route_url(rel) ++ suffix;
    }
    return "/" ++ rel ++ suffix;
}

/// Whether a Markdown link should be left as-is.
fn should_skip(path: String) -> Bool {
    if (path.is_empty()) return true;
    if (path.starts_with("#") or path.starts_with("?")) return true;
    if (path.starts_with("//")) return true;
    if (path.contains("://")) return true;
    if (path.starts_with("mailto:")) return true;
    if (path.starts_with("tel:")) return true;
    if (path.starts_with("data:")) return true;
    if (path.starts_with("javascript:")) return true;
    return false;
}

/// Index where the path ends and the `?query` / `#fragment` suffix begins.
fn suffix_start(link: String) -> Int {
    var cut = link.len();

    var hash = link.index_of("#");
    if (hash) bind (i) {
        if (i < cut) cut = i;
    }

    var query = link.index_of("?");
    if (query) bind (i) {
        if (i < cut) cut = i;
    }

    return cut;
}

/// Normalize `path` against the directory containing `source_rel`, returning
/// a content-relative path. Returns nil if the path escapes the content root.
fn resolve_target(source_rel: String, path: String) -> ?String {
    var combined = "";
    if (path.starts_with("/")) {
        combined = path.strip_prefix("/");
    } else {
        var dir = source_dir(source_rel);
        if (dir.is_empty()) {
            combined = path;
        } else {
            combined = dir ++ "/" ++ path;
        }
    }

    var stack: Array[String] = [];
    for (combined.split("/")) bind (segment) {
        if (segment.is_empty() or segment == ".") continue;
        if (segment == "..") {
            if (stack.len() == 0) return nil;
            var popped = stack.pop();
        } else {
            stack.push(segment);
        }
    }

    if (stack.len() == 0) return nil;
    return "/".join(stack);
}

fn source_dir(source_rel: String) -> String {
    var slash = source_rel.last_index_of("/");
    if (slash) bind (i) {
        return source_rel.slice(0, i);
    }
    return "";
}
