# Release Notes and Changelogs

How to get from a package name and a version range to the breaking changes, migration steps and adoptable features it contains -- without scraping, and without burning context on patch bumps nobody needs to read about.

## Budget First

Release-note retrieval is the most expensive phase of a validation. Spend it by the tier each change earned in `SKILL.md`, Phase 0 -- notes for every transitive patch burn context and bury the findings that matter -- and say in the report which tiers were read (`SKILL.md`, Critical Rule 9).

## Step 1: Enumerate the Versions Crossed

Every version crossed, not just the target (`SKILL.md`, Critical Rule 7):

```bash
# bun -- Bun.semver is built in
bun -e 'const vs = JSON.parse(await Bun.$`bun info <pkg> versions --json`.text());
  console.log(vs.filter(v => Bun.semver.satisfies(v, ">16.8.0 <=17.0.2"))
               .sort(Bun.semver.order).join("\n"));'

# npm -- the only manager that takes a range directly
npm view '<pkg>@>16.8.0 <=17.0.2' version

# pnpm / yarn -- list all, filter with the semver CLI through that manager's runner
pnpm view <pkg> versions --json | jq -r '.[]' | xargs pnpm dlx semver -r '>16.8.0 <=17.0.2'
yarn npm info <pkg> -f versions --json | jq -r '.versions[]' | xargs yarn dlx semver -r '>16.8.0 <=17.0.2'
```

Version lists come back unsorted, so filter *and* sort. Semver ranges exclude prereleases unless the range names one, which drops canaries and rc builds without extra work.

Quote any range passed to a manager so the shell does not consume the comparison operators. **Only npm enumerates a range directly:** `bun info '<pkg>@<range>' version` and `pnpm view '<pkg>@<range>' version` resolve to the single highest match (`bun info 'graphql@16' version` returns `16.14.2`), silently hiding every version in between.

Pair with publish dates when the timeline matters:

```bash
bun info <pkg> time --json | jq -r 'to_entries | map(select(.key | test("^[0-9]")))
  | sort_by(.value) | .[-15:] | .[] | "\(.key)  \(.value)"'
```

## Step 2: Resolve the Repository

```bash
bun info <pkg> repository                       # {"type":"git","url":"git+https://github.com/owner/repo.git"}
bun info <pkg> homepage                         # docs site, where upgrade guides live
npm view <pkg> repository.url homepage --json   # npm
pnpm view <pkg> repository.url homepage --json  # pnpm
yarn npm info <pkg> -f repository,homepage --json  # yarn
```

The URL arrives as `git+https://github.com/owner/repo.git` -- strip the `git+` prefix and `.git` suffix to get `owner/repo`.

Two traps:

- **Renamed orgs.** React's metadata still says `github.com/react/react`; the repo is `facebook/react`. `gh` follows the redirect, so pass the value through rather than validating it by hand.
- **Monorepos.** Scoped packages usually point at one shared repo (`@payloadcms/db-postgres` -> `payloadcms/payload`). Whether that repo tags per release or per package determines Step 3.

For packages whose metadata carries no repository, `homepage` and the npm page are the fallback, and the docs site is usually where the upgrade guide lives.

## Step 3: Retrieve the Notes

Source order, cheapest first.

### Local changelog (free, no network)

```bash
# Read the section covering the versions crossed -- not the first N lines
awk '/^#+ +\[?16\.9/,/^#+ +\[?16\.8/' node_modules/<pkg>/CHANGELOG.md 2>/dev/null
```

Always try first, but expect misses: many popular packages ship no changelog in the tarball, and some none at the monorepo root either -- GitHub releases are then the only source, and for a few packages the docs site is.

**Do not truncate with `head` before searching.** Changelogs are newest-first, so a fixed cut reads the most recent entries and stops -- which is backwards when the upgrade spans older versions, and it drops the breaking change silently rather than reporting that it looked. Bound the *output* (the matches), never the *input* (the content searched).

### GitHub releases (primary)

`gh` ships with no package manager and needs auth for release reads: check `command -v gh` first, and without it fall back to WebFetch on the releases page.

```bash
gh release list --repo <owner>/<repo> --limit 100 --exclude-pre-releases
gh release view <tag> --repo <owner>/<repo> --json tagName,name,publishedAt,body
```

`--exclude-pre-releases` matters on canary-heavy repos -- an unfiltered `gh release list --repo vercel/next.js` returns almost nothing but canaries.

**Size the limit to the range, then confirm it reached back far enough.** `--limit` is a hard cap, and a repo that ships weekly can bury a six-month-old version below any round number you picked -- silently, since a short list looks the same as a complete one. Check that the oldest tag returned predates the version being upgraded *from*; if it does not, raise the limit or page the API:

