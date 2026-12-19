# Configuration Reference

> Every key: `node_modules/bun-types/docs/runtime/bunfig.mdx`.

`bunfig.toml` sits in the project root; `$HOME/.bunfig.toml` holds global settings for the
package manager only (`install`, `add`, `pm`, `bunx`; `bun run` and `bun test` ignore it), and
`-c path` / `--config=path` picks another file (v1.5+ honors the path; 1.4.x ignored it). It is
strict TOML: quote every string (`linker = "isolated"`), or Bun stops at startup with
`TOML Parse error: Strings must be quoted`. A project's `bunfig.toml` wins over `.npmrc` for the
same setting; `.npmrc`-only lines such as `//host/:_authToken` still apply.

## Runtime

```toml
preload = ["./setup.ts"]            # before every bun run
smol = true                         # smaller heap, more GC
logLevel = "warn"                   # "debug" | "warn" | "error"
telemetry = false
env = false                         # no automatic .env loading (also for package manager commands)
jsx = "react-jsx"                   # also jsxFactory, jsxFragment, jsxImportSource: these win
                                    #   over tsconfig.json (v1.5+; 1.4.x let tsconfig.json win)

[define]
"process.env.API" = "'https://api.example.com'"

[loader]
".svg" = "dataurl"

[console]
depth = 4

[serve]
port = 3000                         # Bun.serve default; also BUN_PORT, PORT, --port

[serve.static]                      # HTML imports served by Bun.serve
sourcemap = "linked"                # production serves none by default
cssTarget = "chrome111,safari16.4"  # v1.5+; a prebuilt or compiled server ignores it

[run]
bun = true                          # alias node to bun for scripts
shell = "bun"                       # "bun" or "system"
silent = false                      # do not echo the script command
noOrphans = true                    # exit when the parent dies; kill descendants on exit
```

`[test]`: `testing.md`, bunfig.toml. `[fmt]`: `formatting.md`, Configuration. `[lint]` (v1.5+):
`linting.md`, Rules and Config.

## Package Installation

```toml
[install]
linker = "isolated"                 # "isolated" | "hoisted"; default from the lockfile's configVersion
globalStore = false                 # share package files across projects; ignored unless isolated
publicHoistPattern = []             # isolated: globs hoisted to the root node_modules
hoistPattern = ["*"]                # isolated: globs hoisted into node_modules/.bun/node_modules
hoist = true                        # false: undeclared requires fail with MODULE_NOT_FOUND
exact = false                       # write exact versions
peer = true                         # install peer dependencies
dev = true                          # install devDependencies
optional = true
production = false                  # skip devDependencies
ignoreScripts = false
frozenLockfile = false
dryRun = false                      # every package manager command, publish and pm pack included
saveTextLockfile = true
concurrentScripts = 8
auto = "auto"                       # runtime auto-install: "auto" | "force" | "fallback" | "disable"
offline = false                     # never touch the network; a missing package errors by name
prefer = "online"                   # "offline": cached manifests regardless of age; "latest"
minimumReleaseAge = "3d"            # only versions at least this old; a number is seconds
minimumReleaseAgeExcludes = ["@types/bun", "typescript@5.9.3"]   # name, or one name@version
linkWorkspacePackages = true
globalDir = "~/.bun/install/global"
globalBinDir = "~/.bun/bin"
cafile = "./certs/ca.pem"           # private registry CA (also install.ca)
logLevel = "warn"

[install.cache]
dir = "~/.bun/install/cache"        # ~ expands; a relative path resolves against this file
disable = false

[install.lockfile]
save = true

[install.registry]
url = "https://registry.npmjs.org/"
token = "$NPM_TOKEN"

[install.scopes]
"@myorg" = { token = "$NPM_TOKEN", url = "https://npm.pkg.github.com/" }
"@private" = { username = "user", password = "$PASS", url = "https://registry.example.com/" }
```

Relative paths in flags (`--cache-dir`, `--cafile`, `--config`) resolve against the working
directory. `BUN_INSTALL` must be absolute when global directories are used (v1.5+).
`trustedDependencies` lives in `package.json`: `install-and-lockfile.md`, Lifecycle Scripts.
