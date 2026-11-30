<!--
=============================================================================
File        : README.md
Assignment  : DSO202 Assignment 4
Descriptor  : Unit IV 4.1-4.4 (GitOps with Argo CD)
Purpose     : Assignment report: what this repository is, what was built and
              observed in Tasks 1-9 (with screenshots), the pinned versions,
              how to build the whole environment from an empty machine, how to
              clean up, how credentials are handled, and the answers Q1 to Q6.
=============================================================================
-->

# DSO202 Assignment 4 — GitOps Delivery of the Task Tracker with Argo CD

## 1. Purpose

This repository is the **single source of truth** for the three-tier Task Tracker
(frontend, backend, PostgreSQL) built in Assignments 1–3. Nobody deploys it with
`helm install` or `kubectl apply` any more. Argo CD runs inside the cluster, polls
this repository every 60 seconds, and makes the cluster match it:

| Environment | Namespace | Application | Git revision | Sync | Frontend |
|---|---|---|---|---|---|
| dev | `dso202-dev` | `tasktracker-dev` | branch `main` | automated, prune, self-heal | <http://localhost:30080> |
| staging | `dso202-staging` | `tasktracker-staging` | a tag (`v1.x.y`) | **manual** (promotion gate) | `kubectl port-forward` → <http://localhost:8081> |

Only two directories are ever applied by hand, once per cluster: `bootstrap/argocd`
(Argo CD itself) and `bootstrap/root` (the `platform` AppProject and the `root`
Application). Everything else — the `dso202` project, the Sealed Secrets controller,
namespaces, quotas, RBAC, credentials and both Task Tracker environments — is created
by Argo CD from `argocd/` (app-of-apps).

Command output proving each task is in [docs/evidence.md](docs/evidence.md).

> **Status (30 November 2026).** All tasks (1–9) are complete; the report is in section 2.
> Task 7 used self-built stand-in `1.1` images because the published `1.1` images do not
> exist. See section 2.7.

### Layout

```
DSO202_Assignment_4/
├── .gitignore                    keeps keys and plaintext Secrets out of Git (first commit)
├── cluster/kind-cluster.yaml     3-node kind cluster, host port 30080 mapped
├── bootstrap/                    applied by hand, once per cluster
│   ├── argocd/                   Argo CD v3.5.6 via Kustomize + 2 ConfigMap patches
│   └── root/                     'platform' AppProject + 'root' Application
├── argocd/                       watched by the root Application
│   ├── projects/dso202.yaml      least-privilege workload project
│   └── applications/             sealed-secrets, platform-{dev,staging}, tasktracker-{dev,staging}
├── platform/{dev,staging}/       namespace, quota + limits, RBAC, SealedSecret
├── charts/tasktracker/           the Task Tracker Helm chart (identical in both environments)
├── environments/{dev,staging}/   values.yaml: everything that differs per environment
├── docs/evidence.md              command output for every task
└── docs/task7-standin/           build files of the self-built 1.1 stand-in images (Task 7)
```

Sync waves in the root Application: `dso202` project (−3) → `sealed-secrets` (−2) →
`platform-dev`, `platform-staging` (−1) → `tasktracker-dev`, `tasktracker-staging` (0).
Inside the chart: database (0) → backend (1) → frontend (2) → PostSync smoke test.

## 2. Implementation report

This section reports what was built in each task, what was observed, and the screenshot that shows
it. The full, unedited command output for every step is in [docs/evidence.md](docs/evidence.md).
Times are local (UTC+6). Tasks 1–6, 8 and 9 were recorded on 29 November 2026, and Task 7 on
30 November 2026.

