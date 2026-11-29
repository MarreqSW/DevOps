mod pins;

use std::ffi::OsStr;
use std::path::PathBuf;
use std::process::ExitCode;

const HELP: &str = "\
Usage: devops [--repo PATH] verify-pin
       devops --help
       devops --version

Verify that Marreq's indexed optional DevOps gitlink and reusable workflow
references use the same commit. The repository defaults to the current directory.";

enum Command {
    Help,
    Version,
    VerifyPin(PathBuf),
}

fn parse(args: Vec<std::ffi::OsString>) -> Result<Command, &'static str> {
    let args: Vec<_> = args.iter().map(AsRef::as_ref).collect();
    let is = |arg: &OsStr, value: &str| arg == value;
    match args.as_slice() {
        [] => Ok(Command::Help),
        [arg] if is(arg, "--help") || is(arg, "-h") => Ok(Command::Help),
        [arg] if is(arg, "--version") || is(arg, "-V") => Ok(Command::Version),
        [arg] if is(arg, "verify-pin") => Ok(Command::VerifyPin(PathBuf::from("."))),
        [flag, path, arg] if is(flag, "--repo") && !path.is_empty() && is(arg, "verify-pin") => {
            Ok(Command::VerifyPin(PathBuf::from(path)))
        }
        _ => Err("expected verify-pin with an optional --repo PATH. See devops --help"),
    }
}

fn main() -> ExitCode {
    match parse(std::env::args_os().skip(1).collect()) {
        Ok(Command::Help) => println!("{HELP}"),
        Ok(Command::Version) => println!("devops {}", env!("CARGO_PKG_VERSION")),
        Ok(Command::VerifyPin(repo)) => match pins::verify(&repo) {
            Ok(sha) => println!("{sha}"),
            Err(error) => {
                eprintln!("devops: {error}");
                return ExitCode::FAILURE;
            }
        },
        Err(error) => {
            eprintln!("devops: {error}");
            return ExitCode::from(2);
        }
    }
    ExitCode::SUCCESS
}
