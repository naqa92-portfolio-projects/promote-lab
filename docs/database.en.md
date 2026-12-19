# Changing the database

An image is replaced, a database is transformed. Each environment has its own, and a version arrives with its migrations: from the same commit, tested in staging, reviewed in the same production PR.

## A version and its migrations

```mermaid
flowchart LR
  B["<b>1. Database</b><br/>PostgreSQL ready"] --> M["<b>2. Migrations</b><br/>applied"]
  M --> A["<b>3. Application</b><br/>canary"]
  M -.->|failure| S["the current version<br/>keeps running"]
```

| Step | Who does it |
|---|---|
| Write | a SQL file in `migrations/sql` of `promote-lab-app`, next to the code that needs it |
| Carry | CI adds them to `deploy/staging/` along with the digest; the promotion copies them to production |
| Check | `check` compares `deploy/<env>/migrations.yaml` with the commit recorded in the image |
| Apply | Atlas Operator, before the application: Argo CD waits until it is done |

PostgreSQL is managed by CloudNativePG. Argo CD can create and change it, never delete it: if its manifest leaves Git, the database stays.

## Two versions on one schema

During a canary, the old and the new version read the same database. A migration must therefore never break the version in place: add first, remove in a later version.

```sql
-- The default lets the previous version write notes without knowing about the column.
ALTER TABLE notes ADD COLUMN author text NOT NULL DEFAULT 'anonyme';
```

CI checks this before the merge: it runs the production image on the new schema. An added column passes, and the canary confirmed it: 3,320 requests served by both versions, no error. A renamed column stops the PR:

```text
base illisible : column "text" does not exist
```

## What happens when it fails

| Situation | Result | Observed |
|---|---|---|
| The migration fails on existing data | it is rolled back entirely and blocks the deployment; the old version carries on | 104 requests out of 104 succeeded, data intact |
| The new version is bad | reverting the production PR brings the image back; schema and data stay | v26 back in 19 s on the schema of v29, 1,700 requests without an error |
| The database manifest disappears from Git | Argo CD reports the difference and deletes nothing | `PruneSkipped`, same database |

The first case passes every CI check: its database is new, without the data that causes the problem. Staging, whose database has a past, stops it before production.

## Trying it

Each preview gets its own empty database, with the migrations of its branch. It disappears with the PR.

```bash
devbox run -- task dev     # the application, PostgreSQL and the migrations
devbox run -- task hash    # after adding a SQL file
devbox run -- task test    # on a new, migrated database
devbox run -- task compat  # does the production image still work?
```
