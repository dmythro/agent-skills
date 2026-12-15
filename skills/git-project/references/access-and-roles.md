# Access and Roles

Who may work the board, as opposed to which token scope your automation holds (`SKILL.md`, Critical Rule 6 and Give a Teammate Access). A scope error blocks **you**; a role gap blocks the **teammate** you set the board up for: missing buttons in the UI, while the same call over the API fails with a 403, or a 404 that hides the resource.

## The two gates

Repo role and project role are **independent**. Neither implies the other.

| What the person does | Gate | Minimum role |
|----------------------|------|--------------|
| Open an issue, comment | Repo | Read |
| Apply/dismiss labels | Repo | **Triage** |
| Assign people, close/reopen, apply milestones | Repo | **Triage** |
| Add or remove sub-issues (the epic tree) | Repo | **Triage** |
| Create, edit, delete labels or milestones | Repo | Write |
| Edit anyone's comments, transfer an issue | Repo | Write |
| Delete an issue | Repo | Admin |
| See the board | Project | Read |
| Set Status, Priority, any project field | Project | **Write** |
| Add fields, edit views, toggle workflows | Project | Admin |

Repo Triage + project Write is the default grant, even for a non-coder running the roadmap: Write on the repo only adds code push and the power to rewrite other people's issue text.

Sub-issues sit at Triage by documented rule: *"People with at least triage permissions for a repository can add sub-issues."* This is the gate that makes an epic tree unbuildable for a Read-only collaborator -- and the one most often mistaken for a bug in the sub-issue UI.

## Diagnose "they cannot set labels / assign / relate"

```bash
# THE authoritative read -- role_name, not permission
gh api repos/{owner}/{repo}/collaborators/<user>/permission --jq '{permission, role_name}' --method GET
```

**Trap:** `.permission` is the legacy field and only ever reports `read`/`write`/`admin` -- a triage collaborator reads back as `"permission": "read"`. Always judge by `.role_name`. Checking the wrong field makes a correct triage grant look like it failed.

Then find where the access comes from:

```bash
gh api orgs/<org> --jq '.default_repository_permission' --method GET                  # base role for every member
gh api orgs/<org>/teams/<team>/repos --paginate --jq '.[] | {repo: .full_name, role: .role_name}' --method GET
gh api "repos/{owner}/{repo}/collaborators?affiliation=direct" --paginate --jq '.[] | {login, role: .role_name}' --method GET
```

Effective permission is the **highest** of org base, team grant, and direct grant. A stale direct `read` is harmless; a stale direct `write` silently outranks the team and hides a downgrade.

**Paginate every list read.** REST returns 30 items per page, so a bare `gh api .../collaborators` or `.../members` answers for the first page only and quietly omits the rest -- which turns an access audit or a 2FA preflight into a false all-clear. Add `--paginate`, and emit one record per line (`--jq '.[].login'`) rather than per-page arrays (`--jq '[.[].login]'`), which `--paginate` would hand back as several separate arrays to reassemble.

## Grant repo access (prefer teams)

**Every grant and revoke in this file is the user's decision:** show the exact command and what it grants or removes, and run it only on their explicit yes.

```bash
gh api --method PUT orgs/<org>/teams/<team>/memberships/<user> -f role=member
gh api --method PUT orgs/<org>/teams/<team>/repos/{owner}/{repo} -f permission=triage
```

`permission` takes `pull | triage | push | maintain | admin`. Grant **per repo** -- the team's own `permission` field (`PATCH /orgs/<org>/teams/<team>`) is only the default applied to repos added later, and it accepts just `pull|push|admin`, so triage is unreachable there.

Direct grant, when a team is overkill:

```bash
gh api --method PUT repos/{owner}/{repo}/collaborators/<user> -f permission=triage
```

A repo owned by a personal account has no roles: a collaborator gets write access, and `permission` is ignored (valid only on organization-owned repos). Triage needs an org repo.

Grant before you revoke. Add the team access first, verify `role_name`, then drop redundant direct grants so the team is the single source of truth:

```bash
gh api --method DELETE repos/{owner}/{repo}/collaborators/<user>
gh api repos/{owner}/{repo}/collaborators/<user>/permission --jq .role_name --method GET   # still triage, via the team
```

## Grant project access (GraphQL only)

Use `updateProjectV2Collaborators`; roles are `NONE | READER | WRITER | ADMIN`, and each entry takes either a `userId` or a `teamId`. The caller needs **Admin on the project** (org owners have it); admin on the repo or maintainer of the team does not count -- the two gates cut both ways.

