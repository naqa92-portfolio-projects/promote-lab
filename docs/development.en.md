# Before the merge

Try changes locally before opening a PR. Once the PR is open, you can request a temporary URL for review.

## On your machine

In `promote-lab-app`:

```bash
devbox run -- task dev    # http://localhost:8080
```

The command also starts PostgreSQL and applies the [migrations](database.md): 6 s in all, with the images already there.

| What changes | What happens | Measured time |
|---|---|---|
| `main.py` | the application restarts, still in the same image | 2 s |
| `Dockerfile` or dependencies | Compose rebuilds the image and starts it again | 2 to 6 s |

The code is mounted into the container: you develop in the image that will ship, without rebuilding it for each attempt.

### Optional local cluster with kind and Tilt

Compose remains the default. To try unpushed code in a pod, follow the [kind and Tilt walkthrough in the app repository](https://github.com/naqa92-portfolio-projects/promote-lab-app#variante-locale-avec-kind-et-tilt). Tilt syncs `main.py` and restarts Python in the same pod. The disposable cluster runs separately from the delivery cluster. No commit or PR label is required.

## In the PR

Adding the `preview` label to a `promote-lab-app` PR is enough. Inside the cluster, Argo CD reads the list of PRs every 30 seconds and creates an environment for each one:

```mermaid
flowchart LR
  L["<b>PR</b><br/>preview label"] --> CI["<b>CI</b><br/>test, build, scan"]
  CI -->|"image of the commit"| N["<b>pr-4</b><br/>its own namespace"]
  L -->|"read by Argo CD"| N
  N --> U["pr-4.localtest.me"]
```

| Action | Result | Measured time |
|---|---|---|
| Open a PR with the label | the preview answers | 3 min 38 s, of which 2 min 55 s of CI |
| Push a commit | the preview moves to the new commit, the old one answers until then | 2 min 30 s |
| Remove the label or close the PR | the environment is deleted, namespace included | 70 s |
| Close the PR | its images leave the registry | 13 s |

The page shows the PR's commit, and its colour changes with it:

![A preview, with the PR number and its commit](img/preview.png)

A preview cannot go any further:

- **Its Argo CD project only reaches `pr-*` namespaces**, never staging or production.
- **Its image is only for trying things out**: unsigned, so Kyverno refuses it in production. The one that goes from staging to production is built once, after the merge.
- **A PR from a fork does not get one**: CI does not publish an image for unknown code.

## Showing it to someone

The cluster runs on one machine, and the `localtest.me` address only leads there from that machine. To share a preview for the time of a review:

```bash
devbox run -- task preview:share PR=4
```

`cloudflared` prints a public `trycloudflare.com` address, with no account. It leads to this preview only and disappears with Ctrl+C.
