use std::env;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

fn normalize_working_directory(path: &Path) -> PathBuf {
    let value = path.to_string_lossy();
    if let Some(rest) = value.strip_prefix(r"\\?\UNC\") {
        return PathBuf::from(format!(r"\\{rest}"));
    }
    if let Some(rest) = value.strip_prefix(r"\\?\") {
        return PathBuf::from(rest);
    }
    path.to_path_buf()
}

fn run() -> Result<i32, String> {
    let user_profile =
        env::var_os("USERPROFILE").ok_or_else(|| "USERPROFILE is not set.".to_string())?;

    let skill_root = env::var_os("GROK_DELEGATE_SKILL_ROOT")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            PathBuf::from(&user_profile)
                .join(".codex")
                .join("skills")
                .join("delegate-to-grok")
        });
    let script = skill_root.join("scripts").join("grok-delegate.ps1");
    if !script.is_file() {
        return Err(format!(
            "delegate-to-grok skill is not installed at {:?}.",
            script
        ));
    }

    let system_root =
        env::var_os("SystemRoot").ok_or_else(|| "SystemRoot is not set.".to_string())?;
    let powershell = PathBuf::from(system_root)
        .join("System32")
        .join("WindowsPowerShell")
        .join("v1.0")
        .join("powershell.exe");

    let current = env::current_dir().map_err(|error| format!("Cannot read cwd: {error}"))?;
    let working_directory = normalize_working_directory(&current);

    let mut command = Command::new(powershell);
    command
        .current_dir(&working_directory)
        .args([
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
        ])
        .arg(script)
        .args(env::args_os().skip(1));

    let status = command
        .status()
        .map_err(|error| format!("Cannot start delegate: {error}"))?;
    Ok(status.code().unwrap_or(1))
}

fn main() -> ExitCode {
    match run() {
        Ok(code) => ExitCode::from(u8::try_from(code).unwrap_or(1)),
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}
