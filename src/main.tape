// Entrypoint for ssg_tape
use Scanner, TokenType from "scanner.tape";
use Parser from "parser.tape";
use Io from "@std/io.tape";
use CodeGenerator from "code_generator.tape";

const source =
\\# TAPE Docs
\\Welcome to **TAPE**
\\
\\The best language since sliced bread!
\\
\\## What is TAPE?
\\TAPE is a language that is both simple and powerful.
\\It is a language that is easy to learn, but powerful enough to do anything you want.
\\
;

var scanner = new Scanner {source = source, current = 0, file_id = 0, start = 0};
var tokens = scanner.scan() catch bind (err) {panic err;};

for (tokens) bind (token) {
    Io.print(token.type_name());
    Io.print(" '");
    if (token.token_type == TokenType.NEWLINE) {
        Io.print("\\n");
    } else if (token.lexeme == "\t") {
        Io.print("\\t");
    } else {
        Io.print(token.lexeme);
    }
    Io.println("'");
}
var parser = new Parser { tokens = tokens, source = source, current = 0 };
var root = parser.parse() catch bind (err) {panic err;};
var code_gen = new CodeGenerator { root = root };
code_gen.generate();
