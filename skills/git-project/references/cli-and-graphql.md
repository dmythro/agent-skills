# gh project + GraphQL Reference

Beyond the everyday board commands in `SKILL.md`: project ids, `item-edit` by ID and for other field types, reading items, ordering, workflows and project settings.

**How the pin was verified** (`SKILL.md`, gh v2.107.0, 2026-12-10): every `gh` subcommand and flag used in this skill against its `--help` on v2.107.0, after the `pkg/cmd` sources were diffed release by release from v2.103.3, the previous pin, since `--help` is generated from them. No flag of a subcommand used here changed: `gh issue create`/`edit`/`list`/`view` and `gh project item-list` changed only how they cache feature detection (v2.106.1), `gh auth refresh` only its help text and how it reads scopes when a refresh is skipped (v2.104).

**Org-owned projects:** the GraphQL project reads in this skill use `viewer { projectV2 }` (the `@me` case). For an org-owned project replace it with `organization(login: "ORG") { projectV2 }`, and `.data.viewer` with `.data.organization` in the `--jq`. Repo-scoped reads (`repository(owner, name)`, REST `repos/{owner}/{repo}/...`) are unaffected.

## Find projects and their IDs

```bash
gh project list --owner @me                        # number, title, ID (PVT_...)
gh project view <num> --owner @me                  # human summary
gh project view <num> --owner @me --format json --jq '{id, title, number}'   # the PVT_ project id
```

## Edit by name: the rest (gh >= 2.97)

For non-draft issues, each call sets one field. A wrong name fails before writing and lists the valid ones (`field "X" not found in project; available fields: ...`, `option "P9" not found on field "Priority"; available options: P0, P1, P2, P3`), so the names need no lookup first. Other field types and unsetting:

```bash
gh project item-edit <num> --owner @me --url <issue-url> --field Estimate --number 3
gh project item-edit <num> --owner @me --url <issue-url> --field Due --date 2026-07-01
gh project item-edit <num> --owner @me --url <issue-url> --field Priority --clear          # unset
```

## Edit by ID (older gh, scripted loops)

The ID form needs the **item id** (`PVTI_...`), the **project id** (`PVT_...`), the **field id**, and -- for single-selects -- the **option id**. It saves the name lookups on every call, which matters in a loop over many items:

```bash
# set a single-select (Status -> In Progress, Priority -> P1, ...)
gh project item-edit --id <itemId> --project-id <projectId> \
  --field-id <fieldId> --single-select-option-id <optionId>

# other field types
gh project item-edit --id <itemId> --project-id <projectId> --field-id <fieldId> --text "..."
gh project item-edit --id <itemId> --project-id <projectId> --field-id <fieldId> --number 3
gh project item-edit --id <itemId> --project-id <projectId> --field-id <fieldId> --date 2026-07-01
gh project item-edit --id <itemId> --project-id <projectId> --field-id <fieldId> --clear     # unset
```

### Field and option ids

```bash
gh project field-list <num> --owner @me --format json \
  --jq '.fields[] | select(.type=="ProjectV2SingleSelectField") | {name, id, options: [.options[] | {name, id}]}'
```

### Resolve an issue's item id

gh's `--jq` is built in (it is **not** the standalone `jq`, so no `--arg`) -- interpolate the issue number directly, or pipe to real `jq`:

```bash
gh project item-list <num> --owner @me --format json \
  --jq '.items[] | select(.content.number==<issueNumber>) | .id'
```

## Read items

```bash
gh project item-list <num> --owner @me --format json \
  --jq '.items[] | {id, title, content: .content.number, status, priority}'   # item ids (PVTI_...)
gh project item-list <num> --owner @me --query "-status:Done is:open" --format json   # Projects filter syntax
gh project item-list <num> --owner @me --field Status --field Priority   # extra TABLE columns only
```

The JSON carries each project field's value under its **lowercased** name (`status`, `priority`), plus `milestone` (`{title, dueOn, description}`), `labels`, `repository` and `content` (`type`, `number`, `url`). `--field` adds table columns only: combined with `--format` it fails with `cannot use --format with --field or --field-id`.

### Items with their issue metadata (Type, Milestone, parent)

`item-list` gives the milestone but not the issue type or the parent epic -- read those through the items' content in GraphQL:

```bash
gh api graphql -f query='{ viewer { projectV2(number: <num>) { items(first: 50) { nodes { id content { ... on Issue { number title state issueType { name } milestone { title number dueOn } parent { number } } } } } } } }' \
  --jq '[.data.viewer.projectV2.items.nodes[] | {item: .id, issue: .content.number, type: .content.issueType.name, milestone: .content.milestone.title, epic: .content.parent.number}]'
```

`issueType` is null on personal-repo issues, `milestone`/`parent` are null when unset.

## Roadmap ordering

There is no `gh` subcommand to reorder items; use the GraphQL mutation (move an item just after another, or to the top with `afterId` omitted):

```bash
gh api graphql -f query='mutation($p:ID!,$i:ID!,$a:ID){
  updateProjectV2ItemPosition(input:{projectId:$p, itemId:$i, afterId:$a}){ clientMutationId } }' \
  -f p=<projectId> -f i=<itemId> -f a=<afterItemId>
```

## Reading workflows (to see what's enabled)

```bash
gh api graphql -f query='{ viewer { projectV2(number: <num>) {
  workflows(first: 30) { nodes { number name enabled } } } } }' \
  --jq '.data.viewer.projectV2.workflows.nodes[] | "\(if .enabled then "on " else "off" end) \(.name)"'
```

Workflows can be **listed** and **deleted** (`deleteProjectV2Workflow`) but **not created or toggled** via API -- enable them in the UI (`project-setup.md`).

## Project settings

```bash
gh project edit <num> --owner @me --title "..." --readme "..."          # title / README / visibility
gh project mark-template <num> --owner @me                              # mark as a reusable template
```

Copying a template project: `project-setup.md`, 2. The two views.
