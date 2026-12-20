# Rolling back, fixing fast

## The new version is bad

**During the canary**, there is nothing to do: traffic returns to the old version by itself. Argo CD then retries the sync a few times, without giving it any traffic back: the route in Git sends everything to the old one. Git then describes a version production does not serve. Revert the PR, or the next production change would start from there.

**After the canary**, revert the production PR:

```bash
devbox run -- task demo:rollback
```

The old image is already attested, so it is accepted. Argo Rollouts recognises a recent version and skips the steps: it has already proven itself. In this lab, v26 fully replaces v29 19 seconds after the merge. The database keeps [the schema of v29](database.md).

## Production needs a fix now

The fix takes the same path as everything else: staging, then the production PR. There is no shortcut, because a shortcut would also let an untested image through. The fastest option is still to roll back first, then fix without pressure.

This requires two habits:

- **`main` is always releasable**: unfinished work is hidden behind a setting, not kept in a branch. Otherwise the fix ships whatever was waiting.
- **A version stays compatible with the previous one**: during a canary both run together, and a rollback restarts the old one [on the new schema](database.md).

## A check failed

| Symptom | Where to look |
|---|---|
| Red `staging/smoke` status on the commit | `kubectl -n staging logs -l job-name --tail=20` |
| Nothing moves, no status, no preview | the `GITHUB_STATUS_TOKEN` token is missing or expired: `task token` |
| The preview does not answer | `kubectl -n pr-<n> get pods`: `ImagePullBackOff` until the PR's CI has published the image |
| The production PR does not open | the Actions tab, `promote` workflow |
| The deployment waits, no new pod | `kubectl -n <env> describe atlasmigration app`: it holds PostgreSQL's message |
| The canary is aborted | `kubectl -n <env> describe analysisrun`: it holds the measured value |
| No new pod | `kubectl -n <env> get events`: Kyverno's message says what is missing |
| `check` fails on a PR | `deploy/` does not come from the chart: run `./scripts/render.sh <env>` |
