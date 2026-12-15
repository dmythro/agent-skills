// Usage: bun <skill-dir>/scripts/peer-check.ts   (run from the directory holding node_modules)
//
// Whole-tree peer check for Bun projects: resolves every installed package's peerDependencies
// against what is installed and prints one line per problem, naming both sides:
//   CONFLICT <pkg>@<ver> needs <dep>@<range> -- installed <ver>
//   MISSING  <pkg>@<ver> needs <dep>@<range>
// An optional peer (peerDependenciesMeta) that is absent is not a problem; one installed at a
// non-satisfying version is. Reads node_modules only; writes nothing.
//
// Exit codes: 0 peers ok | 1 at least one peer problem, or no node_modules here | 64 a usage error.

import { Glob } from "bun";

const args = process.argv.slice(2);
if (args.includes("--help") || args.includes("-h")) {
  console.log("Usage: bun <skill-dir>/scripts/peer-check.ts   (no arguments; run where node_modules is)");
  process.exit(0);
}
if (args.length > 0) {
  console.error(`peer-check.ts: unexpected argument: ${args[0]} (see --help)`);
  process.exit(64);
}

const installed = new Map<string, string>();
const peers: { from: string; dep: string; range: string; optional: boolean }[] = [];

// Separate patterns: a Bun.Glob brace alternative cannot contain "/".
// The .bun/* pairs cover --linker isolated, and need dot:true to be seen at all.
const PATTERNS = [
  "*/package.json",
  "@*/*/package.json",
  ".bun/*/node_modules/*/package.json",
  ".bun/*/node_modules/@*/*/package.json",
];
for (const pattern of PATTERNS) {
  for await (const rel of new Glob(pattern).scan({ cwd: "node_modules", onlyFiles: true, dot: true })) {
    const pkg = await Bun.file(`node_modules/${rel}`).json().catch(() => null);
    if (!pkg?.name || !pkg.version) continue;
    installed.set(pkg.name, pkg.version);
    for (const [dep, range] of Object.entries(pkg.peerDependencies ?? {})) {
      peers.push({
        from: `${pkg.name}@${pkg.version}`,
        dep,
        range: range as string,
        optional: pkg.peerDependenciesMeta?.[dep]?.optional === true,
      });
    }
  }
}

let bad = 0;
for (const p of peers) {
  const have = installed.get(p.dep);
  if (!have) {
    if (!p.optional) { console.log(`MISSING  ${p.from} needs ${p.dep}@${p.range}`); bad++; }
    continue;
  }
  if (!Bun.semver.satisfies(have, p.range)) {
    console.log(`CONFLICT ${p.from} needs ${p.dep}@${p.range} -- installed ${have}`);
    bad++;
  }
}
console.log(bad === 0 ? "peers ok" : `${bad} peer problem(s)`);
process.exit(bad === 0 ? 0 : 1);
