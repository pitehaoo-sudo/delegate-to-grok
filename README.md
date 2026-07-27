# delegate-to-grok

A **Codex** skill that delegates implementation to the local **Grok Build CLI**, then returns control to Codex for independent diff review, tests, and release approval.

**Role split**

| Agent | Responsibility |
|-------|----------------|
| Codex | Research, plan, validate diffs/tests, issue short-lived release approval |
| Grok  | Implement (and, only after approval, push/deploy) |

Implementation runs under Grok's `workspace` sandbox with common push/deploy/MCP denies. Release requires a clean tree and a matching approval file bound to `HEAD`.

## Requirements

- Windows (PowerShell launcher scripts)
- [Codex CLI](https://github.com/openai/codex) (or another agent that loads skills from `~/.codex/skills`)
- [Grok Build CLI](https://x.ai/) (`grok.exe` on `PATH`, authenticated via `grok login`)
- Git on `PATH`

## Install

### 1. Clone this repository

```powershell
git clone https://github.com/pitehaoo-sudo/delegate-to-grok.git
```

### 2. Install the skill for Codex

```powershell
$skillRoot = Join-Path $env:USERPROFILE ".codex\skills\delegate-to-grok"
New-Item -ItemType Directory -Path $skillRoot -Force | Out-Null
Copy-Item -Recurse -Force ".\delegate-to-grok\*" $skillRoot
# If you cloned into a folder named delegate-to-grok and are already inside it:
# Copy-Item -Recurse -Force ".\*" $skillRoot
```

If your clone root already *is* the skill (this repo layout), run from the repo root:

```powershell
$skillRoot = Join-Path $env:USERPROFILE ".codex\skills\delegate-to-grok"
New-Item -ItemType Directory -Path $skillRoot -Force | Out-Null
Copy-Item -Force ".\SKILL.md" $skillRoot
Copy-Item -Recurse -Force ".\agents" $skillRoot
Copy-Item -Recurse -Force ".\scripts" $skillRoot
```

### 3. Optional: install the `grok-delegate` launcher on PATH

```powershell
$bin = Join-Path $env:USERPROFILE ".local\bin"
New-Item -ItemType Directory -Path $bin -Force | Out-Null
Copy-Item ".\scripts\grok-delegate.exe" (Join-Path $bin "grok-delegate.exe") -Force
# Ensure %USERPROFILE%\.local\bin is on your user PATH
```

Override skill location if needed:

```powershell
$env:GROK_DELEGATE_SKILL_ROOT = "C:\path\to\delegate-to-grok"
```

Rebuild the launcher from source (requires Rust):

```powershell
rustc -O ".\scripts\grok-delegate-launcher.rs" -o ".\scripts\grok-delegate.exe"
```

## Usage

In Codex, invoke the skill (`$delegate-to-grok` / skill menu) after you have a confirmed plan.

Direct launcher commands:

```powershell
grok-delegate Check
grok-delegate Implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md"
grok-delegate Implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md" -Headless
grok-delegate Approve  -RepoPath "C:\path\repo"
grok-delegate Release  -RepoPath "C:\path\repo" -TaskFile "C:\path\release.md" -ApprovalFile "C:\path\approval.json" -ReleaseTarget Both
```

Or call the script by absolute path:

```powershell
& "$env:USERPROFILE\.codex\skills\delegate-to-grok\scripts\grok-delegate.ps1" Implement `
  -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md"
```

### Typical flow

1. Codex writes a task file (scope, steps, acceptance criteria; **no** push/deploy).
2. Run **Implement** (interactive TUI or `-Headless`).
3. Codex reviews the full git diff and runs tests itself.
4. If OK and the tree is clean: **Approve** (short-lived JSON bound to `HEAD`).
5. Codex writes a release task; run **Release** with the approval file.
6. Codex independently verifies the push/deploy.

## Repository layout

```text
SKILL.md                          # Skill instructions for the agent
agents/openai.yaml                # Codex skill UI metadata
scripts/grok-delegate.ps1         # Main controller
scripts/grok-delegate.cmd         # CMD entry
scripts/grok-delegate-launcher.rs # Launcher source
scripts/grok-delegate.exe         # Prebuilt Windows launcher
```

## Privacy / safety notes for distributors

This public repo is **only** this skill. Do not vendor private project trees into a fork you publish.

Before release work, ensure secrets stay in your private environment (Git credentials, VPS keys, `.env` files). The skill does not ship credentials.

## License

MIT — see [LICENSE](./LICENSE).
