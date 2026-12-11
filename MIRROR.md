# Syncing this mirror

This repo mirrors [`cursor/plugins/pstack`](https://github.com/cursor/plugins/tree/main/pstack) so it installs with `npx skills add` and runs in Claude Code (and Codex, Pi, OpenCode). The approach and the initial harness-neutral rewrites come from [`backnotprop/pstack`](https://github.com/backnotprop/pstack) (MIT).

Two branches keep upstream and our edits apart:

- `upstream` holds Cursor's `pstack/` folder byte for byte, plus the sibling skills listed in `sync/bundled.txt` at `skills/<name>/` (also byte for byte, with their plugin's `LICENSE`). Never edit it by hand.
- `main` is `upstream` plus this mirror's edits: the top of `README.md`, this file, `sync/`, `.github/workflows/`, `.claude-plugin/`, `.upstream-rev`, `skills/no-comments/references/comment-sicko.md`, and harness-neutral rewrites inside some skills.

Both branches are published to `origin`, [`tmcdo-me/pstack`](https://github.com/tmcdo-me/pstack) on GitHub. Only `sync/sync.sh push` writes to them, and it pushes to every remote the checkout has, so adding a second mirror remote is enough to keep it identical.

Never copy Cursor's files onto `main` directly. That erases the edits. Always go through `upstream` and merge.

`.upstream-rev` records the `cursor/plugins` commit that `upstream` mirrors. `.cursor-plugin/plugin.json` stays on `main` only because upstream bumps its `version` every release; deleting it would cause a modify/delete conflict on every sync. It is inert outside Cursor.

A mirror-only release between syncs is a patch suffix on upstream's version in `plugin.json` and `.cursor-plugin/plugin.json`: `<upstream>-mirror.<n>`, such as `0.15.51-mirror.1`, so it never claims a number upstream will use. When a sync brings a new upstream version, take upstream's number and drop the suffix.

`.claude-plugin/` makes the repo root a Claude Code plugin (`pstack`) and a one-plugin marketplace (`pstack-mirror`). `plugin.json` has no `version` on purpose: Claude Code then versions an install by commit SHA, so every push to `main` is an update. A fixed version would hide new commits until someone bumped it.

## Sync procedure

```bash
sync/sync.sh check     # exit 0 = nothing to do, exit 10 = upstream moved
sync/sync.sh pull      # refresh upstream branch, merge into main, print the Cursor-ism report
# ...resolve conflicts / rewrite new Cursor-only instructions (see below)...
sync/sync.sh push      # push main + upstream to both remotes
```

`pull` already refreshes the bundled Comment Sicko prompt (`skills/no-comments/references/comment-sicko.md` is a copy of `agents/comment-sicko.md`), lays the `sync/bundled.txt` skills into `upstream`, and records the new rev. `check` counts a change under `pstack/` or any bundled skill, or a bundled path missing from `upstream`, as upstream moving.

After `pull`, work through its report:

1. **Conflicts.** A conflict means Cursor changed a line we also changed. Keep Cursor's new meaning and reapply the harness-neutral wording from the rules below.
2. **New Cursor-specific lines.** Every hit in the report is either rewritten per the rules, or deliberately left (and said so in the commit message) because it is a Cursor-only feature with no analogue, such as Bugbot triage internals.
3. **New skills or playbooks.** Read each new file in full, not just the grep hits. Apply the rules.
4. **Verify.** `grep -rnE 'Task tool|AskQuestion|~/.cursor/rules|agent-transcripts' skills | grep -v 'in Cursor'` should return only lines that already name the non-Cursor alternative.
5. Commit on `main` with the message `Sync upstream cursor/plugins/pstack @ <rev> (<version>)` plus a short list of what was rewritten and what was left Cursor-only.

## Skills from outside pstack

Standing rule for every sync. When a pstack skill, playbook, or agent calls a skill, plugin, or tool that pstack doesn't ship:

- **It lives elsewhere in `cursor/plugins`** (such as `cursor-team-kit/skills/deslop`): bring it in. Add its repo path to `sync/bundled.txt`, commit, and run `sync/sync.sh pull` again. It lands on `upstream` and merges into `main` as `skills/<name>/`. Then treat it like any new upstream skill: read it in full, apply the conversion rules below, and point the Harness section at the bundled copy. If it calls further siblings, bring those in too. Skip a sibling that is Cursor-only by design (Automations, Bugbot, canvases) and handle the reference as below.
- **It lives outside `cursor/plugins`** (a Cursor built-in, another vendor's plugin, a Cursor product feature): if the conversion rules or the Harness section map it to a real equivalent, keep that mapping. Otherwise remove the reference, and the step or clause that depends on it. This is the one exception to "edits are additive", and every removal goes in the commit message.

Currently bundled: `deslop`, `control-cli`, `control-ui` (all `cursor-team-kit`, MIT).

## Conversion rules

The authoritative mapping lives in the **Harness** section of `skills/poteto-mode/SKILL.md`. Keep that section and these rules in agreement. Edits are additive: name the Cursor thing, then the equivalent elsewhere. Do not delete Cursor instructions, because the mirror must stay faithful and later upstream diffs must still apply.

| Cursor-specific | Rewrite to |
|---|---|
| `Task` tool / `subagent_type: generalPurpose` | "your subagent tool: `Agent` in Claude Code (`subagent_type: general-purpose`), `task` in OpenCode (`subagent_type: general`), `spawn_agent` in Codex. Drop parameters your tool doesn't have. Without a subagent tool, do each step yourself in sequence." Add this once per skill as an **Other harnesses.** paragraph next to the first spawn. |
| `environment: "cloud"`, `cloud_base_branch`, Cursor cloud agents | Run locally in its own worktree; drop the parameter. |
| `AskQuestion` | "your structured-question tool (`AskQuestion` in Cursor, `AskUserQuestion` in Claude Code, `question` in OpenCode); without one, ask in chat with numbered options." |
| `~/.cursor/rules/pstack-models.mdc`, "the `pstack-models.mdc` rule" | "the pstack settings file (`~/.cursor/rules/pstack-models.mdc` in Cursor, `~/.agents/pstack-models.md` in other harnesses)". "If the rule ... is missing" becomes "If the file ... is missing". |
| `agent-transcripts/`, `~/.cursor/projects/<slug>/` | Per-harness list: Cursor `~/.cursor/projects/<slug>/agent-transcripts/`; Claude Code `~/.claude/projects/<slug>/*.jsonl` (slug = path with every non-alphanumeric char turned into `-`); Pi `~/.pi/agent/sessions/--<slug>--/`; Codex `~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl` filtered by `payload.cwd`; OpenCode `~/.local/share/opencode/storage/`. |
| `.cursor/skills/`, `~/.cursor/skills/` | Add `.claude/skills/`, `.pi/skills/`, `.agents/skills/` (project) and `~/.claude/skills/`, `~/.pi/agent/skills/`, `~/.codex/skills/`, `~/.agents/skills/` (user). |
| `create-skill` (Cursor built-in) | "your skill-authoring skill: `create-skill` in Cursor or Anthropic's `skill-creator`; otherwise follow the Agent Skills format at agentskills.io." |
| `deslop`, `control-cli`, `control-ui` (`cursor-team-kit`) | Bundled (see **Skills from outside pstack**). Point at the **Harness** section, which names the bundled copies (fallback: reread the diff and cut slop yourself; without control skills, drive the app with Playwright/CDP or tmux/PTY. |
| `poteto-agent`, `comment-sicko` (Comment Sicko) as registered subagents | Spawn a general subagent whose prompt starts with the agent file's contents (`agents/*.md`) and, for `poteto-agent`, the absolute path of `poteto-mode/SKILL.md`. `no-comments` ships its copy under `references/`. |
| "a Cursor restart" and similar incidental mentions | "a Cursor or harness restart". |
| `mcps/` directory Cursor exposes | MCP tools appear in the tool list, e.g. `mcp__<server>__<tool>` in Claude Code. |
| Scripts (`*.sh`, `*.ts`) hard-coding `~/.cursor/projects` | Add the Claude Code and Pi paths alongside, as `worktree-audit.sh` does. |
| Cursor model slugs (`claude-opus-5-5-xhigh-fast`, `claude-fable-5-2-high`, `gemini-4-carbon-high`; the pre-0.15.43 `-max` slugs; and the pre-0.15.42 `grok-4.7-xhigh-fast`, `cursor-grok-*`, `composer-*`) in Claude Code | Covered once by the **Claude Code specifics** Harness bullet: `claude-<family>-*-<effort>` becomes that family plus `effort` (`claude-fable-*` is `fable`; tier mapping to `opus`/`sonnet` where `Agent` has no `effort`); `gemini-*`/`gpt-*`/`grok-*` roles run on `opus` or go cross-provider via T3 `delegate_task`, and a `gemini-*` seat on `opus` doesn't count as another vendor for the arena cross-judge. Don't rewrite the slugs themselves; they are the settings-file vocabulary. |
| Per-spawn reasoning level and `-fast` speed (poteto-mode **Match the model to the job**, "Pick each subagent's reasoning level and fast or standard speed") | Covered once by the **Claude Code specifics** Harness bullet: the level goes through the tier mapping (and `effort` where `Agent` takes it); speed is dropped. Don't rewrite the per-skill sentences. |
| `Task` fields `readonly`, `resume`, `file_attachments`; "open a todolist"; always-applied `.cursor/rules/*.mdc` | Covered once by the **Claude Code specifics** Harness bullet, taken from upstream's `docs/harness/claude-code.md`. Don't rewrite the per-skill uses. |
| `/visualize` (named in `ketchup`, not shipped by pstack) | Point at the **Tools pstack doesn't ship** Harness bullet: a Mermaid chart, or an HTML page through the harness's preview tool (`html_render` in T3 Code). |
| `poteto-agent` searching `~/.cursor/plugins/` for `poteto-mode/SKILL.md` | Add the other harnesses' skill folders (and `~/.claude/plugins/`), first match wins when no `.cursor-plugin/plugin.json` exists. |
| macOS-only shell (`stat -f`, `date -r`, BSD `sed -i ''`) in scripts | Branch on GNU vs BSD at the top of the script, as `worktree-audit.sh` does (upstream's own `stat_fmt` / `fmt_day` switch). Not a Cursor-ism, but upstream is written on macOS and we run on Linux. |
| Cursor-only frontmatter (`mode`, `icon`, `color`, `reminder`, `is_background`) | Leave it. Claude Code ignores unknown keys; `paths` and `disable-model-invocation` are shared vocabulary. |
| Custom Modes (Option+Enter / Alt+Enter on a skill, "Use as Mode", the old "sticky mode") | "Other harnesses have no Custom Modes. In Claude Code an invoked skill stays in the transcript until compaction; reinvoke it or pin it from `CLAUDE.md` / `AGENTS.md`." Point at the **Custom Modes** Harness bullet. |
| Cursor Automations, Bugbot, Cursor cloud agents, a built-in PR tool (upstream adapter's "Cursor-only features") | Covered once by the **Cursor-only features** Harness bullet: a one-line `Skipped in <harness>: <step>. <reason>.` and move on; Bugbot comments are ordinary review threads; a PR tool is the forge command. Don't rewrite per-skill steps. |
| `https://github.com/cursor/plugins/blob/main/pstack/<path>` links | Covered once by the **Skill folders** Harness bullet: read the local copy when it exists, don't fetch. |
| `~/.claude/rules/pstack-models.md`, `<model> <effort>` role values (upstream's Claude Code plugin) | The mirror keeps `~/.agents/pstack-models.md` with Cursor slugs; the **Model settings** Harness bullet reads the plugin's file as a fallback. Don't switch `setup-pstack` to it. |
| `plugins/cache/` (Cursor's installed-plugin cache, "never edit a skill under") | Add `~/.claude/plugins/cache/` and `npx skills add`-managed folders, and point at the **Skill folders** Harness bullet for the editable destination. |
| An image or video "embedded" in the reply (`ketchup`, `ketchup-video`) | Covered by the **Claude Code specifics** (give the absolute path) and **T3 Code specifics** (Markdown with the absolute path) Harness bullets; add a one-line pointer in a skill whose whole output is the embed. |
| The agent's store ("path in the system prompt"), Project store, Project tracker (`notes.md`) | Covered once by the **Agent store** Harness bullet (`~/.agents/pstack-store/<slug>/`); add a parenthetical pointer where a playbook writes there (`autopilot-full.md`). |
| PR and CI event subscriptions | `watch_pull_request` in the **T3 Code specifics** bullet. (The worker-fork mapping went with upstream's Orchestrate playbook in 0.15.43.) |
| A Cursor slug in agent frontmatter (`model: claude-opus-5-5-xhigh-fast` in `agents/poteto-agent.md`) | Covered once by the **Claude Code specifics** Harness bullet: pass `model`/`effort` on each spawn or set `model: opus` in a registered copy. Leave the upstream file alone. |
| Project workers, the `Read <path>/worker.md before anything else.` kickoff line | The **Subagents** Harness bullet: a Project worker is an ordinary subagent, and its kickoff keeps the line; the **`poteto-agent`** bullet puts the line before the SKILL.md read. |
| `/add-plugin pstack`, Customize sidebar | Add `npx skills add <repo url>` from the mirror README. |

Leave alone: `README.md` below the `mirror:end` marker, `docs/guide/*` (upstream prose, mentions Cursor as the product and that is fine), `docs/harness/claude-code.md` below its mirror note (upstream's adapter for Cursor's Claude Code plugin; fold new rows into the Harness section instead of editing it), `automations/benny/*` and `skills/make-bot-ui/` (Cursor Automations by design), `.cursor-plugin/plugin.json`, and `scripts/watch-pr/*` GitHub code that merely names Bugbot as a reviewer.

## Beyond the grep

The report in `sync/sync.sh` only catches known patterns. On every sync also check:

- **New scripts** under `skills/*/scripts/` for macOS-only commands. Run any `.sh` once on this machine.
- **New frontmatter keys** in `SKILL.md` and `agents/*.md`. Only add a mapping if a key breaks Claude Code's loader or, like `model:`, carries a Cursor value Claude Code would pass through.
- **New runtime dependencies** (`bun`, `node`, `rg`, `gh`). Note them in the mirror README if a skill cannot run without one.
- **New model slugs or roles** in `setup-pstack`. The Claude Code specifics bullet in the Harness section must still describe how to map them.

## Where this mirror differs from backnotprop/pstack

backnotprop's rewrites were the seed. These are ours and must survive syncs:

- Harness section bullets **Agent store**, **Claude Code specifics**, **T3 Code specifics**, and **Cursor-only features**, the `generalPurpose` / Project worker sentence in **Subagents**, the `worker.md` line in **`poteto-agent`**, plus the plugin-file fallback in **Model settings** and the upstream-link sentence in **Skill folders**, in `skills/poteto-mode/SKILL.md`.
- `disable-model-invocation: false` in the frontmatter of `skills/poteto-mode/SKILL.md` (upstream sets `true`), so the model can load poteto-mode on its own instead of only from `/poteto-mode`. When upstream touches that frontmatter, take its other changes and keep this line `false`.
- Pointers back to the Harness section in `playbooks/opening-a-pr.md`, `playbooks/autopilot-full.md`, `playbooks/session-pickup.md`, `skills/reflect/SKILL.md`, `playbooks/shipping.md`, `skills/ketchup/SKILL.md`, and `skills/ketchup-video/SKILL.md`, which backnotprop left Cursor-only.
- The non-Cursor skill-folder search in `agents/poteto-agent.md`.
- The multi-harness transcript search (`transcript_dirs`: Cursor, Claude Code, Pi; main repo and worktree) in `scripts/worktree-audit.sh`. Upstream ships its own GNU/BSD `stat`/`date` switch (`stat_fmt`, `fmt_day`) since 0.15.32; the mirror uses it rather than a second copy.
- The **Mirror note** at the top of `docs/harness/claude-code.md`, which says where the Harness section overrides upstream's Claude Code adapter.
- `sync/sync.sh` and `.upstream-rev` instead of a manual checklist, run daily by `.github/workflows/sync-upstream.yml`.
- `sync/bundled.txt` and the `.claude-plugin/` manifests, with the Harness sentences that name them.

When backnotprop ships a rewrite we lack, cherry-pick the idea, not the commit: our `main` history is not related to his.

## Sync agent (CI)

`.github/workflows/sync-upstream.yml` runs every day at 11:23 UTC, and on demand from the Actions tab (**Run workflow** lets you pick `opus` for a hard sync):

1. `sync/sync.sh check`. Up to date: stop, or commit a rev-only bump.
2. `sync/sync.sh pull`, output saved as the report.
3. Claude Code (`claude -p`, Sonnet by default) runs the brief in [`sync/agent-prompt.md`](./sync/agent-prompt.md): resolve conflicts, rewrite new Cursor-isms, commit on `main`. It has no push credentials.
4. Mechanical checks: clean tree, no unmerged paths or conflict markers, `main` contains `upstream`, neither branch rewrote pushed history.
5. `sync/sync.sh push`.

The agent's report lands in the run summary, and its full transcript is the `sync-agent-log` artifact. If the agent replies `SYNC-BLOCKED`, or any step fails, the job opens an issue titled "Upstream sync failed" (or comments on the open one) and pushes nothing. Fix it by hand with the procedure above, or rerun with `opus`.

The job needs one repository secret: `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`, billed to a Claude subscription) or `ANTHROPIC_API_KEY`.

To run the same thing by hand: `sync/sync.sh pull > /tmp/report.txt`, then `SYNC_REPORT=/tmp/report.txt claude "$(cat sync/agent-prompt.md)"`, then `sync/sync.sh push`.