```bash
projectId=$(gh project view <num> --owner <org> --format json --jq .id)
teamId=$(gh api graphql -f query='{ organization(login:"<org>"){ team(slug:"<team>"){ id } } }' \
  --jq '.data.organization.team.id')

gh api graphql -f query='mutation($p:ID!,$t:ID!){
  updateProjectV2Collaborators(input:{projectId:$p, collaborators:[{teamId:$t, role:WRITER}]}){
    collaborators(first:20){ nodes{ __typename ... on Team { slug } ... on User { login } } } } }' \
  -f p=$projectId -f t=$teamId
```

Grant an individual with `{userId: "<id>", role: WRITER}` (`gh api graphql -f query='{ user(login:"<login>"){ id } }'`).

**`role: NONE` removes only that one direct grant.** It does not touch access the person keeps through a team that holds a grant, or through the project's base role. Revoking someone for real is three checks: drop the direct grant, remove them from any granted team, and -- if the base role is `Read` or higher -- lower it. Dropping the direct grant alone and calling it revoked is the mistake this ordering exists to prevent.

**There is no complete API read for project access.** `ProjectV2` exposes no `collaborators` field, and the mutation's return payload echoes back **only the collaborators you passed in** -- verified: a one-team grant returns `totalCount: 1` on a project that also has three individual collaborators. Do not treat that payload as the access list. The one readable piece is **team** grants: `Team.projectsV2(minPermissionLevel: READ | WRITE | ADMIN)` lists the projects the team reaches at that level or higher (verified: a team granted Admin on one project lists it at all three levels), which is how to confirm a team grant landed -- paginated like any other list read, or a project past the first page reads as no access. Per-user grants and the base role have no read at all, so the UI's **Manage access** page is the only complete view -- audit access there and never conclude "nobody else has access" from the CLI.

```bash
gh api graphql -f query='query($endCursor:String){ organization(login:"<org>"){ team(slug:"<team>"){ projectsV2(first:100, after:$endCursor, minPermissionLevel: WRITE){ nodes{ number title } pageInfo{ hasNextPage endCursor } } } } }' --paginate --jq '.data.organization.team.projectsV2.nodes[]'   # <num> listed = Write or higher
```

**Base role** -- what every org member gets on the project -- is **UI-only**: Project -> ... -> Settings -> Manage access -> Base role (`No access | Read | Write | Admin`). It is neither readable nor settable through the API.

Effective access is the **maximum** of the base role and every explicit grant, so a grant can only add. The trap: if the base role is already `Write`, every org member can edit the board and your team grant changes nothing -- it looks like team-gated access while being open to the whole org. A project whose access is meant to come from teams needs base role `No access`, set in the UI, with the team grant in place first. Always read the base role off that page before concluding the board is gated.

## Scopes for these operations

| Operation | Scope |
|-----------|-------|
| Read repo roles | `repo` |
| Read org + team membership | `read:org` |
| Team membership grants | `admin:org` (fine-grained: org `Members: write`); caller must be an org owner or a team maintainer |
| Team repo grants | `admin:org` (fine-grained: repo `Administration: write` + org `Members: read` + repo `Metadata: read`); caller must have admin on the repo and be able to see the team |
| Project collaborators (`updateProjectV2Collaborators`) | `project`; caller must be a project Admin or an org owner |

`admin:org` is not part of a default `gh` login, and it is the team grants that need it -- `write:org` does not cover teams. It lets the token fully manage the org, its teams, projects and memberships, so propose it only for a grant or a revocation the user asked for. Adding it needs an interactive device flow the **user** must run themselves (the fine-grained permissions above apply to a fine-grained token, supplied through `GH_TOKEN` or `gh auth login --with-token`; `gh auth refresh` deals in classic scopes):

```bash
gh auth refresh -h github.com -s admin:org
```

## Why a team, even for three people

A team is one grant point instead of N. It costs nothing and pays off immediately:

- One membership change grants repo role **and** project role -- a new teammate inherits both.
- `@org/team` mentions the whole group on an issue.
- One list to audit when someone leaves; removing them from the team revokes everything at once.
- `default_repository_permission: none` becomes safe (`org-settings.md`): access is explicit and team-derived, so a repo added to the org later is not auto-readable by everyone.

Nested teams are worth it only once distinct roles appear (say a dev team on Write beside a product team on Triage). Until then, one team.