| Task | Topic | Result |
|---|---|---|
| 1 | Chart, environment values, kind cluster | ✅ chart contract C1–C11 met, `helm lint` clean |
| 2 | Argo CD v3.5.6 installed declaratively | ✅ 7 Pods Running, UI and CLI sign-in |
| 3 | AppProjects and the root Application | ✅ `dso202` created by the root; `platform` by hand |
| 4 | Sealed Secrets and the platform layer | ✅ credentials sealed per namespace, no plaintext in Git |
| 5 | Dev (`main`, automated) and staging (tag, manual) | ✅ both Healthy, waves 0 → 1 → 2 → smoke test |
| 6 | Read-only `reviewer` account | ✅ view and logs allowed, sync denied |
| 7 | Release, faulty release, revert, fix forward | ✅ 6 PRs, tags `v1.1.0` / `v1.2.0` (stand-in images, see 2.7) |
| 8 | Drift and policy drills | ✅ all four predictions held |
| 9 | Rebuild from Git | ✅ about 3 min 10 s from an empty cluster to a working dev |

### 2.1 Task 1 — Helm chart, environment values and cluster

The Task Tracker chart in `charts/tasktracker/` meets every point of the chart contract:

- **C1–C3:** image tags and the per-tier settings are values, and the credentials come from an
  `existingSecret`. The chart never renders a Secret.
- **C4–C7:** every tier has a readiness probe; the database, backend and frontend are in sync waves
  0, 1 and 2; both Deployments have `progressDeadlineSeconds: 120`; every container has requests
  and limits.
- **C8–C10:** there are no platform kinds in the chart, Ingress is off by default, and the
  frontend uses a NodePort (30080 in dev, 30081 in staging).

`helm lint` passes for both environments, and `helm template` renders only ConfigMap, Deployment,
Service, ServiceAccount and StatefulSet (plus the Job hook added in Task 5). The cluster is a
three-node kind cluster, `dso202-gitops`, on Kubernetes v1.36.1, with host port 30080 mapped for
the dev frontend.

### 2.2 Task 2 — Argo CD installed from Git

Argo CD v3.5.6 is installed with `kubectl apply -k bootstrap/argocd --server-side`. This is a
pinned upstream manifest plus two ConfigMap patches:
- `argocd-cm`: reconciliation every 60 s, the `reviewer` account, and the restored Application
  health check.
- `argocd-rbac-cm`: the reviewer's policy.

All seven Argo CD Pods became Running, and the three `argoproj.io` CRDs were created.
`argocd version` reports v3.5.6 for both the CLI and the server.

![Argo CD UI after sign-in as admin: all six Applications Synced and Healthy](docs/screenshots/task2-argocd-ui.png)

*Figure 1. The Argo CD UI on `localhost:8080` after signing in as `admin`. All six Applications
are Synced and Healthy.*

### 2.3 Task 3 — Projects and the root Application (app of apps)

Only `bootstrap/root` is applied by hand. It contains the `platform` AppProject and the `root`
Application. The root watches `argocd/`, and from there it creates:
- the `dso202` AppProject (wave −3);
- `sealed-secrets` (wave −2);
- `platform-dev` and `platform-staging` (wave −1);
- `tasktracker-dev` and `tasktracker-staging` (wave 0).

`dso202` carries the tracking id `root:argoproj.io/AppProject:argocd/dso202`, which proves it was
created by the root. `platform` has no tracking id, because it was applied by hand. The `dso202`
project is limited to:
- this repository;
- the two namespaces `dso202-dev` and `dso202-staging`;
- no cluster-scoped kinds;
- a whitelist of exactly the kinds the chart renders. ReplicaSet and Pod were added in Task 6.

![root Application tree with the dso202 project and five child Applications](docs/screenshots/task3-root-tree.png)

*Figure 2. The `root` Application tree: the `dso202` AppProject and the five child Applications,
all created from `argocd/` in Git.*

### 2.4 Task 4 — Sealed Secrets and the platform layer

The Sealed Secrets controller (chart 2.20.0, controller 0.40.0) is itself delivered by Argo CD.
Its private sealing key was backed up immediately to `../dso202-keys/`, which is outside the
repository and `chmod 600`.

The database credentials were piped from `kubectl create secret --dry-run` straight into
`kubeseal`, with **strict** scope and separate passwords for dev and staging. Only the encrypted
`tasktracker-credentials.sealed.yaml` files are committed. `platform-dev` and `platform-staging`
deliver these, together with each namespace's ResourceQuota, LimitRange and Roles from
Assignment 2. Both Applications became Healthy once the controller had decrypted the Secrets.
Searching the whole Git history (`git log -p --all -S'<value>'`) for every credential value
returns nothing.

