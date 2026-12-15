# Issue Types and Milestones

Beyond setting them on an issue and the milestone commands in `SKILL.md` (Critical Rule 4, Playbooks): the org's type catalog, type queries, the rest of milestone CRUD, and how both show on the board.

## Issue Types

Issue types are defined at the **organization** level (Settings -> Planning -> Issue types) and apply to every repo in the org. Defaults: `Task`, `Bug`, `Feature`; orgs can add custom types (e.g. `Epic`). Personal (user-owned) repos have none. Types are matched by name, case-insensitive; one type per issue.

### Query and filter

```bash
gh issue list --type Task --json number,title             # filter by type
gh api orgs/{org}/issue-types --method GET                             # list the org's types (read-only)
gh api repos/{owner}/{repo}/issues/<n> --jq '.type.name' --method GET  # a single issue's type
```

GraphQL: `issueType { name }` on `Issue`; the org's catalog is `organization(login: "ORG") { issueTypes(first: 20) { nodes { name isEnabled } } }`.

Managing the catalog itself (create/update/delete a type) is org-admin REST: `POST/PUT/DELETE /orgs/{org}/issue-types[/{id}]`.

### Types on the board

In any project view, `Type` is available as a column, and works in **group by**, **slice by**, and filters (`type:Bug`). This is what replaces `bug`/`feature`/`task` labels: zero label noise, consistent colors, and the grouping is native.

## Milestones

A milestone is a repo-scoped bucket, and **per repo**: a multi-repo project shows them all in one column, but a milestone can't span repos (unlike the project's own fields).

### List, edit, delete

```bash
# list open (default); ?state=all / ?state=closed for the rest
gh api repos/{owner}/{repo}/milestones --jq '[.[] | {number, title, due_on, open_issues, closed_issues}]' --method GET
# edit (state=open reopens a closed one)
gh api --method PATCH repos/{owner}/{repo}/milestones/<N> -f due_on="2026-09-01T00:00:00Z"
# delete (issues lose the association; usually prefer closing)
gh api --method DELETE repos/{owner}/{repo}/milestones/<N>
```

### PRs and index lag

```bash
gh pr create --title "..." --milestone "v1.0"       # PRs take milestones too
```

A just-assigned milestone can take a few seconds to show up in `gh issue list -m` results (search-index lag) -- don't treat an immediate empty list as failure.

### Milestones on the board

`Milestone` is a built-in project column: group, slice, or filter by it (`milestone:"v1.0"`). A milestone-grouped view is the release board; combined with the Epic view you get both axes without any extra project fields.
