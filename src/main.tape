// Entrypoint for ssg_tape
use Env from "@std/env.tape";
use run from "cli.tape";

fn main() -> Nil {
    var exit_code = run(Env.args());
    Env.exit(exit_code);
}

main();
