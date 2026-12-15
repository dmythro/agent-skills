# Native Sub-Issues (Parent / Child)

Beyond linking and moving (`SKILL.md`, Playbooks): unlinking, the REST and GraphQL fallbacks, reading an issue's parent, and the batch limit.

## Unlink (gh >= 2.94)

```bash
gh issue edit <epic> --remove-sub-issue <child>            # unlink from this parent
gh issue edit <child> --remove-parent                      # unlink from whatever its parent is
```

## REST fallback (older gh, or scripting by database id)

### The database-id requirement

The sub-issues REST API identifies the child by its **database `id`** (a large integer like `4573108877`), **not** its issue number and **not** its `node_id` -- unlike the native `gh` flags, which take numbers or URLs. Always resolve it first:

```bash
gh api repos/{owner}/{repo}/issues/<number> --jq .id --method GET     # -> 4573108877
```

### List a parent's children

```bash
gh api repos/{owner}/{repo}/issues/<epic>/sub_issues --jq '.[] | {number, id, state, title}' --method GET
```

Returns each child's `number` and `id` -- the `id` is what you pass to re-parent.

### Add a child (link)

```bash
gh api --method POST repos/{owner}/{repo}/issues/<parent>/sub_issues \
  -F sub_issue_id="$(gh api repos/{owner}/{repo}/issues/<child> --jq .id)"
```

`-F` (not `-f`) sends `sub_issue_id` as a number. On POST the child must not already have a parent -- unlike the native flags, REST does not re-parent implicitly (DELETE from the old parent first).

### Remove a child (unlink)

Note the **singular** `sub_issue` on DELETE (vs. plural `sub_issues` on POST/GET):

```bash
gh api --method DELETE repos/{owner}/{repo}/issues/<parent>/sub_issue \
  -F sub_issue_id="$(gh api repos/{owner}/{repo}/issues/<child> --jq .id)"
```

## Find an issue's current parent

The issue REST object does **not** expose its parent -- query it with GraphQL:

```bash
gh api graphql -f query='{ repository(owner:"{owner}",name:"{repo}"){ issue(number:<child>){ parent { number title } } } }' \
  --jq '.data.repository.issue.parent.number // "none"'
```

## GraphQL alternative

The REST endpoints above are simplest. The GraphQL equivalents are `addSubIssue` / `removeSubIssue` mutations (they take node IDs, not database ids):

```bash
gh api graphql -f query='mutation($p:ID!,$c:ID!){ addSubIssue(input:{issueId:$p, subIssueId:$c}){ issue { number } } }' \
  -f p=<parent-node-id> -f c=<child-node-id>
```

## Batch limit

Sub-issue mutations are rate/size limited to roughly **25 per request/burst** -- larger batches return `RESOURCE_LIMITS_EXCEEDED`. When wiring up a big epic or migrating a repo, chunk the links into groups of ~25 and let each settle.
