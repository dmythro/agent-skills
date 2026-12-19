# Suggested Allowlist Patterns

Copy-paste ready `Bash(command:*)` patterns for Claude Code `settings.json` or OpenCode config. Covers read-only and commonly safe `bun` commands.

`Bash(x:*)` is a **prefix** match, so it also matches subcommands and extra flags. That makes the
obvious broad patterns unsafe:

- **`Bash(bun audit:*)` also allows `bun audit fix`**, which upgrades packages and installs -- and
  so does any audit pattern ending in `:*`: Bun takes the subcommand from the first positional
  argument even after a flag, so `bun audit --json fix` runs fix.
- **`Bash(bun pm:*)` also allows** `bun pm trust`, `bun pm cache rm`, `bun pm version`,
  `bun pm pkg set|delete`, `bun pm migrate`, `bun pm fetch`, and `bun pm cache prune|pack|unpack`,
  all of which write to the project, the shared cache, or disk.

Use the exact patterns below for those two; an audit flag combination not listed needs its own exact pattern.

**`bun check` is not always read-only.** It runs a `check` script when `package.json` has one,
and `-i` (or `incremental` in `tsconfig.json`) writes `tsconfig.bun-check.tsbuildinfo`. It sits
with the script patterns below. `bun --check <file>` runs the file after checking it.

**`bun fmt` writes files, and only one form of it is read-only.** `--check` writes
nothing, but a `fmt` script in `package.json` takes over `bun fmt --check` the way a `check`
script takes over `bun check`, and `-w` / `--write` overrides `--check` wherever it appears -- so a
prefix pattern such as `Bash(bun fmt --check:*)` would also allow `bun fmt --check --write`. Allow
only the exact `Bash(bun fmt --no-script --check)`.

**`bun lint` (v1.5+) runs project code.** A `lint` script takes over `bun lint`, ESLint plugins Bun
does not run natively execute as JavaScript, and a prefix pattern would also allow `--fix`,
`--fix-dangerously`, or `-o file`. It sits with the script patterns, in exact forms only.
`bun compile` writes an executable: not included.

**`bun install --dry-run` runs lifecycle scripts on Bun 1.4.3 and older**; on 1.4.4+ it writes
and runs nothing. Leave both `bun install --dry-run` patterns out where an older Bun may run.

## Read-Only / Inspection

```json
"Bash(bun --version:*)",
"Bash(bun --revision:*)",
"Bash(bun info:*)",
"Bash(bun why:*)",
"Bash(bun outdated:*)",
"Bash(bun audit)",
"Bash(bun audit --json)",
"Bash(bun audit --audit-level=high)",
"Bash(bun pm ls:*)",
"Bash(bun pm bin:*)",
"Bash(bun pm hash:*)",
"Bash(bun pm cache)",
"Bash(bun pm licenses:*)",
"Bash(bun pm diff:*)",
"Bash(bun pm untrusted:*)",
"Bash(bun pm default-trusted:*)",
"Bash(bun pm whoami:*)",
"Bash(bun pm why:*)",
"Bash(bun pm pkg get:*)",
"Bash(bun list:*)",
"Bash(bun dedupe --check:*)",
"Bash(bun dedupe --dry-run:*)",
"Bash(bun prune --dry-run:*)",
"Bash(bun prune --check:*)",
"Bash(bun install --dry-run:*)",
"Bash(bun install --frozen-lockfile --dry-run)",
"Bash(bun fmt --no-script --check)"
```

## Script Execution (Project-Specific)

These run project code -- scripts, tests, lint plugins -- safe if that code is read-only:

```json
"Bash(bun run:*)",
"Bash(bun test:*)",
"Bash(bun lint --no-script)",
"Bash(bun lint --doctor)",
"Bash(bun check:*)"
```

Note: `bun run` covers all package.json scripts including `dev`, `build`, `lint`, `check-types`, etc. Only allowlist this if you trust your project's scripts. `bun check` belongs here because a `check` script takes precedence over the type checker.

## Recommended: Broad Patterns

```json
{
  "permissions": {
    "allow": [
      "Bash(bun --version:*)",
      "Bash(bun info:*)",
      "Bash(bun why:*)",
      "Bash(bun outdated:*)",
      "Bash(bun audit)",
      "Bash(bun audit --json)",
      "Bash(bun audit --audit-level=high)",
      "Bash(bun pm ls:*)",
      "Bash(bun pm hash:*)",
      "Bash(bun pm cache)",
      "Bash(bun pm licenses:*)",
      "Bash(bun pm diff:*)",
      "Bash(bun pm untrusted:*)",
      "Bash(bun pm why:*)",
      "Bash(bun dedupe --check:*)",
      "Bash(bun prune --dry-run:*)",
      "Bash(bun prune --check:*)",
      "Bash(bun fmt --no-script --check)",
      "Bash(bun lint --no-script)",
      "Bash(bun lint --doctor)",
      "Bash(bun run:*)",
      "Bash(bun test:*)",
      "Bash(bun check:*)"
    ]
  }
}
```

## Not Included (Require Approval)

These modify project state and should go through the approval flow:

- `bun install` -- modifies node_modules and lockfile (`--dry-run` is safe)
- `bun add` / `bun remove` -- modifies package.json and lockfile
- `bun update` -- modifies lockfile and, with `--recursive`/`--filter`, workspace package.json files
- `bun audit fix` -- upgrades packages and installs; may rewrite exact pins (and ranges with `--latest`)
- `bun dedupe` -- rewrites `bun.lock` and installs (`--check` / `--dry-run` are safe)
- `bun prune` -- deletes from node_modules (`--dry-run` is safe)
- `bun pm trust <names>` / `bun pm trust --all` -- enables lifecycle scripts
- `bun pm cache rm` -- clears the shared cache, the global virtual store, and cached `bunx` packages for every project
- `bun pm fetch` / `bun pm cache prune|pack|unpack` -- fill or prune the shared cache, or write a pack file
- `bun fmt` -- rewrites files in place; a `fmt` script runs instead when `package.json` has one
- `bun lint --fix` (and `--fix-suggestions`, `--fix-dangerously`, `-o file`) -- rewrites files; a `lint` script runs instead when `package.json` has one
- `bun compile` / `bun build --compile` -- writes an executable
- `bun pm version` / `bun pm pkg set|delete|fix` -- edits package.json and can create a git tag
- `bun pm migrate` -- writes a new lockfile
- `bun build` -- writes output files
- `bun publish` -- publishes to npm
- `bun link` / `bun patch` -- modifies local state
- `bun upgrade` -- replaces the installed Bun binary
