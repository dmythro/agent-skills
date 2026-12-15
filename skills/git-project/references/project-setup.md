# Project Setup and Migration

What's scriptable (`gh`/GraphQL) vs. the small one-time UI step (views + workflow toggles, which have no API -- `SKILL.md`, Critical Rule 5).

## 1. Create the project + fields (scripted)

```bash
gh project create --owner @me --title "Roadmap"            # note the new number
# Check which FIELDS the new project already has before adding any -- Status ships built in
# (Todo / In Progress / Done), and some templates/orgs already include Priority:
gh project field-list <num> --owner @me --format json --jq '[.fields[].name]'
# Add Priority only if missing:
gh project field-create <num> --owner @me --name "Priority" --data-type SINGLE_SELECT \
  --single-select-options "P0,P1,P2,P3"
# Optional: a coarse phase/stage field
gh project field-create <num> --owner @me --name "Stage" --data-type SINGLE_SELECT \
  --single-select-options "Now,Next,Later,Backlog"
gh label create epic --color B60205 --description "Roadmap epic"
gh project link <num> --owner @me --repo {owner}/{repo}    # surface it in the repo's Projects tab
```

`--data-type` is one of `TEXT | SINGLE_SELECT | DATE | NUMBER`. `gh project link` only surfaces the project on the repo -- it does **not** auto-add issues; that's a workflow (step 3).

Do **not** create `Type` or `Milestone` project fields -- both are built-in mirrors of issue metadata (Critical Rule 4). For an **org**, confirm issue types once (`gh api orgs/{org}/issue-types --method GET`; `types-and-milestones.md`) and use `--type` instead of type labels. Seed a milestone per near-term deliverable (`SKILL.md`, Milestones).

## 2. The two views (one-time UI -- no API)

Views can't be created, renamed, laid out, filtered or sorted via the API. In the project, open the view tabs (`+` to add):

- **Epic** -- rename the default "View 1" to `Epic`. Layout: **Table** (or Board). **Group by: Parent issue** so each epic shows its sub-issue tree. This is the roadmap.
- **Upcoming** -- add a view named `Upcoming`. **Filter:** `-status:Done` (hide finished). **Sort:** `Priority` ascending (so `P0` is on top). Optionally group by `Status`. This is the "what's critical and open" view.

If you set up many repos under one account, skip this each time by copying a project that already has these views -- copy clones fields + views (mark the source with `gh project mark-template`, `cli-and-graphql.md`):

```bash
gh project copy <template#> --source-owner @me --target-owner @me --title "..."
```

## 3. Native workflows (one-time UI toggles -- no API)

Project -> Settings -> **Workflows**. Enable (all ship disabled). The first block makes board Status and issue state sync **both ways** -- that's what makes the board feel fluid instead of hand-driven:

- **Item added to project** -> Set `Status: Todo` -- new items start in Todo.
- **Item reopened** -> Set `Status: Todo` -- reopened work returns to the queue.
- **Item closed** -> Set `Status: Done` -- closing an issue advances the board (Critical Rule 3).
- **Auto-close issue** -- setting `Status: Done` on the board closes the issue (the reverse direction of *Item closed*).
- **Auto-add sub-issues to project** -- when an epic is on the board, its native children join automatically (pairs with the epic model so you only add the epic).
- **Pull request merged** -> Set `Status: Done` -- merging the linked PR finishes the item.
- *(optional)* **Pull request linked to issue** -> Set `Status: In Progress` -- opening a PR that references the issue moves it on the board.
- *(optional)* **Auto-add to project** -- watch `{owner}/{repo}` and add every new matching issue, so you never `item-add` by hand.

The API can list them (`cli-and-graphql.md`, Reading workflows); toggle them in the UI, once.

## 4. Verify

```bash
gh project field-list <num> --owner @me --format json --jq '[.fields[].name]'   # Status, Priority, Stage...
gh api graphql -f query='{ viewer { projectV2(number: <num>) { views(first:10){nodes{name layout}}
  workflows(first:30){nodes{name enabled}} } } }' \
  --jq '{views:[.data.viewer.projectV2.views.nodes[].name], on:[.data.viewer.projectV2.workflows.nodes[]|select(.enabled)|.name]}'
```

Expect views `["Epic","Upcoming"]` and the workflows above enabled. (Org-owned project: `cli-and-graphql.md`, Org-owned projects.)

## Migrating an existing repo's issues

For a repo with loose issues and no structure:

1. **Survey.** `gh issue list --repo {owner}/{repo} --state open --limit 200 --json number,title,labels,milestone` and `gh project field-list`/`item-list --format json` to see what exists.
2. **Backfill setup.** Add the `Priority` field, `epic` label, milestones for near-term scopes, and (if missing) enable the native workflows (steps 1-3).
3. **Define epics.** Create `Epic:`-titled, `epic`-labeled issues for each theme (or relabel existing umbrella issues).
4. **Home every issue.** Link each loose issue under exactly one epic as a native sub-issue, in chunks of ~25 (`sub-issues.md`, Batch limit); re-parent any that are under the wrong one. Don't home duplicates -- close them against the original (`gh issue close <n> --duplicate-of <original>`, `SKILL.md`).
5. **De-label into native metadata** (org repos). Map type-ish labels to issue types (`bug` -> `--type Bug`, `enhancement`/`feature` -> `--type Feature`, `task`/`chore` -> `--type Task`), assign milestones where scope is known, then delete the now-redundant labels.
6. **Seed the board.** Add the epics (children auto-add if the workflow is on, else add each); set `Status` from open/closed state and `Priority` per item.
7. **Confirm** with the verify query above, then eyeball the Epic and Upcoming views.
