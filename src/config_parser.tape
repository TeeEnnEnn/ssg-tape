use SiteConfig from "builder.tape";
use Io, IoError, StringBuilder, read_file from "@std/io.tape";

pub error ConfigError {
    NotFound,
    IoFailed,
    InvalidSyntax,
    MissingValue,
    UnknownKey,
}

pub const CONFIG_FILE = "site.conf";

pub fn default_config() -> SiteConfig {
    return new SiteConfig {
        site_title = "My Docs",
        base_url = "",
        content_dir = "content",
        layouts_dir = "layouts",
        static_dir = "static",
        output_dir = "dist"
    };
}

/// Load `site.conf` from the current working directory.
pub fn parse_config() -> ConfigError!SiteConfig {
    return try parse_config_file(CONFIG_FILE);
}

/// Load and parse a site configuration file.
pub fn parse_config_file(path: String) -> ConfigError!SiteConfig {
    var source = read_file(path) catch bind (err) {
        match (err) {
            IoError.NotFound => {
                Io.eprintln("Could not find site configuration file: " ++ path);
                return ConfigError.NotFound;
            },
            else => {
                Io.eprintln("Could not read site configuration file: " ++ path);
                return ConfigError.IoFailed;
            },
        };
    };
    return try parse_config_text(source, path);
}

/// Parse configuration text. `source_name` is only used in diagnostics.
pub fn parse_config_text(source: String, source_name: String) -> ConfigError!SiteConfig {
    var config = default_config();
    var normalized = source.replace("\r\n", "\n");
    var lines = normalized.split("\n");
    var line_no = 0;

    for (lines) bind (raw_line) {
        line_no += 1;
        var line = raw_line.trim();

        if (line.is_empty() or line.starts_with("#") or line.starts_with(";")) continue;

        var eq = line.index_of("=");
        if (eq == nil) {
            report_error(source_name, line_no, "expected 'key = value'");
            return ConfigError.InvalidSyntax;
        }
        var eq_idx = eq orelse 0;

        var key = line.slice(0, eq_idx).trim();
        if (key.is_empty()) {
            report_error(source_name, line_no, "missing key before '='");
            return ConfigError.InvalidSyntax;
        }

        var raw_value = line.slice(eq_idx + 1, line.len());
        var value = try parse_value(raw_value, source_name, line_no);

        match (key) {
            "site_title" => { config.site_title = value; },
            "base_url" => { config.base_url = value; },
            "content_dir" => { config.content_dir = value; },
            "layouts_dir" => { config.layouts_dir = value; },
            "static_dir" => { config.static_dir = value; },
            "output_dir" => { config.output_dir = value; },
            else => {
                Io.eprintln(Io.fmt(
                    "{}:{}: unknown configuration key '{}'",
                    [source_name, Io.int_to_str(line_no), key]
                ));
                return ConfigError.UnknownKey;
            },
        };
    }

    return config;
}

fn parse_value(raw: String, source_name: String, line_no: Int) -> ConfigError!String {
    var value = strip_comment(raw).trim();
    if (value.is_empty()) {
        report_error(source_name, line_no, "missing value after '='");
        return ConfigError.MissingValue;
    }

    var first = value.char_at(0);
    if (first != "\"" and first != "'") {
        return value;
    }

    var quote = first;
    var out = StringBuilder.create();
    var i = 1;
    var closed = false;

    while (i < value.len()) {
        var ch = value.char_at(i);
        if (ch == "\\" and i + 1 < value.len()) {
            var escaped = value.char_at(i + 1);
            var replacement = escaped;
            if (escaped == "n") {
                replacement = "\n";
            } else if (escaped == "t") {
                replacement = "\t";
            } else if (escaped == "r") {
                replacement = "\r";
            }
            out = out.append(replacement);
            i += 2;
            continue;
        }
        if (ch == quote) {
            closed = true;
            i += 1;
            break;
        }
        out = out.append(ch);
        i += 1;
    }

    if (not closed) {
        report_error(source_name, line_no, "unterminated quoted value");
        return ConfigError.InvalidSyntax;
    }
    if (not value.slice(i, value.len()).trim().is_empty()) {
        report_error(source_name, line_no, "unexpected text after quoted value");
        return ConfigError.InvalidSyntax;
    }

    return out.to_string();
}

fn strip_comment(raw: String) -> String {
    var in_double = false;
    var in_single = false;
    var i = 0;
    while (i < raw.len()) {
        var ch = raw.char_at(i);
        if (ch == "\\" and (in_double or in_single) and i + 1 < raw.len()) {
            i += 2;
            continue;
        }
        if (ch == "\"" and not in_single) {
            in_double = not in_double;
        } else if (ch == "'" and not in_double) {
            in_single = not in_single;
        } else if (ch == "#" and not in_double and not in_single) {
            return raw.slice(0, i);
        }
        i += 1;
    }
    return raw;
}

fn report_error(source_name: String, line_no: Int, message: String) -> Nil {
    Io.eprintln(Io.fmt(
        "{}:{}: {}",
        [source_name, Io.int_to_str(line_no), message]
    ));
}