```bash
gh api --paginate repos/<owner>/<repo>/releases --jq '.[] | select(.prerelease|not) | .tag_name'
```

The same applies to every `head` in this document: they bound what you print, not what you search.

**Tag naming has no standard**, so resolve tags from the repo's actual list rather than constructing them:

| Pattern | Example | Seen in |
|---------|---------|---------|
| `v<version>` | `v17.0.2` | Most repos |
| `<version>` | `17.0.2` | Some monorepos and release-please setups |
| `<pkg>@<version>` | `@tanstack/solid-query@6.0.0-rc.0` | Package-tagged monorepos |
| `<unscoped-name>@<version>` | `payload@3.88.0` | Some monorepos |

A release's display *name* may differ from its tag entirely -- React tags `v19.0.8` and names the release `19.0.8 (July 21st, 2026)`. Match on `tagName`, not `name`.

To pull several versions at once and keep them attributable, fetch the tag list once and resolve each version against it:

```bash
REPO=<owner>/<repo>; PKG=<pkg>
gh release list --repo "$REPO" --limit 100 --json tagName --jq '.[].tagName' > /tmp/tags.txt

for v in 16.9.0 16.10.0 17.0.0; do
  esc=${v//./\\.}
  tag=$(grep -E "^(v?${esc}|.*${PKG}@${esc})$" /tmp/tags.txt | head -1)
  if [ -z "$tag" ]; then echo "### $v -- no release found"; continue; fi
  echo "### $v ($tag)"
  gh release view "$tag" --repo "$REPO" --json body --jq '.body' | head -60
done
```

The alternation covers all four naming patterns in one pass, and anchoring `${PKG}@` disambiguates sibling packages that share a version -- in a package-tagged monorepo a bare version match returns every package released that day.

A version with no matching tag is a finding, not an error to swallow: it usually means the package publishes to npm without cutting GitHub releases, so the changelog or docs fallback applies.

When a repo's tags do not fit any pattern, list and filter instead:

```bash
gh release list --repo <owner>/<repo> --limit 100 --json tagName,publishedAt,isPrerelease \
  --jq '.[] | select(.tagName | test("16\\.(9|1[0-4])"))'
```

### Repository changelog files (fallback)

```bash
gh api repos/<owner>/<repo>/contents/CHANGELOG.md --jq '.download_url' | xargs curl -sL | head -300
```

Common locations when the root has none: `packages/<name>/CHANGELOG.md`, `docs/`, `UPGRADING.md`, `MIGRATION.md`. Next.js keeps `UPGRADING.md` at its repo root; Payload keeps no changelog anywhere and puts everything in releases. Check what exists before fetching:

```bash
gh api repos/<owner>/<repo>/contents --jq '.[].name' | grep -iE 'change|upgrad|migrat'
```

### Commit range (last resort)

When a repo publishes no notes at all:

```bash
gh api repos/<owner>/<repo>/compare/v16.8.0...v17.0.2 --jq '.commits[].commit.message' | head -60
```

Noisy, but conventional-commit repos yield readable `feat:` / `fix:` / `BREAKING CHANGE:` lines.

### Docs site (for guides, not notes)

Framework upgrade guides usually live on the docs site rather than in the repo. Fetch them with WebFetch once the release notes have named the migration; searching the docs blind is slower and less accurate than following the link the notes give.

## Step 4: Extract Only Four Things

Read for these and discard the rest:

1. **Breaking changes** -- removed or renamed APIs, changed defaults, changed config shape, dropped runtime or peer support. Bumped minimum Node versions belong here.
2. **Migration steps** -- codemods, required config edits, schema changes. Hand these to `migrations.md`.
3. **Deprecations** -- with the version they are scheduled for removal, so they can be prioritised rather than merely noted.
4. **Adoptable additions** -- features that could replace something the project currently hand-rolls.

Everything else -- internal refactors, dependency bumps, contributor lists, docs fixes -- is noise. Do not quote it into the report.

Grep pattern for tier-2 scanning:

```bash
gh release view <tag> --repo <owner>/<repo> --json body --jq '.body' \
  | grep -inE 'break|deprecat|remov|renam|migrat|no longer|must now|drop' | head -20
```

## Step 5: Attribute Every Finding

Each extracted item carries the package and the version that introduced it. "Config option renamed" is not actionable; "`serverExternalPackages` replaced `serverComponentsExternalPackages` in 15.0" tells the reader what to grep for. Then check the project actually uses the affected API before reporting it as required work:

```bash
rg -n 'serverComponentsExternalPackages' --glob '!node_modules'
```

A breaking change the project never touches is worth one line under a "not applicable" note, not a task.
