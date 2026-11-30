<!--
=============================================================================
File        : README.md
Assignment  : DSO202 Assignment 4
Descriptor  : Unit IV 4.1-4.4 (GitOps with Argo CD)
Purpose     : What this repository is, the pinned versions, how to build the
              whole environment from an empty machine, how to clean up, how
              credentials are handled, and the written answers Q1 to Q6.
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

> **Status (30 November 2026).** All tasks (1–9) are complete, with command output and
> screenshots in the evidence file. **Task 7 was carried out with self-built stand-in
> images**, because the `1.1` images it depends on (`sarojsanyasi/dso202-frontend:1.1`,
> `sarojsanyasi/dso202-backend:1.1`) have never been published; Docker Hub lists only `1.0`
> (checked 29 and 30 November). The stand-ins, `wangpos/dso202-frontend:1.1` and
> `wangpos/dso202-backend:1.1`, were built from the published `1.0` images (build files in
> [docs/task7-standin/](docs/task7-standin/)) and loaded into kind. They were never pushed to a
> registry. They reproduce the brief's behaviour: a visible frontend change, and a backend that
> refuses to start without a new required value (`APP_ENV`). The workflow itself (six pull
> requests, tags `v1.1.0` / `v1.2.0`, revert, fix-forward) is real. The instructor has been
> informed. See *Task 7* in the evidence file.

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

## 2. Pinned versions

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

## 3. Build the whole environment from an empty machine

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
generate a key, back it up immediately (section 5), and re-seal the credentials.

## 4. Cleanup

```bash
pkill -f "kubectl port-forward"            # stop port-forwards
kind delete cluster --name dso202-gitops   # removes Argo CD, workloads and database data
# The key backup in ../dso202-keys/ is deliberately kept; delete it only if every
# SealedSecret sealed for this key is also being discarded.
```

Do **not** `kubectl delete application root` as a cleanup step on a cluster you
intend to keep: the `resources-finalizer` cascades and deletes every child
Application and every workload.

## 5. How credentials are handled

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

## 6. Written answers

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
