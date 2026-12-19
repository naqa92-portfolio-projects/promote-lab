# Rolling back, fixing fast

## The new version is bad

**During the canary**, there is nothing to do: traffic returns to the old version by itself. Git then describes a version production does not serve. Revert the PR, or the next production change would start from there.

**After the canary**, revert the production PR:

```bash
devbox run -- task demo:rollback
```

The old image is already attested, so it is accepted. Argo Rollouts recognises a recent version and skips the steps: it has already proven itself. In this lab, v1 fully replaces v3 11 seconds after the merge.

## Production needs a fix now

The fix takes the same path as everything else: integration, staging, then the production PR. There is no shortcut, because a shortcut would also let an untested image through. The fastest option is still to roll back first, then fix without pressure.

This requires two habits:

- **`main` is always releasable**: unfinished work is hidden behind a setting, not kept in a branch. Otherwise the fix ships whatever was waiting.
- **A version stays compatible with the previous one**: during a canary both run together, and a rollback restarts the old one.

## A check failed

| Symptom | Where to look |
|---|---|
| Red `integration/smoke` or `staging/smoke` status on the commit | `kubectl -n integration logs -l job-name --tail=20` |
| Nothing moves, no status, no preview | the `GITHUB_STATUS_TOKEN` token is missing or expired: `task token` |
| The preview does not answer | `kubectl -n pr-<n> get pods`: `ImagePullBackOff` until the PR's CI has published the image |
| The production PR does not open | the Actions tab, `promote` workflow |
| The canary is aborted | `kubectl -n prod describe analysisrun`: it holds the measured value |
| No new pod in production | `kubectl -n prod get events`: Kyverno's message says what is missing |
| `check` fails on a PR | `deploy/` does not come from the chart: run `./scripts/render.sh <env>` |
