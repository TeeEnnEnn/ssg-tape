use Io, Dir, write_file from "@std/io.tape";
use Path from "@std/path.tape";
use Builder, SiteConfig from "builder.tape";
use CONFIG_FILE, parse_config, parse_config_file from "config_parser.tape";

pub const VERSION = "0.1.0";
const DEFAULT_PROJECT = "docs-site";

const DEFAULT_LAYOUT =
\\<!doctype html>
\\<html lang="en">
\\<head>
\\  <meta charset="utf-8">
\\  <meta name="viewport" content="width=device-width, initial-scale=1">
\\  <title>{{ title }} · {{ site_title }}</title>
\\  <link rel="stylesheet" href="{{ base_url }}/style.css">
\\</head>
\\<body>
\\  <aside class="sidebar-wrap">
\\    <a class="brand" href="{{ base_url }}/">{{ site_title }}</a>
\\    {{ sidebar }}
\\  </aside>
\\  <main class="content">
\\    <article>
\\      {{ content }}
\\    </article>
\\  </main>
\\</body>
\\</html>
;

const DEFAULT_STYLE =
\\:root {
\\  --bg: #ffffff;
\\  --fg: #1f2937;
\\  --muted: #6b7280;
\\  --border: #e5e7eb;
\\  --accent: #2563eb;
\\  --code-bg: #f3f4f6;
\\  --sidebar-bg: #f9fafb;
\\}
\\
\\* { box-sizing: border-box; }
\\
\\body {
\\  margin: 0;
\\  font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
\\  color: var(--fg);
\\  line-height: 1.65;
\\  display: flex;
\\  min-height: 100vh;
\\}
\\
\\a { color: var(--accent); }
\\
\\.sidebar-wrap {
\\  width: 280px;
\\  flex-shrink: 0;
\\  background: var(--sidebar-bg);
\\  border-right: 1px solid var(--border);
\\  padding: 1.5rem 1rem;
\\  position: sticky;
\\  top: 0;
\\  height: 100vh;
\\  overflow-y: auto;
\\}
\\
\\.brand {
\\  display: block;
\\  font-weight: 700;
\\  font-size: 1.15rem;
\\  text-decoration: none;
\\  color: var(--fg);
\\  margin-bottom: 1.5rem;
\\}
\\
\\.sidebar h3 {
\\  font-size: 0.75rem;
\\  text-transform: uppercase;
\\  letter-spacing: 0.08em;
\\  color: var(--muted);
\\  margin: 1.25rem 0 0.5rem;
\\}
\\
\\.sidebar ul {
\\  list-style: none;
\\  margin: 0;
\\  padding: 0;
\\}
\\
\\.sidebar li { margin: 0.2rem 0; }
\\
\\.sidebar a {
\\  display: block;
\\  padding: 0.35rem 0.6rem;
\\  border-radius: 6px;
\\  text-decoration: none;
\\  color: var(--fg);
\\}
\\
\\.sidebar a:hover { background: #eef2ff; }
\\.sidebar a.active {
\\  background: #dbeafe;
\\  color: var(--accent);
\\  font-weight: 600;
\\}
\\
\\.content {
\\  flex: 1;
\\  min-width: 0;
\\  padding: 2.5rem 3rem;
\\  max-width: 900px;
\\}
\\
\\pre {
\\  background: var(--code-bg);
\\  padding: 1rem;
\\  border-radius: 8px;
\\  overflow-x: auto;
\\}
\\
\\code {
\\  background: var(--code-bg);
\\  padding: 0.15rem 0.35rem;
\\  border-radius: 4px;
\\  font-size: 0.9em;
\\}
\\
\\pre code { padding: 0; background: transparent; }
\\
\\blockquote {
\\  border-left: 4px solid var(--accent);
\\  margin-left: 0;
\\  padding-left: 1rem;
\\  color: var(--muted);
\\}
\\
\\@media (max-width: 800px) {
\\  body { display: block; }
\\  .sidebar-wrap {
\\    width: 100%;
\\    height: auto;
\\    position: static;
\\    border-right: 0;
\\    border-bottom: 1px solid var(--border);
\\  }
\\  .content { padding: 1.5rem; }
\\}
;

const DEFAULT_INDEX =
\\---
\\title: Home
\\layout: docs
\\section: Overview
\\order: 0
\\---
\\
\\# Welcome
\\
\\This documentation site was generated with **ssg_tape**.
\\
\\- Edit pages under `content/`
\\- Adjust the layout in `layouts/docs.html`
\\- Configure the site in `site.conf`
;

const DEFAULT_GUIDE =
\\---
\\title: Getting Started
\\layout: docs
\\section: Guides
\\order: 1
\\---
\\
\\# Getting Started
\\
\\Create new pages with the CLI:
\\
\\```bash
\\ssg new guide/my-page
\\```
\\
\\Then rebuild the site:
\\
\\```bash
\\ssg build
\\```
;

pub fn run(args: Array[String]) -> Int {
    if (args.is_empty()) {
        print_help();
        return 1;
    }

    var command = args[0];
    var rest: Array[String] = [];
    if (args.len() > 1) {
        rest = args.slice(1, args.len());
    }

    return match (command) {
        "init" => give cmd_init(rest);,
        "build" => give cmd_build(rest);,
        "new" => give cmd_new(rest);,
        "clean" => give cmd_clean(rest);,
        "help" => give cmd_help(rest);,
        "-h" => give cmd_help(rest);,
        "--help" => give cmd_help(rest);,
        "version" => give cmd_version();,
        "-v" => give cmd_version();,
        "--version" => give cmd_version();,
        else => {
            Io.eprintln("Unknown command: " ++ command);
            Io.eprintln("");
            print_help();
            give 1;
        },
    };
}

fn cmd_version() -> Int {
    Io.println("ssg_tape " ++ VERSION);
    return 0;
}

fn cmd_help(args: Array[String]) -> Int {
    if (args.is_empty()) {
        print_help();
        return 0;
    }
    if (args.len() > 1) {
        Io.eprintln("Usage: ssg help [command]");
        return 1;
    }

    var command = args[0];
    match (command) {
        "init" => {
            Io.println("Usage: ssg init [dir]");
            Io.println("");
            Io.println("Create a new documentation site in [dir] (default: docs-site).");
        },
        "build" => {
            Io.println("Usage: ssg build [dir]");
            Io.println("");
            Io.println("Build the site in [dir] (default: current directory).");
        },
        "new" => {
            Io.println("Usage: ssg new <path> [title]");
            Io.println("");
            Io.println("Create a new Markdown page under the configured content directory.");
        },
        "clean" => {
            Io.println("Usage: ssg clean [dir]");
            Io.println("");
            Io.println("Delete the generated output directory for the site in [dir].");
        },
        "help" => {
            Io.println("Usage: ssg help [command]");
        },
        "version" => {
            Io.println("Usage: ssg version");
        },
        else => {
            Io.eprintln("Unknown command: " ++ command);
            return 1;
        },
    };
    return 0;
}

fn print_help() -> Nil {
    Io.println("ssg_tape - a small static documentation site generator");
    Io.println("");
    Io.println("Usage: ssg <command> [args]");
    Io.println("");
    Io.println("Commands:");
    Io.println("  init [dir]           Create a new documentation site (default: docs-site)");
    Io.println("  build [dir]          Build a site (default: current directory)");
    Io.println("  new <path> [title]   Create a Markdown page under content/");
    Io.println("  clean [dir]          Remove generated output");
    Io.println("  help [command]       Show this help, or help for one command");
    Io.println("  version              Print the version");
}

fn cmd_init(args: Array[String]) -> Int {
    if (args.len() > 1) {
        Io.eprintln("Usage: ssg init [dir]");
        return 1;
    }

    var target = DEFAULT_PROJECT;
    if (args.len() == 1) {
        target = args[0];
    }
    if (target.is_empty()) {
        Io.eprintln("Error: target directory cannot be empty.");
        return 1;
    }

    if (Dir.is_file(target)) {
        Io.eprintln("Error: `" ++ target ++ "` is a file, not a directory.");
        return 1;
    }

    if (Dir.exists(target)) {
        var entries = Dir.list(target) catch bind (_err) {
            Io.eprintln("Error: cannot read directory `" ++ target ++ "`.");
            return 1;
        };
        if (entries.len() > 0) {
            Io.eprintln("Error: directory `" ++ target ++ "` already exists and is not empty.");
            return 1;
        }
    } else {
        Dir.create_all(target) catch bind (_err) {
            Io.eprintln("Error: cannot create directory `" ++ target ++ "`.");
            return 1;
        };
    }

    var content_dir = Path.join(target, "content");
    var guide_dir = Path.join(content_dir, "guide");
    var layouts_dir = Path.join(target, "layouts");
    var static_dir = Path.join(target, "static");

    if (not ensure_dir(content_dir)) return 1;
    if (not ensure_dir(guide_dir)) return 1;
    if (not ensure_dir(layouts_dir)) return 1;
    if (not ensure_dir(static_dir)) return 1;

    var title = project_title(target);
    var escaped_title = title.replace("\\", "\\\\").replace("\"", "\\\"");
    var config_text = "# Site configuration\n" ++
        "site_title = \"" ++ escaped_title ++ "\"\n" ++
        "# URL/path prefix for subpath deployments, e.g. \"/repo\"\n" ++
        "base_url = \"\"\n" ++
        "content_dir = \"content\"\n" ++
        "layouts_dir = \"layouts\"\n" ++
        "static_dir = \"static\"\n" ++
        "output_dir = \"dist\"\n";

    if (not write_text(Path.join(target, CONFIG_FILE), config_text)) return 1;
    if (not write_text(Path.join(target, ".gitignore"), "dist/\n")) return 1;
    if (not write_text(Path.join(content_dir, "index.md"), DEFAULT_INDEX ++ "\n")) return 1;
    if (not write_text(Path.join(guide_dir, "getting-started.md"), DEFAULT_GUIDE ++ "\n")) return 1;
    if (not write_text(Path.join(layouts_dir, "docs.html"), DEFAULT_LAYOUT ++ "\n")) return 1;
    if (not write_text(Path.join(static_dir, "style.css"), DEFAULT_STYLE ++ "\n")) return 1;

    Io.println("Initialized documentation site in `" ++ target ++ "`.");
    Io.println("  " ++ Path.join(target, CONFIG_FILE));
    Io.println("  " ++ Path.join(content_dir, "index.md"));
    Io.println("  " ++ Path.join(layouts_dir, "docs.html"));
    Io.println("");
    Io.println("Build it with: ssg build " ++ target);
    return 0;
}

fn cmd_build(args: Array[String]) -> Int {
    if (args.len() > 1) {
        Io.eprintln("Usage: ssg build [dir]");
        return 1;
    }

    var root = ".";
    if (args.len() == 1) {
        root = args[0];
    }

    var config_path = join_root(root, CONFIG_FILE);
    var config = parse_config_file(config_path) catch bind (_err) {
        return 1;
    };
    config = config_for_root(root, config);

    var builder = Builder.create(config);
    builder.build() catch bind (_err) {
        Io.eprintln("Build failed.");
        return 1;
    };
    return 0;
}

fn cmd_clean(args: Array[String]) -> Int {
    if (args.len() > 1) {
        Io.eprintln("Usage: ssg clean [dir]");
        return 1;
    }

    var root = ".";
    if (args.len() == 1) {
        root = args[0];
    }

    var config_path = join_root(root, CONFIG_FILE);
    var config = parse_config_file(config_path) catch bind (_err) {
        return 1;
    };

    var output_dir = resolve_path(root, config.output_dir);
    if (not Dir.exists(output_dir)) {
        Io.println("Nothing to clean; `" ++ output_dir ++ "` does not exist.");
        return 0;
    }

    Dir.remove_all(output_dir) catch bind (_err) {
        Io.eprintln("Error: failed to remove `" ++ output_dir ++ "`.");
        return 1;
    };
    Io.println("Removed " ++ output_dir);
    return 0;
}

fn cmd_new(args: Array[String]) -> Int {
    if (args.is_empty()) {
        Io.eprintln("Usage: ssg new <path> [title]");
        return 1;
    }

    var config = parse_config() catch bind (_err) {
        return 1;
    };

    var rel = args[0].strip_prefix("/");
    if (rel.is_empty()) {
        Io.eprintln("Error: page path cannot be empty.");
        return 1;
    }
    if (not rel.ends_with(".md")) {
        rel = rel ++ ".md";
    }

    var full_path = Path.join(config.content_dir, rel);
    if (Dir.is_file(full_path)) {
        Io.eprintln("Error: `" ++ full_path ++ "` already exists.");
        return 1;
    }

    var title = "";
    if (args.len() > 1) {
        title = " ".join(args.slice(1, args.len())).trim();
    }
    if (title.is_empty()) {
        title = titleize_slug(Path.stem(Path.basename(rel)));
    }

    var parent = Path.dirname(full_path);
    if (not parent.is_empty() and parent != ".") {
        if (not ensure_dir(parent)) return 1;
    }

    var page = "---\n" ++
        "title: " ++ title ++ "\n" ++
        "layout: docs\n" ++
        "section: Docs\n" ++
        "order: 9999\n" ++
        "draft: false\n" ++
        "---\n\n" ++
        "# " ++ title ++ "\n\n" ++
        "Write your content here.\n";

    if (not write_text(full_path, page)) return 1;
    Io.println("Created " ++ full_path);
    return 0;
}

fn join_root(root: String, child: String) -> String {
    if (root.is_empty() or root == ".") return child;
    return Path.join(root, child);
}

fn resolve_path(root: String, path: String) -> String {
    if (root.is_empty() or root == "." or Path.is_abs(path)) return path;
    return Path.join(root, path);
}

fn config_for_root(root: String, config: SiteConfig) -> SiteConfig {
    if (root.is_empty() or root == ".") return config;
    return new SiteConfig {
        site_title = config.site_title,
        base_url = config.base_url,
        content_dir = resolve_path(root, config.content_dir),
        layouts_dir = resolve_path(root, config.layouts_dir),
        static_dir = resolve_path(root, config.static_dir),
        output_dir = resolve_path(root, config.output_dir)
    };
}

fn ensure_dir(path: String) -> Bool {
    if (Dir.exists(path)) return true;
    Dir.create_all(path) catch bind (_err) {
        Io.eprintln("Error: cannot create directory `" ++ path ++ "`.");
        return false;
    };
    return true;
}

fn write_text(path: String, content: String) -> Bool {
    write_file(path, content) catch bind (_err) {
        Io.eprintln("Error: failed to write `" ++ path ++ "`.");
        return false;
    };
    return true;
}

fn project_title(target: String) -> String {
    var cleaned = target.strip_suffix("/");
    var base = Path.basename(cleaned);
    if (base.is_empty() or base == "." or base == "..") return "My Docs";
    return titleize_slug(base);
}

fn titleize_slug(slug: String) -> String {
    var normalized = slug.replace("_", "-");
    var words = normalized.split("-");
    var out = "";
    var first = true;

    for (words) bind (word) {
        if (word.is_empty()) continue;
        if (not first) {
            out ++= " ";
        }
        out ++= word.char_at(0).to_upper() ++ word.slice(1, word.len());
        first = false;
    }

    if (out.is_empty()) return "Untitled";
    return out;
}
