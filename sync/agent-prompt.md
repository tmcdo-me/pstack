You maintain the pstack mirror in this repo. The CI job has already run `sync/sync.sh pull`: the `upstream` branch is refreshed and merged into `main` (or the merge is stopped with conflicts), and `.upstream-rev` holds the new rev. The pull output, including the upstream file delta and the Cursor-ism report, is in `$SYNC_REPORT`. Read it first, then read `MIRROR.md` in full.

Follow MIRROR.md "Sync procedure" steps 1 to 5, then the standing rule in "Skills from outside pstack":

1. Resolve every conflict: keep upstream's new meaning, reapply the harness-neutral wording.
2. Rewrite every new Cursor-specific instruction in the report per the "Conversion rules" table, or leave it deliberately and say so in the commit message.
3. Read every newly added skill or playbook in full and apply the rules.
4. Run the verification grep.
5. Work through the "Beyond the grep" checklist.
6. Apply MIRROR.md "Skills from outside pstack" to everything pstack references, not only the delta: bring in each sibling `cursor/plugins` skill it calls (add it to `sync/bundled.txt`, commit, rerun `sync/sync.sh pull`), and remove references to anything outside `cursor/plugins` that has no mapped equivalent.

Keep edits additive and minimal; never delete upstream content except a reference removed under step 6. If a new mapping is needed, update the **Harness** section of `skills/poteto-mode/SKILL.md` and add the row to MIRROR.md's table.

Commit on `main`. When `pull` merged cleanly it already made the merge commit `Sync upstream cursor/plugins/pstack @ <rev> (<version>)`: amend your rewrites into it (`git commit --amend`) and extend its message with what was rewritten and what was left Cursor-only. After conflicts, finish the merge with `git add -A && git commit` using that subject and body. Leave the working tree clean. A rerun of `sync/sync.sh pull` for step 6 needs a clean tree and makes its own merge commit; that is expected. Do not push, never edit the `upstream` branch except through `sync/sync.sh pull`, and do not rewrite any commit other than your sync merge commits; the CI job checks your work and pushes.

If you cannot finish faithfully, such as a conflict whose upstream meaning you can't reconcile with the mirror's edits, stop, leave the tree as it is, and make the first line of your reply `SYNC-BLOCKED: <reason>`. The job then opens an issue instead of pushing.

End with a report: upstream old and new rev and version, files rewritten, skills brought in, references removed, anything left Cursor-only and why.
