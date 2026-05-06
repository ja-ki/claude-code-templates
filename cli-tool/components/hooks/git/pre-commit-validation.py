#!/usr/bin/env python3
import json
import sys
import re
import subprocess

try:
    input_data = json.load(sys.stdin)
except json.JSONDecodeError as e:
    print(f"Error: Invalid JSON input: {e}", file=sys.stderr)
    sys.exit(1)

tool_name = input_data.get("tool_name", "")
tool_input = input_data.get("tool_input", {})
command = tool_input.get("command", "")

# Only intercept git commit commands
if tool_name != "Bash" or "git commit" not in command:
    sys.exit(0)

def get_staged_diff():
    try:
        result = subprocess.run(
            ["git", "diff", "--cached", "--unified=0"],
            capture_output=True, text=True, timeout=10
        )
        return result.stdout
    except Exception:
        return ""

def deny(reason):
    output = {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason
        }
    }
    print(json.dumps(output))
    sys.exit(0)

diff = get_staged_diff()
if not diff:
    sys.exit(0)

# Only inspect added lines
added_lines = [line[1:] for line in diff.splitlines() if line.startswith("+") and not line.startswith("+++")]

violations = []

# Secret patterns
secret_patterns = [
    (r'(?i)(api_key|apikey|api-key)\s*=\s*["\']?[A-Za-z0-9_\-]{16,}', "Possible API key"),
    (r'(?i)(secret|password|passwd|pwd)\s*=\s*["\'][^"\']{8,}["\']', "Possible hardcoded secret/password"),
    (r'(?i)(token)\s*=\s*["\'][A-Za-z0-9_\-\.]{20,}["\']', "Possible hardcoded token"),
    (r'(?i)-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----', "Private key"),
    (r'(?i)aws_secret_access_key\s*=\s*[A-Za-z0-9/+]{40}', "AWS secret access key"),
    (r'(?i)ghp_[A-Za-z0-9]{36}', "GitHub personal access token"),
    (r'(?i)sk-[A-Za-z0-9]{32,}', "OpenAI-style secret key"),
]

# Debug statement patterns
debug_patterns = [
    (r'\bconsole\.(log|debug|warn|error|trace)\b', "console.log/debug statement"),
    (r'\bdebugger\b', "debugger statement"),
    (r'\bpprint\b|import pdb|pdb\.set_trace\(\)|breakpoint\(\)', "Python debug statement"),
    (r'\bbinding\.pry\b|\bdebug\b\s*\(', "Ruby/generic debug statement"),
    (r'\bdd\(|dump\(|var_dump\(', "PHP/JS dump statement"),
]

# Conflict marker pattern
conflict_pattern = r'^(<{7}|>{7}|={7}|\|{7}) '

for line in added_lines:
    # Check conflict markers
    if re.search(conflict_pattern, line):
        violations.append(f"Merge conflict marker found: `{line.strip()}`")
        break

    # Check secrets
    for pattern, label in secret_patterns:
        if re.search(pattern, line):
            # Avoid false positives from .env.example placeholder lines
            if "<YOUR_" in line or "YOUR_TOKEN" in line or "placeholder" in line.lower():
                continue
            violations.append(f"{label} detected in staged changes")
            break

    # Check debug statements
    for pattern, label in debug_patterns:
        if re.search(pattern, line):
            violations.append(f"{label} found in staged changes: `{line.strip()[:80]}`")
            break

if violations:
    bullet_list = "\n".join(f"  • {v}" for v in violations)
    deny(f"""❌ Pre-commit validation failed

Issues found in staged changes:
{bullet_list}

Fix these issues before committing:
  1. Remove debug statements (console.log, debugger, pdb, etc.)
  2. Move secrets to environment variables (.env file)
  3. Resolve all merge conflict markers
  4. Check .env is listed in .gitignore

Run `git diff --cached` to review your staged changes.""")

sys.exit(0)
