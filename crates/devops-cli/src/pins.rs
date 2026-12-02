use std::path::Path;
use std::process::Command;

const URL: &str = "https://github.com/MarreqSW/DevOps.git";
fn git(repo: &Path, args: &[&str]) -> Result<String, String> {
    let output = Command::new("git")
        .args(args)
        .current_dir(repo)
        .output()
        .map_err(|error| format!("could not run Git in {}: {error}", repo.display()))?;
    if !output.status.success() {
        let details = String::from_utf8_lossy(&output.stderr);
        return Err(format!("git {} failed: {}", args.join(" "), details.trim()));
    }
    String::from_utf8(output.stdout).map_err(|error| format!("invalid Git output: {error}"))
}

fn gitlink(entry: &str) -> Option<&str> {
    let mut fields = entry.split_ascii_whitespace();
    match (
        fields.next(),
        fields.next(),
        fields.next(),
        fields.next(),
        fields.next(),
    ) {
        (Some("160000"), Some(sha), Some("0"), Some("devops"), None)
            if sha.len() == 40
                && sha
                    .bytes()
                    .all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase()) =>
        {
            Some(sha)
        }
        _ => None,
    }
}

pub fn verify(repo: &Path) -> Result<String, String> {
    let entry = git(repo, &["ls-files", "--stage", "--", "devops"])?;
    let sha = gitlink(&entry).ok_or(
        "expected one stage-zero devops gitlink. Stage the desired pin from the product repository root",
    )?;
    for (key, expected) in [("path", "devops"), ("url", URL)] {
        let key = format!("submodule.devops.{key}");
        let value = git(
            repo,
            &["config", "--blob", ":.gitmodules", "--get-all", &key],
        )?;
        if value.trim() != expected {
            return Err(format!(".gitmodules must set {key} to {expected}"));
        }
    }

    let checkout = repo.join("devops");
    if checkout.join(".git").exists() && git(&checkout, &["rev-parse", "HEAD"])?.trim() != sha {
        return Err("the DevOps checkout does not match the staged gitlink".into());
    }
    Ok(sha.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    const SHA: &str = "1234567890123456789012345678901234567890";

    #[test]
    fn accepts_a_staged_gitlink_only() {
        assert_eq!(gitlink(&format!("160000 {SHA} 0\tdevops\n")), Some(SHA));
        assert_eq!(gitlink(&format!("100644 {SHA} 0\tdevops\n")), None);
        assert_eq!(gitlink(&format!("160000 {SHA} 1\tdevops\n")), None);
    }
}