### 2.5 Task 5 — Dev and staging environments

| | Dev | Staging |
|---|---|---|
| Application | `tasktracker-dev` | `tasktracker-staging` |
| Git revision | branch `main` | tag `v1.0.0` (later `v1.1.0`, `v1.2.0`) |
| Sync | automated, prune, self-heal | manual |
| Frontend | NodePort <http://localhost:30080> | port-forward <http://localhost:8081> |

Pods started in wave order: the database first, then the backend only after `tasktracker-db-0`
was Ready, then the frontend, and finally the PostSync `tasktracker-smoke-test` Job, which
passed. A full create / read / update / delete cycle through the dev frontend's `/api/` proxy
returned 200, 200, 200, 204 and then 404 for the deleted task. Staging stayed **OutOfSync** until
it was synced manually, then passed its own smoke test.

![tasktracker-dev resource tree, Synced and Healthy](docs/screenshots/task5-dev-tree.png)

*Figure 3. `tasktracker-dev` Synced to `main` and Healthy. It shows the ConfigMaps, Services,
ServiceAccounts, both Deployments with their ReplicaSets and Pods, the database StatefulSet, and
the PostSync smoke-test Job.*

![Dev frontend on localhost:30080](docs/screenshots/task5-dev-frontend.png)

*Figure 4. The dev frontend on NodePort 30080, with "BACKEND + DB ONLINE" and a task created
through the UI.*

![Staging frontend on localhost:8081](docs/screenshots/task5-staging-frontend.png)

*Figure 5. The staging frontend through `kubectl port-forward` on port 8081. Its tasks differ from
dev's, because staging has its own database, credentials and namespace.*

### 2.6 Task 6 — Read-only `reviewer` account

`reviewer` is a local Argo CD account. Its policy in `argocd-rbac-cm` grants only three
permissions, all scoped to the `dso202` project:
- `applications, get, dso202/*`
- `projects, get, dso202`
- `logs, get, dso202/*`

`policy.default` is empty, so anything not listed is denied.

Logs did not appear at first, even though `can-i get logs` answered `yes`. The reason is that
Argo CD hides resource-tree children whose kind the project does not permit, so the Pods were not
part of the tree. Adding `ReplicaSet` and `Pod` to the `dso202` whitelist (commit `7695903`) fixed
this.

![reviewer sees only the dso202 Applications](docs/screenshots/task6-reviewer-apps.png)

*Figure 6. Signed in as `reviewer`, only the two `dso202` Applications are listed. The four
`platform` Applications are not visible.*

![reviewer reading backend Pod logs](docs/screenshots/task6-reviewer-logs.png)

*Figure 7. The same `reviewer` session reading the backend Pod's log (`[db] connected`,
`[server] listening on :8080`).*

![reviewer sync attempt denied](docs/screenshots/task6-reviewer-sync-denied.png)

*Figure 8. The `reviewer` pressing Sync is refused:
`permission denied: applications, sync, dso202/tasktracker-dev, sub: reviewer`.*

### 2.7 Task 7 — Release, faulty release, revert and fix forward

> **Stand-in images.** The `1.1` images this task depends on, `sarojsanyasi/dso202-frontend:1.1`
> and `sarojsanyasi/dso202-backend:1.1`, have never been published. Docker Hub lists only `1.0`
> (Figures 9 and 10). To carry out the workflow anyway, two stand-ins were built from the
> published `1.0` images and loaded into kind. They are named `wangpos/dso202-frontend:1.1` and
> `wangpos/dso202-backend:1.1` so they cannot be mistaken for the originals, and they were never
> pushed to a registry. Their build files are in [docs/task7-standin/](docs/task7-standin/).
> - The frontend's header reads "release 1.1".
> - The backend refuses to start unless a new required value, `APP_ENV`, is set.
>
> Everything else is real: six pull requests, two tags, the revert and the fix forward.

![dso202-frontend on Docker Hub: only tag 1.0](docs/screenshots/task7-dockerhub-frontend-1.0-only.png)

*Figure 9. `sarojsanyasi/dso202-frontend` on Docker Hub: `1.0` is the only tag.*

