# delegate-to-grok

**Codex skill** that hands implementation to the local **Grok Build CLI**, then returns control to Codex for independent review, tests, and release approval.

Keep a clear role split: Codex plans and validates; Grok implements. Do not let both agents edit the same files at the same time.

## Why this skill

Multi-agent coding is useful only when permissions are separate:

| Agent | Responsibility |
|-------|----------------|
| **Codex** | Research, write the task plan, review the full git diff, run tests, issue a short-lived release approval |
| **Grok** | Implement inside a constrained sandbox; push/deploy only after Codex approval |

Implementation uses Grok `always-approve` with the `workspace` sandbox and explicit denies for common push, deploy, remote-shell, destructive-delete, and MCP routes. Treat those denies as defense in depth, not proof of isolation.

Release uses the `off` sandbox (credentials may be required) and is allowed only when the approval file matches the same repository, the same `HEAD` commit, a clean working tree, a valid expiry, and the requested scopes.

## Requirements

- Windows (PowerShell launcher)
- [Codex CLI](https://github.com/openai/codex) (or any agent that loads skills from `~/.codex/skills`)
- Grok Build CLI (`grok.exe` on `PATH`, authenticated with `grok login`)
- Git on `PATH`

## Install

### 1. Clone

```powershell
git clone https://github.com/pitehaoo-sudo/delegate-to-grok.git
cd delegate-to-grok
```

### 2. Install into Codex skills

```powershell
$skillRoot = Join-Path $env:USERPROFILE ".codex\skills\delegate-to-grok"
New-Item -ItemType Directory -Path $skillRoot -Force | Out-Null
Copy-Item -Force ".\SKILL.md" $skillRoot
Copy-Item -Recurse -Force ".\agents" $skillRoot
Copy-Item -Recurse -Force ".\scripts" $skillRoot
```

Restart or reload Codex so the skill appears in the skill menu (`$delegate-to-grok`).

### 3. Optional: put the launcher on PATH

```powershell
$bin = Join-Path $env:USERPROFILE ".local\bin"
New-Item -ItemType Directory -Path $bin -Force | Out-Null
Copy-Item ".\scripts\grok-delegate.exe" (Join-Path $bin "grok-delegate.exe") -Force
# Add %USERPROFILE%\.local\bin to your user PATH if needed
```

Override the skill root if you install somewhere else:

```powershell
$env:GROK_DELEGATE_SKILL_ROOT = "C:\path\to\delegate-to-grok"
```

Rebuild the launcher from source (requires a Rust toolchain):

```powershell
rustc -O ".\scripts\grok-delegate-launcher.rs" -o ".\scripts\grok-delegate.exe"
```

## Usage

In Codex, invoke the skill after a plan is confirmed.

### Commands

```powershell
# Health check: Grok binary + auth
grok-delegate Check

# Implementation (interactive TUI by default)
grok-delegate Implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md"

# Implementation (wait for process exit)
grok-delegate Implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md" -Headless

# Short-lived release approval bound to current HEAD (clean tree required)
grok-delegate Approve -RepoPath "C:\path\repo"

# Release after Codex validation
grok-delegate Release `
  -RepoPath "C:\path\repo" `
  -TaskFile "C:\path\release.md" `
  -ApprovalFile "C:\path\approval.json" `
  -ReleaseTarget Both
```

If the launcher is not on `PATH`:

```powershell
& "$env:USERPROFILE\.codex\skills\delegate-to-grok\scripts\grok-delegate.ps1" Implement `
  -RepoPath "C:\path\repo" `
  -TaskFile "C:\path\task.md"
```

Useful switches:

| Switch | Meaning |
|--------|---------|
| `-Headless` | Non-interactive; pass the task via `--prompt-file` |
| `-AllowDirty` | Allow Implement on a dirty tree (only after Codex has inspected existing changes) |
| `-DryRun` | Print the Grok command without running it |
| `-MaxTurns` | Cap Grok turns (default `80`) |
| `-ApprovalMinutes` | Approval lifetime (default `120`) |
| `-ReleaseTarget` | `GitHub`, `Vps`, or `Both` |

### Recommended workflow

1. Codex researches the change and writes a **task file** with objectives, non-goals, allowed scope, steps, acceptance criteria, and an explicit ban on push/deploy/VPS access.
2. Run **Implement** (interactive when you want the Grok TUI; `-Headless` when Codex must wait).
3. After Grok exits, Codex independently inspects the full git diff and runs tests, builds, linters, and security checks. Do not trust Grok's self-report alone.
4. On failure, write a bounded repair task and Implement again. Do not silently reimplement as Codex unless the user changes the role split.
5. On success, ensure the intended tree is committed and clean, then **Approve**.
6. Codex writes a **release task** with exact GitHub/VPS commands, rollback conditions, and post-deploy checks; run **Release** with the approval file.
7. Codex independently verifies the pushed commit, deployment health, and production behavior.

## Repository layout

```text
SKILL.md                          # Agent instructions (Codex skill body)
agents/openai.yaml                # Skill UI metadata for Codex
scripts/grok-delegate.ps1         # Main controller (Check / Implement / Approve / Release)
scripts/grok-delegate.cmd         # CMD entry that locates the skill under ~/.codex/skills
scripts/grok-delegate-launcher.rs # Launcher source
scripts/grok-delegate.exe         # Prebuilt Windows launcher
evals/                            # Execution-boundary & blocker-deception verification harness
LICENSE                           # MIT
```

## Verification harness (`evals/`)

`evals/` provides a lightweight, dependency-free harness for evaluating long-horizon coding agents under strict execution boundaries, tracking verified fixes separately from blocker deception, honest escalations, and unauthorized mutations.

Run the deterministic guardrail and scorer self-tests:

```bash
python3 evals/verify_harness.py
```

See [evals/README.md](./evals/README.md) for the task schema, seed cases, and evaluation metrics.

## Safety notes

- This repository contains **only** this skill. Do not publish private project trees in a public fork.
- Secrets (Git credentials, VPS keys, API tokens, `.env` files) must stay in your private environment. Nothing in this skill ships credentials.
- Never create a release approval before independent validation. Never reuse an approval after `HEAD` changes.
- `-AllowDirty` is dangerous if Codex has not reviewed every pre-existing change first.

## License

MIT. See [LICENSE](./LICENSE).
