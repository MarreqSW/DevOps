use std::path::Path;
use std::process::Command;

const URL: &str = "https://github.com/MarreqSW/DevOps.git";
const WORKFLOWS: [(&str, &str); 3] = [
    ("marreq-ci.yml", "marreq-ci.yml"),
    ("release-artifacts.yml", "marreq-release.yml"),
    ("deploy-production.yml", "marreq-production.yml"),
];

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

fn check_workflow(content: &str, target: &str, sha: &str) -> bool {
    let expected = format!("MarreqSW/DevOps/.github/workflows/{target}@{sha}");
    let mut devops_uses = content.lines().filter_map(|line| {
        let value = line.trim_start().strip_prefix("uses:")?;
        value.split_ascii_whitespace().next().filter(|value| {
            let prefix = "MarreqSW/DevOps/";
            value
                .get(..prefix.len())
                .is_some_and(|part| part.eq_ignore_ascii_case(prefix))
        })
    });
    devops_uses.next() == Some(expected.as_str()) && devops_uses.next().is_none()
}

pub fn verify(repo: &Path) -> Result<String, String> {
    let entry = git(repo, &["ls-files", "--stage", "--", "devops"])?;
    let sha = gitlink(&entry).ok_or(
        "expected one stage-zero devops gitlink. Stage the desired pin from the Marreq root",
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

    for (caller, target) in WORKFLOWS {
        let path = format!(".github/workflows/{caller}");
        let content = git(repo, &["show", &format!(":{path}")])?;
        if !check_workflow(&content, target, sha) {
            return Err(format!(
                "{path} must contain exactly one DevOps call to {target}@{sha}"
            ));
        }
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

    #[test]
    fn requires_one_immutable_call() {
        let call = format!("    uses: MarreqSW/DevOps/.github/workflows/ci.yml@{SHA}");
        assert!(check_workflow(&call, "ci.yml", SHA));
        assert!(!check_workflow(&call, "other.yml", SHA));
        assert!(!check_workflow(&format!("{call}\n{call}"), "ci.yml", SHA));
        assert!(!check_workflow(&call.replace(SHA, "main"), "ci.yml", SHA));
    }
}