![dso202-backend on Docker Hub: only tag 1.0](docs/screenshots/task7-dockerhub-backend-1.0-only.png)

*Figure 10. `sarojsanyasi/dso202-backend` on Docker Hub: `1.0` is the only tag.*

Every change went through a branch and a squash-merged pull request:

| PR | Change | Commit |
|---|---|---|
| #1 | Frontend `1.1` in both values files | `9a63718` (tag **`v1.1.0`**) |
| #2 | Staging `targetRevision` → `v1.1.0` | `a6a7e15` |
| #3 | Backend `1.1`, **without** the new value (faulty) | **`31d33ce`** |
| #4 | `git revert 31d33ce` | `a9bcbb4` |
| #5 | Backend `1.1` **with** `backend.env.APP_ENV` (C2) | `e330a0d` (tag **`v1.2.0`**) |
| #6 | Staging `targetRevision` → `v1.2.0` | `8d3a3ae` |

**Part A: successful release.**
1. After PR #1 was merged, dev deployed the new frontend by itself in about 2 min 20 s: the
   polling interval, then a 15 s rollout with the smoke test passing.
2. Tagging `v1.1.0` and merging PR #2 left staging **OutOfSync** with the old header still served
   (Figures 11 and 12). Nothing changes in staging until someone presses Sync.
3. After the manual sync, staging showed "release 1.1".

![tasktracker-staging OutOfSync from v1.1.0 before the manual sync](docs/screenshots/task7-staging-outofsync.png)

*Figure 11. Staging waiting at the promotion gate: OutOfSync from `v1.1.0`, with only the frontend
Deployment differing.*

![staging still serving the old header on port 8081](docs/screenshots/task7-staging-old-header.png)

*Figure 12. Staging still serving the `1.0` header on port 8081 before the manual sync.*

**Part B: faulty release.** After PR #3 was merged, `tasktracker-dev` became **Synced to
`31d33ce` but Degraded**. It was Progressing at 15:31:46 and Degraded at 15:33:46, when
`progressDeadlineSeconds: 120` was exceeded.
- The new backend Pod went into CrashLoopBackOff.
- The old Pod kept running (`maxUnavailable: 0`), so the frontend and the API still answered 200.
- The smoke test did not run, because the sync never got past wave 1.
- The `root` Application also turned Degraded.
- The Pod log gave the cause:

```text
[config] APP_ENV is required since release 1.1 (one of: dev, staging, production); got "". Refusing to start.
```

![tasktracker-dev Synced to 31d33ce but Degraded](docs/screenshots/task7-dev-degraded.png)

*Figure 13. `tasktracker-dev` Synced to `main (31d33ce)` but Degraded, and the last sync failed.
This is the Synced ≠ Healthy case (Q3).*

