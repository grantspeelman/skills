# Feedback hooks (Feedback speed)

Time the edit-time feedback hook and the scoped checks hook, as
[scoring.md](scoring.md) defines them, on the production file used for relevant
tests. A hook command is the repo's code, so run it only with `sandbox run` in the
clone, and list it in the plan. Don't run a hook that deploys, publishes or reaches
services beyond the plan; it's not measured. A hook that can't run because this
machine lacks a tool the docs name is not measured too, as in "When the baseline
fails" in [seeded-bugs.md](../verification/seeded-bugs.md). With no such hook, the requirement isn't met.

Write the hook to a script in `save_dir`, such as `hooks/post-edit.sh`, with its
commands copied exactly from the settings or hook config, and time it inside the
script with a sub-second clock. For agent hooks, the script reads the payload once,
with `payload=$(cat)`, and pipes it to each hook that matches the event, run in
parallel with `&` and then `wait`, as Claude Code does. It saves each hook's exit
code, stdout and stderr separately, and each hook is judged on its own reporting
channels. For a git hook, the script runs the one command git would run, with
`</dev/null`. Run the script twice, running `sandbox restore` and redoing the change
between runs, and judge and time the second run, so a cold cache doesn't count.
[Budget](../budget.md) caps both runs. If a hook's cache file isn't ignored by git, restore deletes
it, so note that both runs were cold. Save the scripts, payloads, patches and times.
On a rerun, reuse them unless the hook's command or event changed; then rewrite them
and say so in the report.

**Edit-time feedback hook.** Plant a lint violation the hook flags, or a formatting
break if it only formats, and run
`sandbox capture hooks/edit.patch`. Apply it, then send the script the payload its
agent tool sends, naming that file, with the project dir set to the clone. For Claude
Code, save an empty `hooks/transcript.jsonl` and this payload, with a `tool_name` the
hook's matcher matches, as `hooks/post-edit.json`:

```json
{"session_id":"afs-hooks","transcript_path":"<save_dir>/hooks/transcript.jsonl",
 "cwd":"<sandbox>","hook_event_name":"PostToolUse","tool_name":"Edit",
 "tool_input":{"file_path":"<sandbox>/<file>"},
 "tool_response":{"filePath":"<sandbox>/<file>","success":true}}
```

```bash
sandbox run -- env CLAUDE_PROJECT_DIR=<sandbox> bash <save_dir>/hooks/post-edit.sh \
  < <save_dir>/hooks/post-edit.json
```

It meets the requirement if it reports the problem, or the fix it made, as
[scoring.md](scoring.md) says, the planted change is still there apart from
formatting the hook fixed, and it took under 5 seconds. Then run `sandbox restore`.

**Scoped checks hook.** Make a one-line change that keeps behaviour, such as renaming
a local variable, and run `sandbox capture hooks/change.patch`. Apply it. For a
pre-commit hook, stage it with `sandbox run -- git add -A`, then run the script
without committing. Its command is how git would run the hook, such as
`lefthook run pre-commit`, `pre-commit run` or the hook file the documented setup
installed in the clone. For an agent end-of-turn hook, send its payload as above. For
a Claude Code `Stop` hook that's:

```json
{"session_id":"afs-hooks","transcript_path":"<save_dir>/hooks/transcript.jsonl",
 "cwd":"<sandbox>","hook_event_name":"Stop","stop_hook_active":false}
```

It meets the requirement if it lints the changed file, selects tests by the change,
and takes under 60 seconds and either at most half the full run in [Timings](timings.md) or under
10 seconds. Judge the selection from the command, such as `vitest related`,
`--findRelatedTests` or `go test` on the changed packages, and confirm from its
output that it ran fewer tests than the full run. If the baseline was stopped, its
full-run time is at least how long it ran. Failing on the change is fine. If the repo
has both kinds, time each, and either one passing meets it. Then run
`sandbox restore`, which discards the staged change with hooks off.
