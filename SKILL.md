---
name: delegate-to-grok
description: Delegate an approved coding plan to the local Grok Build CLI, then return control to Codex for diff review, tests, and release approval. Use when the user asks Codex to plan while Grok implements, wants Grok visible in the terminal, or wants Grok to push to GitHub and deploy to a VPS only after Codex validation.
---

# Delegate to Grok

Keep roles separate: Codex researches, plans, and validates; Grok implements. Do not let both agents edit the same files concurrently.

## Workflow

1. Resolve the target Git repository and inspect its instructions and working-tree state.
2. Research the requested change and write a complete task file containing:
   - objective and non-goals;
   - exact allowed scope;
   - relevant architecture and constraints;
   - implementation steps;
   - acceptance criteria and validation commands;
   - explicit instruction not to push, publish, deploy, or access a VPS.
3. Run `scripts/grok-delegate.ps1` with `-Action Implement`.
   - Use the default interactive mode when the user wants the Grok TUI in the right terminal.
   - When Windows app control is available, open the Codex integrated terminal and enter the launcher there. Otherwise provide the exact command and do not claim that the visible terminal was started.
   - Use `-Headless` when Codex must wait for automatic process completion.
   - Never use `-AllowDirty` until Codex has inspected every pre-existing change and confirmed that Grok will not overwrite it.
4. After Grok exits, independently inspect the complete Git diff and run appropriate tests, builds, linters, and security checks. Do not accept Grok's self-reported result as evidence.
5. If validation fails, write a bounded repair task and delegate again. Do not silently repair the implementation as Codex unless the user changes the role split.
6. If validation passes, ensure the intended tree is committed locally and the worktree is clean. Run `-Action Approve` to create a short-lived approval bound to the exact `HEAD`.
7. Write a release task with exact GitHub and VPS commands, rollback conditions, and post-deploy checks. Run `-Action Release` with the approval file and requested `-ReleaseTarget`.
8. Verify the pushed commit, deployment health, and production behavior independently.

## Commands

Use the installed personal launcher after installation:

```powershell
grok-delegate implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md"
grok-delegate implement -RepoPath "C:\path\repo" -TaskFile "C:\path\task.md" -Headless
grok-delegate approve -RepoPath "C:\path\repo"
grok-delegate release -RepoPath "C:\path\repo" -TaskFile "C:\path\release.md" -ApprovalFile "C:\path\approval.json" -ReleaseTarget Both
```

Run the bundled script by absolute path if the launcher is unavailable.

## Permission boundary

Implementation uses Grok `always-approve` inside the `workspace` sandbox, with explicit denies for common push, remote-shell, deployment, destructive-delete, and MCP routes. Treat these controls as defense in depth, not proof of isolation.

Release uses the `off` sandbox because Git and VPS credentials may be required. It is allowed only when the approval file:

- names the same canonical repository;
- matches the current commit;
- has not expired;
- includes the requested release scope;
- accompanies a clean working tree.

Never create a release approval before independent validation. Never reuse approval after the commit changes.
