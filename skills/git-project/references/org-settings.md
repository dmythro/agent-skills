# Org Settings

Org-wide member privileges and the 2FA requirement -- the hardening around the grants in `access-and-roles.md`. `PATCH /orgs/<org>` takes `admin:org` **or** `repo` (classic token), and the caller must be an org owner.

## Settings that REST silently ignores

`GET /orgs/<org>` returns these, but `PATCH` **accepts the request, returns 200, and leaves the value unchanged** -- they are absent from the endpoint's request schema and are UI-only:

- `members_can_change_repo_visibility`
- `members_can_delete_repositories`
- `members_can_create_teams`, `members_can_delete_issues`
- `two_factor_requirement_enabled`

UI: Organization -> Settings -> Member privileges (2FA lives under Settings -> Authentication security).

One more is returned by GET and cannot be changed **anywhere** on a Free or Team org: **`members_can_invite_outside_collaborators`**. Restricting outside-collaborator invitations to owners is a **GitHub Enterprise Cloud** feature, so on other plans the toggle is absent from Member privileges and the field is permanently `true`. Do not report it as an unfinished hardening step -- check the org's plan (`gh api orgs/<org> --jq .plan.name`) first. It is also narrower than it sounds: only someone with **admin on a repository** can invite an outside collaborator, so an org whose members top out at triage/write and cannot create repositories has no one able to use it regardless.

## Settings PATCH does change

PATCH **does** accept `default_repository_permission` (`read|write|admin|none`), `members_can_create_repositories`, and `members_allowed_repository_creation_type`. Each changes access for every member: show the user the PATCH and its effect, and send it only on their explicit yes. Because the silent-ignore failure mode exists, **always re-read after a PATCH** instead of trusting the response body:

```bash
gh api --method PATCH orgs/<org> -f default_repository_permission=none -F members_can_create_repositories=false
gh api orgs/<org> --jq '{default_repository_permission, members_can_create_repositories}' --method GET   # confirm
```

## Before enabling the 2FA requirement

It lands differently on two populations:

- **Members and billing managers** without 2FA keep their membership but **lose access to org resources** until they enable it. They are not removed and need no re-invite.
- **Outside collaborators** without 2FA **are removed** and lose repository access. An owner can reinstate them within three months once they enable 2FA.

List both before flipping it (paginated, `access-and-roles.md`), and warn the billing managers, whom neither lists (Settings > Billing and licensing > Additional billing details):

```bash
gh api "orgs/<org>/members?filter=2fa_disabled" --paginate --jq '.[].login' --method GET               # locked out until they enable
gh api "orgs/<org>/outside_collaborators?filter=2fa_disabled" --paginate --jq '.[].login' --method GET # removed on enable
```
