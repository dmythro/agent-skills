# AGENTS.md

Guidelines for AI agents working in this repository.

## Repository Overview

This repository holds agent skills -- structured Markdown references, plus the
scripts a skill runs, installed into AI coding agents (OpenCode, Claude Code,
Copilot, etc.) via the [skills.sh](https://skills.sh) ecosystem. There is no
build system and no dependencies.

### Structure

```
skills/
  <skill-name>/
    SKILL.md              # Main entry point (has YAML frontmatter)
    references/
      <topic>.md          # Deep-dive reference documents
      allowlist.md        # Tool permission patterns (optional)
    scripts/
      <name>.sh           # Code the agent runs by path instead of reading (optional)
evals/
  <skill-name>.md         # Probes: prompts and the behaviour they must produce (not installed)
```

Current skills: `bun-api`, `bun-cli`, `git-commit`, `git-pr`, `git-ci`, `git-project`, `coderabbit`, `deps-upgrade`.

## Build / Lint / Test Commands

There are none: no `package.json`, no CI/CD, no linter configuration, no test
runner. Validate Markdown by reading it and checking that every link and
`references/*.md` path exists. Validate a script with `bash -n`, `shellcheck`
where installed, and by running its read-only commands against real data.

## Content Style Guidelines

### SKILL.md Files (Main Entry Points)

Every skill's `SKILL.md` must include YAML frontmatter:

```yaml
---
name: skill-name
description: >-
  What the skill covers, when to use it, and when not to use it.
  No trailing period. Use YAML folded scalar (>-) for multi-line
---
```

- `name`: kebab-case, matches the directory name
- `description`: plain text, no trailing period, at most 500 characters. Use
  YAML `>-` (folded scalar) for multi-line. Agents read every installed skill's
  description at the start of each session and choose skills from it, so it is
  both the trigger and a cost paid every session: say what the skill covers,
  then "Use when" with the tasks that should load it, then "Not for" with the
  neighbouring skill. Name tasks, not every API or flag the skill mentions

### Document Structure

1. **H1 heading** immediately after frontmatter -- matches the skill's subject
2. **Opening paragraph** -- bold, concise, establishes context and scope
3. **Version pin** (skills that drive a CLI) -- a bold `**Verified against <tool> vX.Y.Z** (YYYY-MM-DD)` line right after the opening paragraph, naming what was checked and what to do when the installed version is newer
4. **"When to Use"** section -- bullet list of triggering scenarios
5. **"Critical Rule"** or **"Critical Rules"** section -- bold, imperative, must-follow constraints
6. **Everyday sections** (H2) -- the commands or procedure used on most tasks, a line or two each
7. **References** -- a read-when table at the end: each `references/*.md` file and the task that needs it

A gotcha lives in the section it belongs to, not in a separate list at the end.

### Reference Files (`references/*.md`)

- No YAML frontmatter
- H1 title matching the topic
- H2 for each major function, command, or concept
- H3 for sub-topics within those
- Deeper detail than SKILL.md; meant to be loaded on demand

### Allowlist Files (`references/allowlist.md`)

- H1 title "Suggested Allowlist Patterns"
- H2 sections: "Recommended: Broad Patterns" (complete copy-paste JSON config),
  optional "Alternative: Strict Exact Patterns", and "Not Included" (manual approval)
- JSON code blocks with `Bash(command:*)` permission patterns
- "Not Included" section explaining what requires manual approval and why

## Context Budget

A skill is paid for in context: the description every session, `SKILL.md`
whenever the skill loads, a reference when the task needs it. Keep each layer
within budget:

- **`SKILL.md`**: under 500 lines and about 5K tokens (~20 KB); aim for 15 KB.
  It holds the rules and the everyday commands, and says which reference to
  read for what. Detail, evidence and rare cases go to references.
- **References**: split by topic so one task loads one file; under ~20 KB each.
- **Each fact once.** State it in its home section and cross-reference it
  elsewhere -- a rule repeated in Critical Rules, a topic section and Key
  Gotchas costs three times and drifts apart.
- **Code an agent runs belongs in `scripts/`**, not in a code fence it must
  read and retype into every shell call.
- **Smaller must still work.** A skill with probes in `evals/` keeps passing
  them: run them before and after a change, and ship the change only when the
  answers are as good as before.

## Scripts

- Run by path: `bash <skill-dir>/scripts/<name>.sh` -- don't rely on the
  executable bit surviving installation. A skill whose tasks already need Bun
  may ship TypeScript instead, run as `bun <skill-dir>/scripts/<name>.ts`.
- Portable shell: macOS `/bin/bash` 3.2 (no associative arrays, `mapfile` or
  `${x,,}`), and sourceable from zsh when the skill offers sourcing.
- A usage block at the top (`--help`), the exit codes, and which commands
  write. A usage error exits `64`.
- Flags, not `VAR=` prefixes, for input: a prefix stops the command matching
  allowlist patterns.
- Prove a change by comparing the read-only commands' output and exit codes
  before and after on real data; stub `gh` (or the tool) for commands that
  write, so a test never posts anything.

## Formatting Conventions

### Headings

- H1 (`#`) for document title only -- one per file
- H2 (`##`) for major sections
- H3 (`###`) for subsections within H2
- Do not skip heading levels (no H1 -> H3)

### Code Blocks

Always use fenced code blocks with a language tag:

- `typescript` for TypeScript/JavaScript code
- `bash` for shell commands
- `toml` for Bun/config TOML files
- `json` for JSON configuration
- `yaml` for YAML frontmatter examples

Code blocks should be practical, copy-paste-ready, and include inline
comments where the behavior is non-obvious.

### Tables

Use Markdown pipe tables for command mappings, flag references, and
comparison matrices. Align columns for readability in source.

### Lists

- **Bullet lists** for use cases, features, and unordered items
- **Numbered lists** for sequential steps, best practices, and ranked items

### Cross-References

Point to the exact file and section, so the agent reads only that part:

```markdown
Detail: `references/file-io.md`, Streaming Writes.
```

### Emphasis

- **Bold** for critical rules, key terms, and callouts
- `Inline code` for commands, filenames, function names, and config keys
- Avoid italics -- they render poorly in terminal-based agents

### Horizontal Rules

Use `---` to separate major conceptual sections within a single document
when visual separation helps readability (used sparingly).

## Writing Style

- **Tone**: Direct, imperative, practical. No filler, no hedging.
- **Audience**: AI coding agents, not humans. Be precise and unambiguous.
- **Code-first**: Show the code, then explain if needed. Not the reverse.
- **Concise**: Every sentence should earn its place. Remove anything that
  does not help an agent produce correct code.
- **Opinionated**: State the best practice directly. Do not present
  multiple options without a clear recommendation.
- **No emojis**: Do not use emojis in any skill content.

## Tool Version Pins

Every skill that documents a CLI's flags records the version it was verified against, in two places that must agree:

1. The skill's `SKILL.md` pin line (see Document Structure)
2. The **Tool Versions** table in `README.md`

Verify against the tool itself, not memory or web docs: diff `--help` of every subcommand the skill uses, and read the changelog entries between the old pin and the new version. Update the pin only for what was actually checked; a tool that was not verified says so (`not verified`) instead of carrying a guessed version. When a new release changes behavior, tag the affected text with the version (`gh >= 2.97`, `v0.8.2`) so older installs still read correctly.

State version differences, not just the latest behavior: where a release changed something, give both sides ("`1005` on 1.4.4; 1.4.3 reported `1000`"), and list the regressions each release fixes so an agent upgrades instead of working around them. A skill for a tool that ships often (Bun) keeps a **Version Guide** table right after its pin line, one row per release of the current line: what it adds, what it changes under existing code, and when upgrading to it pays off -- or why to skip it.

### Current Line Baseline (Bun Skills)

Most tasks run the newest release, so a Bun skill pays only for that line in the files it loads every time:

- **`SKILL.md` and topic references describe the current line** (1.5 today). Tag only what the previous line lacks (`v1.5+`); keep a short "1.4.x: old behavior" clause only where code written for one line breaks silently on the other.
- **History lives in `references/migration-<line>.md`**: what the line added, the changes most likely to bite (change, symptom, fix), smaller changes, and the fixes worth upgrading for. Mark claims taken from release notes rather than reproduced.
- **Known Issues are the patch checklist.** Each `migration-<line>.md` lists where the release
  differs from its own docs, types or release notes -- reproduced, never inferred -- with a
  one-line repro, the workaround's topic section, and the `oven-sh/bun` issue or "none found".
  Before re-pinning a patch, re-run every repro: drop a fixed one there and in its topic file,
  and name the fix in the Version Guide row.
- **The Version Guide in `SKILL.md` holds the current line's rows**; older rows move verbatim to the top of their line's migration file. The References table has one row for the current migration file and one for older ones.
- **When a new line ships**: move the Version Guide rows into the old line's migration file, drop the old tags from topic files (the migration file already states them), write the new migration file, and re-pin.

## Naming Conventions

- **Skill directories**: `kebab-case` (e.g., `bun-api`, `git-commit`)
- **Reference files**: `kebab-case.md` (e.g., `file-io.md`, `shell-and-process.md`)
- **Frontmatter `name`**: Must match the directory name exactly

## Adding a New Skill

1. Create `skills/<skill-name>/SKILL.md` with proper YAML frontmatter
2. Create `skills/<skill-name>/references/` directory
3. Add reference files for each major sub-topic, and `evals/<skill-name>.md` with probes
4. Optionally add `references/allowlist.md` for tool permission patterns
5. Update `README.md` to include the new skill in the "Available Skills" table
   with its install command: `bunx skills add dmythro/agent-skills --skill <name>`
   or `npx skills add dmythro/agent-skills --skill <name>`

## Common Mistakes to Avoid

1. **Missing language tags** on code blocks -- always specify the language
2. **Overly verbose explanations** -- agents need facts, not tutorials
3. **Inconsistent frontmatter** -- `name` must be kebab-case, `description`
   must not end with a period, and a `>-` line never breaks at a hyphen: the
   fold adds a space (`git-` + `pr` reads `git- pr`)
4. **Broken cross-references** -- verify `references/*.md` paths exist
5. **Skipping heading levels** -- go H1 -> H2 -> H3, never skip
6. **Inline code agents must retype** -- a shell function an agent sources on every call belongs in `scripts/`
7. **Forgetting README.md updates** -- every new skill needs a table entry, and every CLI re-verification updates the Tool Versions table

## License

MIT. See `LICENSE` in the repository root.