`argocd app rollback tasktracker-dev` was refused with
`rollback cannot be initiated when auto-sync is enabled` (Q5). So the release was undone in Git:
- **Revert (PR #4):** dev was Healthy again about 20 s after the merge.
- **Fix forward (PR #5):** shipped backend `1.1` again, this time with `APP_ENV` (`dev` /
  `staging`) in the chart's backend ConfigMap. The new Pod logged
  `[config] release 1.1, APP_ENV=dev` and the smoke test passed.
- **Promotion:** `v1.2.0` was tagged on the fixed commit, promoted with PR #6, and synced manually.

Staging's Argo CD history shows only `v1.0.0`, `v1.1.0` and `v1.2.0`. **The faulty backend never
reached staging.**

### 2.8 Task 8 — Drift and policy drills

For each drill the prediction was written down before it was run, and all four predictions held.

| Drill | Action | Observed |
|---|---|---|
| 1 | Scale the dev backend to 3 by hand | Self-heal scaled it back to 1 within about 5 s (Figure 14) |
| 2 | Scale the staging backend to 3 by hand | Not reverted: staging showed OutOfSync with a `replicas: 3` vs `1` diff until a manual sync (Figure 15) |
| 3 | Delete a ConfigMap file from Git | `prune: true` removed the object from the cluster |
| 4 | Add a ResourceQuota to the workload chart | Rejected: `resource :ResourceQuota is not permitted in project dso202`; nothing was created; undone with `git revert` |

![dev drift reverted by self-heal](docs/screenshots/task8-drill1-selfheal.png)

*Figure 14. Drill 1: the backend Deployment's events show the scale to 3, followed by Argo CD
restoring 1 replica.*

![staging drift shown as a diff](docs/screenshots/task8-drill2-diff.png)

*Figure 15. Drill 2: staging's App Diff shows the live state on the left (`replicas: 3`) and the
desired state from Git on the right (`replicas: 1`).*

### 2.9 Task 9 — Rebuild from Git

The cluster was deleted and rebuilt using only what is in Git, plus the sealing-key backup:
1. Create the cluster.
2. Restore the sealing key before the controller exists.
3. `kubectl apply -k bootstrap/argocd`.
4. `kubectl apply -f bootstrap/root`.

The Applications then became Healthy in wave order: `sealed-secrets` at 19:07:43, the two
platform Applications at 19:07:44 (proving the restored key decrypted the SealedSecrets), and
`tasktracker-dev` at 19:08:02. That is **about 3 min 10 s** from `kind create cluster` to a
working dev frontend. Staging was synced manually and passed its smoke test. The controller
adopted the restored key under the same name (`sealed-secrets-keyvnqvq`), and a fresh backup was
taken.

![repository tags](docs/screenshots/repo-tags.png)

*Figure 16. The public repository `Wangpos/DSO202_Assignment_4` with its release tags.*

### 2.10 Conclusion

The Task Tracker is now delivered entirely through Git, as the four GitOps principles require:

| Principle | How it is met here |
|---|---|
| Declarative | the chart, values, projects and Applications describe the desired state |
| Versioned | every change, including the faulty release and its revert, is a commit and a pull request |
| Pulled automatically | Argo CD reconciles every 60 s |
| Continuously reconciled | drift in dev is reverted, and drift in staging is reported |

Dev follows `main` automatically. Staging moves only when a pull request changes its tag and
someone presses Sync, so a faulty release was contained in dev (Task 7). The project whitelist
blocked a disallowed resource (Task 8). The whole environment can be rebuilt from Git in a few
minutes (Task 9). The parts that are not under GitOps control are listed in Q6 (b).

## 3. Pinned versions

| Component | Version |
|---|---|
| Argo CD (server, `bootstrap/argocd/kustomization.yaml`) | v3.5.6 |
| `argocd` CLI | v3.5.6 |
| Sealed Secrets Helm chart (`argocd/applications/sealed-secrets.yaml`) | 2.20.0 |
| Sealed Secrets controller (installed by the chart) | 0.40.0 |
| `kubeseal` CLI | v0.40.0 |
| kind / node image | v0.32.0 / `kindest/node:v1.36.1` (pinned by digest) |
| kubectl | v1.37.2 (client) |
| Helm | v4.3.1 |
| Task Tracker images | `sarojsanyasi/dso202-{frontend,backend,db}:1.0`; for Task 7, the self-built stand-ins `wangpos/dso202-{frontend,backend}:1.1` (`sarojsanyasi/…:1.1` is unpublished, see Status) |
| Smoke-test image | `busybox:1.37` |

`latest`, `stable`, `master` and `HEAD` are not used as a version anywhere.

## 4. Build the whole environment from an empty machine

Prerequisites: Docker (≥ 6 GB memory), kind, kubectl, Helm, git, `argocd` v3.5.6 and
`kubeseal` v0.40.0 on the `PATH`, and the sealing-key backup at
`../dso202-keys/sealing-key.backup.yaml` (outside this repository). This is the
sequence practised in Task 9.

```bash
# 0. Get the repository
git clone https://github.com/Wangpos/DSO202_Assignment_4.git
cd DSO202_Assignment_4

# 1. Cluster
kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml
kubectl config current-context                      # kind-dso202-gitops

# 2. Restore the sealing key BEFORE the controller exists, so the controller
#    adopts it instead of generating a new one
kubectl create namespace sealed-secrets
kubectl apply -f ../dso202-keys/sealing-key.backup.yaml

# 3. Bootstrap Argo CD (server-side apply: the ApplicationSet CRD is too big
#    for the client-side last-applied annotation)
kubectl apply -k bootstrap/argocd --server-side --force-conflicts
kubectl wait --for=condition=Available deployment --all -n argocd --timeout=300s
kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=300s

# 4. Bootstrap the platform project and the root Application. Nothing else is
#    applied by hand from here on.
kubectl apply -f bootstrap/root
kubectl get applications -n argocd -w               # waves -3, -2, -1, 0

# 5. Sign in (port-forward in its own terminal)
kubectl port-forward svc/argocd-server -n argocd 8080:443
argocd admin initial-password -n argocd
argocd login localhost:8080 --username admin --insecure

# 6. Staging is manual by design
argocd app sync tasktracker-staging

# 7. Verify
curl -s http://localhost:30080/api/tasks                                  # dev
kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080 # staging
```

If no key backup exists (a brand-new environment), skip step 2, let the controller
generate a key, back it up immediately (section 6), and re-seal the credentials.

## 5. Cleanup

```bash
pkill -f "kubectl port-forward"            # stop port-forwards
kind delete cluster --name dso202-gitops   # removes Argo CD, workloads and database data
# The key backup in ../dso202-keys/ is deliberately kept; delete it only if every
# SealedSecret sealed for this key is also being discarded.
```

Do **not** `kubectl delete application root` as a cleanup step on a cluster you
intend to keep: the `resources-finalizer` cascades and deletes every child
Application and every workload.

## 6. How credentials are handled

1. The database credentials (`DB_USER`, `DB_PASSWORD`, `POSTGRES_USER`,
   `POSTGRES_PASSWORD`) are typed into `secrets-plain/<env>.env` (git-ignored,
   `chmod 600`).
2. `kubectl create secret generic tasktracker-credentials --dry-run=client -o yaml`
   pipes the Secret straight into `kubeseal`, which encrypts it with the
   controller's **public** key. The plaintext Secret is never written to disk.
3. Only the encrypted `platform/<env>/tasktracker-credentials.sealed.yaml` is
   committed. It uses *strict* scope, so the dev file only decrypts as
   `tasktracker-credentials` in `dso202-dev`, and the staging file only in
   `dso202-staging`. Dev and staging have different passwords.
4. In the cluster, the controller decrypts it into the Secret
   `tasktracker-credentials`, which the chart references through `existingSecret`
   (the chart never renders a Secret).
5. The plaintext inputs are deleted after sealing. The controller's private
   **sealing key** is backed up with
   `kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml`
   to `../dso202-keys/sealing-key.backup.yaml` (`chmod 600`, outside the
   repository), and re-backed-up after every rebuild or key renewal.
6. A search of the whole Git history (`git log -p --all -S'<value>'`) for every
   credential value returns nothing (docs/evidence.md, Task 4).

## 7. Written answers

### Q1 — Why is `platform` applied by hand while `dso202` is created by the root Application, and what is the risk if `dso202` may deploy into `argocd`?

The root Application has to belong to *some* project, and that project must
already exist when the root is created. `platform` is that project, so it is a
chicken-and-egg bootstrap object: it cannot be delivered by the Application it
authorises. It is also the administrator-level project (every cluster-scoped kind,
the `argocd` namespace), so keeping it out of the root means a commit under
`argocd/` cannot widen it; changing it is a deliberate, hand-applied step.
`dso202`, by contrast, is an ordinary workload boundary. Declaring it in
`argocd/projects/` means it is versioned, reviewed, self-healed and pruned like
every other object, and it is created at wave −3 before the Applications that use it.

If `dso202` could deploy into `argocd`, any commit to the Task Tracker chart could
template an `Application` (or `AppProject`, or the `argocd-rbac-cm` ConfigMap) into
the `argocd` namespace. An Application created there may name **any** project,
including `platform`, so a workload-level commit could escalate itself to
cluster-admin capability: deploy any kind to any namespace, or rewrite Argo CD's
own RBAC. The namespace whitelist would no longer be a boundary.

### Q2 — What does strict scope prevent, and what is lost (and what must be done) if the sealing key is lost?

With **strict** scope the SealedSecret's name and namespace are part of the
encrypted payload. A ciphertext sealed as `tasktracker-credentials` in
`dso202-dev` cannot be copied into another namespace (for example a namespace
an attacker controls, or `dso202-staging`) or renamed to be decrypted there; the
controller refuses with `no key could decrypt secret`. Anyone who can create a
SealedSecret in one namespace therefore cannot use it to read secrets that were
sealed for another namespace.

If the sealing key is lost, every SealedSecret committed to Git for that cluster
becomes permanently undecryptable; the ciphertext in Git is worthless, and a
rebuilt cluster has no Secrets, so `platform-*` turns Degraded and the
workloads cannot start. The credentials themselves are not lost if they are in a
password manager. Recovery: install the controller (it generates a new key), back
the new key up at once, re-seal every credential from the password manager with
`kubeseal`, commit the new SealedSecrets, and — because the old ciphertext stays
in history — treat it as a reason to rotate the passwords.

### Q3 — Difference between `Synced` and `Healthy`

*Synced* is a **comparison** result: the live objects equal what Git renders.
*Healthy* is a **runtime** result: the objects are actually working (Deployments
have their available replicas, the StatefulSet is rolled out, the SealedSecret is
decrypted, a child Application is itself Healthy). They are independent.

Example from Task 5 (docs/evidence.md, watch log): when `tasktracker-dev` was
created, the `root` Application was **Synced** — every Application object under
`argocd/` existed exactly as in Git — but **Progressing**, not Healthy, from 18:40:46
to 18:41:09, because the restored health check in Listing 4 passes the child's
health upward and `tasktracker-dev` was still rolling out its waves:

```text
18:40:46  root                  Synced        Progressing
18:40:57  tasktracker-dev       OutOfSync     Progressing
```

Observed difference from the brief: the never-synchronised `tasktracker-staging`
was reported to the root as `Missing` (`argocd app get root` lists it as
`Synced  Missing`), but the root itself stayed **Healthy** before the first staging
sync. Argo CD v3.5.6 does not let a child whose health is `Missing` downgrade the
parent's aggregated health; only `Progressing`, `Degraded` (and `Suspended`) child
states propagate. Synced ≠ Healthy is still visible there: `tasktracker-staging`
was **OutOfSync** and **Missing**, and `tasktracker-dev` was Synced/Progressing.

It was also provoked deliberately. The faulty backend release in Task 7 (commit
`31d33ce`) left `tasktracker-dev` **Synced to `31d33ce`** (the Deployment in the
cluster equals Git) but **Degraded**: the new Pod crash-looped on a missing `APP_ENV`
and the rollout exceeded `progressDeadlineSeconds: 120` two minutes later
(Progressing 15:31:46 → Degraded 15:33:46). The old Pod kept serving (`maxUnavailable: 0`),
so the application stayed reachable while Argo CD reported it Degraded, and this time
the root turned Degraded too, because a `Degraded` child propagates where `Missing`
does not. And
during Task 8 drill 4 the opposite case appeared — `tasktracker-dev` OutOfSync but
Healthy, because the rejected sync left the running workloads untouched.

### Q4 — Argo CD RBAC vs Kubernetes RBAC, and SSO

| | Argo CD RBAC | Kubernetes RBAC (Assignment 2) |
|---|---|---|
| Controls | What a user of the Argo CD **API/UI/CLI** may do with Argo CD objects: view/sync/delete Applications, read projects, read logs, exec, etc. | What an identity (user, group, ServiceAccount) may do with **Kubernetes API** objects: get/patch Pods, read Secrets, create Deployments. |
| Configured in | `argocd-rbac-cm` (`policy.csv`, `policy.default`) — here `bootstrap/argocd/argocd-rbac-cm-patch.yaml` — and local accounts in `argocd-cm` | `Role`/`ClusterRole` + `RoleBinding`/`ClusterRoleBinding` objects — here `platform/<env>/rbac.yaml` |
| Enforced by | the Argo CD API server | the Kubernetes API server |

The two are separate: `reviewer` has no Kubernetes identity at all, and Argo CD
itself applies changes with its own ServiceAccount
(`argocd-application-controller`), whose Kubernetes permissions are independent of
which Argo CD user asked for a sync.

With SSO (Dex/OIDC connected to the organisation's identity provider), local
accounts such as `accounts.reviewer` are dropped. `policy.csv` would grant
permissions to **groups from the identity provider's token** instead of to named
local users: define a role once (`p, role:dso202-reviewer, applications, get,
dso202/*, allow`, `p, role:dso202-reviewer, logs, get, dso202/*, allow`) and bind
groups to it with `g` lines (`g, <idp-group>, role:dso202-reviewer`), optionally
choosing the token claim with `scopes: '[groups]'`. Joining or leaving the IdP
group then grants or revokes access without editing Argo CD.

### Q5 — Why is `argocd app rollback` refused, what is the GitOps equivalent, and why `git revert`?

Observed in Task 7: `argocd app rollback tasktracker-dev` failed with
`FailedPrecondition desc = rollback cannot be initiated when auto-sync is enabled`.
`tasktracker-dev` has automated sync. A rollback would make the cluster match an
**older** revision while Git still says the new one; the next reconciliation (≤ 70 s)
would immediately re-apply the bad commit, so Argo CD refuses the rollback for an
Application with automated sync instead of fighting itself. In GitOps the desired
state lives in Git, so the equivalent operation is to change Git: `git revert
<bad-commit>` on a branch, review it in a pull request, merge, and let Argo CD pull
the reverted state. `git revert` adds a new commit that undoes the change, so the
history keeps the bad release, the fact that it was reverted, who did it and why
(principle 2: versioned, complete history). Deleting the commit (reset + force-push)
rewrites shared history, breaks every clone and the tag/PR references that point at
it, and erases the audit trail of what actually ran in the cluster.

### Q6 (a) — One repository for chart and environment configuration: two advantages, two disadvantages

Advantages:
1. **Atomic, reviewable changes and simple tagging.** A chart change and the values
   it needs land in one commit/PR, and one tag (`v1.1.0`) pins *both* the chart and
   `environments/staging/values.yaml`, which is exactly what staging reads.
2. **Low overhead for a small project.** One repository URL in every AppProject and
   Application, one set of credentials/permissions, one history to inspect for
   secrets, and a rebuild needs a single `git clone`.

Disadvantages:
1. **Coarse access control and noisy history.** Anyone allowed to change the chart
   can change environment config (and `argocd/`, which creates Applications), and
   the root/dev Applications re-evaluate on every commit, even chart-only ones.
2. **Release and configuration are coupled.** Promoting a config-only change to
   staging requires a new tag of the whole repository, which also captures any
   unrelated chart changes on `main`; CI for application code and config changes
   cannot be separated (the coupling Argo CD's best-practices page warns about, and
   the reason for multi-source Applications, Task 10).

### Q6 (b) — What is not under GitOps control after the rebuild, and how production teams handle it

- **The bootstrap layer (`bootstrap/argocd`)** — applied by hand, and changes such as
  the RBAC log rule in Task 6 need a manual re-apply. *Production teams usually let
  Argo CD manage itself (a self-managed `argocd` Application) or install it with
  Terraform/cluster-provisioning tooling.*
- **The root Application and the `platform` project (`bootstrap/root`)** — created by
  hand once per cluster. *They are normally created by the same infrastructure code
  that creates the cluster (Terraform/Crossplane/cluster API), so a new cluster is
  born already pointing at Git.*
- **The sealing key** — lives only in the cluster and in a manual backup.
  *Production teams store it in a managed secret store/KMS with access auditing, or
  avoid it by using an external secrets manager (Vault, AWS/GCP secret managers via
  External Secrets Operator).*
- **The database contents** — application data is not in Git and is lost in a
  rebuild. *It is protected by scheduled database backups/snapshots (e.g. Velero,
  `pg_dump`, or a managed database with point-in-time recovery) with tested restores.*
- **Also outside Git:** the `admin` initial password and the `reviewer` password,
  and the local `argocd` CLI login state. *Production uses SSO instead of local
  passwords and disables the `admin` account.*
