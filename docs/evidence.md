<!--
=============================================================================
File        : docs/evidence.md
Assignment  : DSO202 Assignment 4
Descriptor  : Unit IV 4.1-4.4 (all tasks)
Purpose     : Command output for every task, recorded as text. Each item shows
              the command that was run and its unedited output. Secret values
              and passwords are never recorded; where a command prints one, the
              value is replaced by <redacted>.
=============================================================================
-->

# Evidence — DSO202 Assignment 4

Repository: <https://github.com/Wangpos/DSO202_Assignment_4.git> · Cluster: kind `dso202-gitops`
(3 nodes, Kubernetes v1.36.1) · Recorded on 29 November 2026 (timestamps are local, UTC+6).

> **Note on the repository URL.** The work was first pushed to `Wangpos/dso202-gitops`, so the
> command outputs recorded on 29 November show that URL. On 30 November the same history was
> moved to `Wangpos/DSO202_Assignment_4` (the submitted repository) and every `repoURL` and
> `sourceRepos` entry was changed to it; see "Repository move" at the end of this file.

> **Note on the environment.** The host's internet link ran at ~20–40 KB/s during this work.
> To keep pulls from dominating, every image was pulled once on the host and copied into the
> kind nodes with `kind load docker-image` (the method in section 13 of the brief). The
> `argocd` v3.5.6 and `kubeseal` v0.40.0 binaries were downloaded from their release pages
> and the `argocd` binary's SHA-256 was checked against the release's `cli_checksums.txt`.

---

## Task 1

### Tool check (section 3.2)
```text
$ docker version --format '{{.Server.Version}}'
29.9.2

$ kind version
kind v0.32.0 go1.26.3 darwin/arm64

$ kubectl version --client
Client Version: v1.37.2
Kustomize Version: v5.8.1

$ helm version --short
v4.3.1+gc0d08d0

$ git --version
git version 2.51.0

$ argocd version --client
argocd: v3.5.6+c2b1e30
  BuildDate: 2026-10-20T19:01:52Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GoVersion: go1.26.10
  Compiler: gc
  Platform: darwin/arm64

$ kubeseal --version
kubeseal version: 0.40.0

$ helm repo add sealed-secrets https://bitnami.github.io/sealed-secrets
"sealed-secrets" already exists with the same configuration, skipping

$ helm repo update
Hang tight while we grab the latest from your chart repositories...
...Successfully got an update from the "hashicorp" chart repository
...Successfully got an update from the "podinfo" chart repository
...Successfully got an update from the "sealed-secrets" chart repository
...Successfully got an update from the "kong" chart repository
Update Complete. ⎈Happy Helming!⎈

$ helm search repo sealed-secrets/sealed-secrets --versions | head -5
NAME                         	CHART VERSION	APP VERSION	DESCRIPTION                                  
sealed-secrets/sealed-secrets	2.22.0       	0.41.2     	Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets	2.21.0       	0.41.2     	Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets	2.20.0       	0.40.0     	Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets	2.19.3       	0.39.1     	Helm chart for the sealed-secrets controller.
```

### Chart contract

| # | Requirement | Where it is satisfied (file → key) |
|---|---|---|
| C1 | Image repository and tag are values | `charts/tasktracker/values.yaml` → `database/backend/frontend.image.repository`; tags in `environments/<env>/values.yaml` → `<tier>.image.tag`; rendered by `_helpers.tpl` → `tasktracker.image` (`required`, so no tag can be missing) |
| C2 | Per-tier configuration from values | `values.yaml` → `database.env`, `backend.env`, `frontend.env`, rendered by `templates/{database,backend,frontend}.yaml` into `<name>-config` ConfigMaps (`range`), loaded with `envFrom` |
| C3 | No Secret rendered; `existingSecret` | `values.yaml` → `existingSecret` (`required`); `environments/<env>/values.yaml` → `existingSecret: tasktracker-credentials`; used in `secretRef` of database and backend |
| C4 | Readiness probes on all tiers | `database.yaml` → `pg_isready`; `backend.yaml` → `httpGet /api/status`; `frontend.yaml` → `httpGet /healthz` |
| C5 | Sync waves 0/1/2 | `argocd.argoproj.io/sync-wave` → `"0"` on database objects, `"1"` on backend objects, `"2"` on frontend objects |
| C6 | `progressDeadlineSeconds: 120` | `values.yaml` → `backend.progressDeadlineSeconds`, `frontend.progressDeadlineSeconds`; used in both Deployments |
| C7 | Requests and limits on every container | `values.yaml` → `<tier>.resources`; `smoke-test-job.yaml` → `resources` |
| C8 | No Namespace/ResourceQuota/LimitRange/Role/RoleBinding | kinds rendered (below): ConfigMap, Deployment, Service, ServiceAccount, StatefulSet (+ Job hook from Task 5); those objects live in `platform/<env>/` |
| C9 | Ingress disabled by default | `templates/ingress.yaml` wrapped in `if .Values.ingress.enabled`; `values.yaml` → `ingress.enabled: false` |
| C10 | NodePort; number is a value | `values.yaml` → `frontend.service.type: NodePort`; `environments/dev/values.yaml` → `nodePort: 30080`, `environments/staging/values.yaml` → `nodePort: 30081` |
| C11 | `helm lint` clean, `helm template` succeeds | output below |

### helm lint and the kinds the chart renders (step 6)

Recorded before the smoke-test hook was added in Task 5; after Task 5 the list also contains `Job` (see Task 3).
```text
$ helm lint charts/tasktracker -f environments/dev/values.yaml
==> Linting charts/tasktracker
[INFO] Chart.yaml: icon is recommended

1 chart(s) linted, 0 chart(s) failed

$ helm lint charts/tasktracker -f environments/staging/values.yaml
==> Linting charts/tasktracker
[INFO] Chart.yaml: icon is recommended

1 chart(s) linted, 0 chart(s) failed

$ helm template tasktracker charts/tasktracker -f environments/dev/values.yaml | grep -E '^kind:' | sort | uniq -c
   4 kind: ConfigMap
   2 kind: Deployment
   3 kind: Service
   3 kind: ServiceAccount
   1 kind: StatefulSet

$ helm template tasktracker charts/tasktracker -f environments/staging/values.yaml | grep -E '^kind:' | sort | uniq -c
   4 kind: ConfigMap
   2 kind: Deployment
   3 kind: Service
   3 kind: ServiceAccount
   1 kind: StatefulSet
```

### Cluster (step 7)

The cluster `dso202` from an earlier assignment still exists but is **stopped** (its containers are
`Exited`), so it does not hold host port 30080 and was left in place.
```text
$ kind get clusters
dso202

$ docker ps -a --filter name=dso202- --format '{{.Names}}  {{.Status}}'
dso202-worker  Exited (130) 17 hours ago
dso202-control-plane  Exited (137) 17 hours ago
dso202-worker2  Exited (130) 17 hours ago

$ kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml
Creating cluster "dso202-gitops" ...
 • Ensuring node image (kindest/node:v1.36.1) 🖼  ...
 ✓ Ensuring node image (kindest/node:v1.36.1) 🖼
 • Preparing nodes 📦 📦 📦   ...
 ✓ Preparing nodes 📦 📦 📦 
 • Writing configuration 📜  ...
 ✓ Writing configuration 📜
 • Starting control-plane 🕹️  ...
 ✓ Starting control-plane 🕹️
 • Installing CNI 🔌  ...
 ✓ Installing CNI 🔌
 • Installing StorageClass 💾  ...
 ✓ Installing StorageClass 💾
 • Joining worker nodes 🚜  ...
 ✓ Joining worker nodes 🚜
Set kubectl context to "kind-dso202-gitops"
You can now use your cluster with:

kubectl cluster-info --context kind-dso202-gitops

Not sure what to do next? 😅  Check out https://kind.sigs.k8s.io/docs/user/quick-start/

$ kubectl config current-context
kind-dso202-gitops

$ kubectl get nodes
NAME            STATUS     ROLES           AGE   VERSION
control-plane   NotReady   control-plane   11s   v1.36.1
worker-node-1   NotReady   <none>          1s    v1.36.1
worker-node-2   NotReady   <none>          0s    v1.36.1

$ docker ps --filter name=dso202-gitops --format '{{.Names}}   {{.Ports}}'
dso202-gitops-control-plane   127.0.0.1:30080->30080/tcp, 127.0.0.1:64870->6443/tcp
dso202-gitops-worker2   
dso202-gitops-worker
```

---

## Task 2

### Render checks, install, Pods, CRDs, `argocd-cm` excerpt
```text
$ kubectl kustomize bootstrap/argocd | grep -E '^kind: (Deployment|StatefulSet)' | sort | uniq -c
   6 kind: Deployment
   1 kind: StatefulSet

$ kubectl kustomize bootstrap/argocd | grep 'image:' | sort -u
        image: ghcr.io/dexidp/dex:v2.45.1
        image: public.ecr.aws/docker/library/redis:8.2.3-alpine
        image: quay.io/argoproj/argocd:v3.5.6

$ kubectl kustomize bootstrap/argocd | grep -E '^  namespace:' | sort | uniq -c
  59   namespace: argocd

$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts
namespace/argocd serverside-applied
customresourcedefinition.apiextensions.k8s.io/applications.argoproj.io serverside-applied
customresourcedefinition.apiextensions.k8s.io/applicationsets.argoproj.io serverside-applied
customresourcedefinition.apiextensions.k8s.io/appprojects.argoproj.io serverside-applied
... (53 more objects serverside-applied) ...
networkpolicy.networking.k8s.io/argocd-redis-network-policy serverside-applied
networkpolicy.networking.k8s.io/argocd-repo-server-network-policy serverside-applied
networkpolicy.networking.k8s.io/argocd-server-network-policy serverside-applied

$ kubectl wait --for=condition=Available deployment --all -n argocd --timeout=300s
deployment.apps/argocd-applicationset-controller condition met
deployment.apps/argocd-dex-server condition met
deployment.apps/argocd-notifications-controller condition met
deployment.apps/argocd-redis condition met
deployment.apps/argocd-repo-server condition met
deployment.apps/argocd-server condition met

$ kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=300s
partitioned roll out complete: 1 new pods have been updated...

$ kubectl get pods -n argocd
NAME                                                READY   STATUS    RESTARTS   AGE
argocd-application-controller-0                     1/1     Running   0          37s
argocd-applicationset-controller-58bb5c7479-tmpqd   1/1     Running   0          38s
argocd-dex-server-dd6b85d9c-ntsd4                   1/1     Running   0          38s
argocd-notifications-controller-6b85c65458-8b647    1/1     Running   0          38s
argocd-redis-869b85489d-wgmbn                       1/1     Running   0          38s
argocd-repo-server-5bf66565cd-l5vmg                 1/1     Running   0          38s
argocd-server-7474bb8f76-q64mg                      1/1     Running   0          38s

$ kubectl get crd | grep argoproj.io
applications.argoproj.io      2026-11-29T12:31:20Z
applicationsets.argoproj.io   2026-11-29T12:31:20Z
appprojects.argoproj.io       2026-11-29T12:31:21Z

$ kubectl get configmap argocd-cm -n argocd -o yaml | grep -E 'timeout.reconciliation|accounts.reviewer|health.argoproj.io_Application'
  accounts.reviewer: login
  resource.customizations.health.argoproj.io_Application: |
  timeout.reconciliation: 60s
  timeout.reconciliation.jitter: 10s
```

### Sign-in and `argocd version`
```text
$ argocd admin initial-password -n argocd | sed "1s/.*/<initial password redacted>/"
<initial password redacted>

 This password must be only used for first time login. We strongly recommend you update the password using `argocd account update-password`.

'admin:login' logged in successfully
Context 'localhost:8080' updated
$ argocd version
argocd: v3.5.6+c2b1e30
  BuildDate: 2026-10-20T19:01:52Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GoVersion: go1.26.10
  Compiler: gc
  Platform: darwin/arm64
argocd-server: v3.5.6
  BuildDate: 2026-10-20T18:33:20Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GitTag: v3.5.6
  GoVersion: go1.26.10
  Compiler: gc
  Platform: linux/arm64
  Kustomize Version: v5.8.1 2026-02-09T16:15:27Z
  Helm Version: v4.2.1+gd591a19
  Kubectl Version: v0.36.1
  Jsonnet Version: v0.22.0
```

**Screenshot:** Argo CD v3.5.6 UI after sign-in as `admin`: all six Applications Synced and Healthy.

![Argo CD UI after sign-in](screenshots/task2-argocd-ui.png)

---

## Task 3

### Whitelist versus the kinds the chart renders

The whitelist in `argocd/projects/dso202.yaml` names exactly the six kinds the chart renders.
In Task 6 two kinds were added, each with a comment: `ReplicaSet` and `Pod`. The chart renders
neither; Argo CD hides resource-tree children whose kind the project does not permit, so without
them Pod logs were unavailable (see Task 6).
```text
$ helm template tasktracker charts/tasktracker -f environments/dev/values.yaml | grep -E '^kind:' | sort -u
kind: ConfigMap
kind: Deployment
kind: Job
kind: Service
kind: ServiceAccount
kind: StatefulSet

$ grep -A1 -E '^\s+- group' argocd/projects/dso202.yaml | grep -v -- --
    - group: apps
      kind: Deployment
    - group: apps
      kind: StatefulSet
    - group: ""
      kind: Service
    - group: ""
      kind: ConfigMap
    - group: ""
      kind: ServiceAccount
    - group: batch
      kind: Job

$ kubectl apply -f bootstrap/root
appproject.argoproj.io/platform created
Warning: metadata.finalizers: "resources-finalizer.argocd.argoproj.io": prefer a domain-qualified finalizer name including a path (/) to avoid accidental conflicts with other finalizer writers
application.argoproj.io/root created

$ kubectl get appproject,application -n argocd
NAME                              AGE
appproject.argoproj.io/default    2m15s
appproject.argoproj.io/dso202     42s
appproject.argoproj.io/platform   46s

NAME                           SYNC STATUS   HEALTH STATUS
application.argoproj.io/root   Synced        Healthy

$ kubectl get appproject dso202 -n argocd -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/tracking-id}{"
"}{.metadata.labels}{"
"}'
root:argoproj.io/AppProject:argocd/dso202


$ kubectl get appproject platform -n argocd -o jsonpath='{.metadata.annotations}{"
"}' | grep -c tracking-id || echo 'platform: no tracking-id (applied by hand)'
0
platform: no tracking-id (applied by hand)

$ kubectl get application root -n argocd -o jsonpath='{range .status.resources[*]}{.kind}/{.name}  {.status}{"
"}{end}'
AppProject/dso202  Synced
$ argocd app get root
Name:               argocd/root
Project:            platform
Server:             https://kubernetes.default.svc
Namespace:          argocd
URL:                https://localhost:8080/applications/root
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           main
  Path:             argocd
SyncWindow:         Sync Allowed
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main (671dd8e)
Health Status:      Healthy

GROUP        KIND         NAMESPACE  NAME                 STATUS  HEALTH   HOOK  MESSAGE
argoproj.io  Application  argocd     tasktracker-dev      Synced  Healthy        application.argoproj.io/tasktracker-dev unchanged
argoproj.io  Application  argocd     tasktracker-staging  Synced  Missing        application.argoproj.io/tasktracker-staging unchanged
argoproj.io  AppProject   argocd     dso202               Synced                 
argoproj.io  Application  argocd     platform-dev         Synced  Healthy        
argoproj.io  Application  argocd     platform-staging     Synced  Healthy        
argoproj.io  Application  argocd     sealed-secrets       Synced  Healthy        

$ argocd proj get dso202
Name:                        dso202
Description:                 Task Tracker workloads for the dev and staging environments
Destinations:                https://kubernetes.default.svc,dso202-dev
                             https://kubernetes.default.svc,dso202-staging
Repositories:                https://github.com/Wangpos/dso202-gitops.git
Source Namespaces:           <none>
Scoped Repositories:         <none>
Allowed Cluster Resources:   <none>
Scoped Clusters:             <none>
Denied Namespaced Resources: <none>
Signature keys:              <none>
Orphaned Resources:          disabled
```

The tracking id `root:argoproj.io/AppProject:argocd/dso202` and the `AppProject/dso202` row in
`argocd app get root` show that `dso202` was created by the root Application; `platform` carries
no tracking id because it was applied by hand. Answer Q1: README.md, section 7.

**Screenshot:** the `root` Application tree: five child Applications and the `dso202` AppProject, all created from `argocd/` in Git.

![root Application resource tree](screenshots/task3-root-tree.png)

---

## Task 4

### Step 1 — controller installed from Git
```text
$ kubectl get applications -n argocd
NAME             SYNC STATUS   HEALTH STATUS
root             Synced        Healthy
sealed-secrets   Synced        Healthy

$ kubectl get pods -n sealed-secrets
NAME                                        READY   STATUS    RESTARTS   AGE
sealed-secrets-controller-8b5ffdf69-f2cvf   1/1     Running   0          14s

$ kubectl get crd sealedsecrets.bitnami.com
NAME                        CREATED AT
sealedsecrets.bitnami.com   2026-11-29T12:34:50Z
```

### Step 2 — sealing key backed up outside the repository (contents never shown)
```text
$ mkdir -p ../dso202-keys

$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ../dso202-keys/sealing-key.backup.yaml

$ chmod 600 ../dso202-keys/sealing-key.backup.yaml

$ ls -l ../dso202-keys/
total 32
-rw-------@ 1 tsheringwangpodorji  staff   120 Nov 29 18:10 credentials-dev.env
-rw-------@ 1 tsheringwangpodorji  staff   120 Nov 29 18:10 credentials-staging.env
-rw-------@ 1 tsheringwangpodorji  staff  7087 Nov 29 18:35 sealing-key.backup.yaml

$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o name
secret/sealed-secrets-keyvnqvq

$ grep -c 'kind: Secret' ../dso202-keys/sealing-key.backup.yaml
1
```

### Steps 3–4 — plaintext inputs sealed per namespace, plaintext deleted

`secrets-plain/dev.env` and `secrets-plain/staging.env` were written with `chmod 600` (git-ignored),
with matching `DB_*`/`POSTGRES_*` values and different passwords for dev and staging.
```text
$ kubeseal --version
kubeseal version: 0.40.0

$ export SEALED_SECRETS_CONTROLLER_NAMESPACE=sealed-secrets; kubectl create secret generic tasktracker-credentials --namespace dso202-dev --from-env-file=secrets-plain/dev.env --dry-run=client -o yaml | kubeseal --format yaml > platform/dev/tasktracker-credentials.sealed.yaml && echo sealed platform/dev/tasktracker-credentials.sealed.yaml
sealed platform/dev/tasktracker-credentials.sealed.yaml

$ export SEALED_SECRETS_CONTROLLER_NAMESPACE=sealed-secrets; kubectl create secret generic tasktracker-credentials --namespace dso202-staging --from-env-file=secrets-plain/staging.env --dry-run=client -o yaml | kubeseal --format yaml > platform/staging/tasktracker-credentials.sealed.yaml && echo sealed platform/staging/tasktracker-credentials.sealed.yaml
sealed platform/staging/tasktracker-credentials.sealed.yaml

$ rm secrets-plain/*.env && ls -A secrets-plain/
```

### Steps 5–6 — platform layer delivered by `platform-dev` / `platform-staging`
```text
$ kubectl get applications -n argocd
NAME               SYNC STATUS   HEALTH STATUS
platform-dev       Synced        Healthy
platform-staging   Synced        Healthy
root               Synced        Healthy
sealed-secrets     Synced        Healthy

$ kubectl get namespaces | grep dso202
dso202-dev           Active   5s
dso202-staging       Active   5s

$ kubectl get sealedsecret -n dso202-dev
NAME                      STATUS   SYNCED   AGE
tasktracker-credentials            True     5s

$ kubectl describe secret tasktracker-credentials -n dso202-dev
Name:         tasktracker-credentials
Namespace:    dso202-dev
Labels:       <none>
Annotations:  <none>

Type:  Opaque

Data
====
DB_PASSWORD:        24 bytes
DB_USER:            8 bytes
POSTGRES_PASSWORD:  24 bytes
POSTGRES_USER:      8 bytes

$ kubectl get resourcequota,limitrange,role,rolebinding -n dso202-dev
NAME                              REQUEST                                                                                                   LIMIT                                   AGE
resourcequota/tasktracker-quota   count/services: 0/5, persistentvolumeclaims: 0/4, pods: 0/10, requests.cpu: 0/2, requests.memory: 0/2Gi   limits.cpu: 0/4, limits.memory: 0/4Gi   5s

NAME                            CREATED AT
limitrange/tasktracker-limits   2026-11-29T12:38:44Z

NAME                                                   CREATED AT
role.rbac.authorization.k8s.io/tasktracker-deployer    2026-11-29T12:38:44Z
role.rbac.authorization.k8s.io/tasktracker-read-only   2026-11-29T12:38:44Z

NAME                                                                 ROLE                         AGE
rolebinding.rbac.authorization.k8s.io/tasktracker-deployer-binding   Role/tasktracker-deployer    5s
rolebinding.rbac.authorization.k8s.io/tasktracker-viewer-binding     Role/tasktracker-read-only   5s

$ kubectl get sealedsecret -n dso202-staging
NAME                      STATUS   SYNCED   AGE
tasktracker-credentials            True     4s

$ kubectl describe secret tasktracker-credentials -n dso202-staging
Name:         tasktracker-credentials
Namespace:    dso202-staging
Labels:       <none>
Annotations:  <none>

Type:  Opaque

Data
====
DB_PASSWORD:        24 bytes
DB_USER:            8 bytes
POSTGRES_PASSWORD:  24 bytes
POSTGRES_USER:      8 bytes

$ kubectl get resourcequota,limitrange,role,rolebinding -n dso202-staging
NAME                              REQUEST                                                                                                   LIMIT                                   AGE
resourcequota/tasktracker-quota   count/services: 0/5, persistentvolumeclaims: 0/4, pods: 0/10, requests.cpu: 0/2, requests.memory: 0/2Gi   limits.cpu: 0/4, limits.memory: 0/4Gi   4s

NAME                            CREATED AT
limitrange/tasktracker-limits   2026-11-29T12:38:45Z

NAME                                                   CREATED AT
role.rbac.authorization.k8s.io/tasktracker-deployer    2026-11-29T12:38:45Z
role.rbac.authorization.k8s.io/tasktracker-read-only   2026-11-29T12:38:45Z

NAME                                                                 ROLE                         AGE
rolebinding.rbac.authorization.k8s.io/tasktracker-deployer-binding   Role/tasktracker-deployer    4s
rolebinding.rbac.authorization.k8s.io/tasktracker-viewer-binding     Role/tasktracker-read-only   4s
```

### Step 7 — no plaintext in Git history

Each distinct credential value (all four keys, both environments) was searched for in the whole
history, both as plain text and in base64 form. Values are not recorded; the number of output lines
of each search is.
```text
$ git log -p --all -S'<value of dev DB_USER, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev DB_USER, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev DB_PASSWORD, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev DB_PASSWORD, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev POSTGRES_USER, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev POSTGRES_USER, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev POSTGRES_PASSWORD, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of dev POSTGRES_PASSWORD, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging DB_USER, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging DB_USER, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging DB_PASSWORD, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging DB_PASSWORD, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging POSTGRES_USER, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging POSTGRES_USER, base64>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging POSTGRES_PASSWORD, plain>' | head   -> 0 lines of output
$ git log -p --all -S'<value of staging POSTGRES_PASSWORD, base64>' | head   -> 0 lines of output

$ git status --short --ignored
?? README.md
?? argocd/applications/tasktracker-dev.yaml
?? argocd/applications/tasktracker-staging.yaml
?? charts/tasktracker/templates/smoke-test-job.yaml
```

Answer Q2: README.md, section 7.

---

## Task 5

### Baseline tag `v1.0.0` (contains the chart, the smoke test and both values files)
```text
$ git ls-remote --tags origin
b90cd24c657ec28f22be9eebd5330fba033e9f6c	refs/tags/v1.0.0
5f9760f071fc6fba48697f9214bf0ee29aa78de2	refs/tags/v1.0.0^{}

$ git ls-tree -r --name-only v1.0.0 | grep -E "charts/|environments/"
charts/tasktracker/Chart.yaml
charts/tasktracker/templates/_helpers.tpl
charts/tasktracker/templates/backend.yaml
charts/tasktracker/templates/database.yaml
charts/tasktracker/templates/frontend.yaml
charts/tasktracker/templates/ingress.yaml
charts/tasktracker/templates/serviceaccounts.yaml
charts/tasktracker/templates/smoke-test-job.yaml
charts/tasktracker/values.yaml
environments/dev/values.yaml
environments/staging/values.yaml
```

### Pod creation order in dev (waves 0 → 1 → 2 → PostSync)

`kubectl get pods -n dso202-dev -w`, started before the Applications were pushed (timestamps added).
`tasktracker-db-0` became Ready at 18:40:57 and only then was the backend Pod created; the backend
became Ready at 18:41:02 and only then was the frontend Pod created; the frontend became Ready at
18:41:04 and only then did the smoke-test Pod start.
```text
18:40:46  NAME               READY   STATUS    RESTARTS   AGE
18:40:46  tasktracker-db-0   0/1     Pending   0          0s
18:40:46  tasktracker-db-0   0/1     Pending   0          0s
18:40:50  tasktracker-db-0   0/1     Pending   0          4s
18:40:50  tasktracker-db-0   0/1     ContainerCreating   0          4s
18:40:51  tasktracker-db-0   0/1     ContainerCreating   0          5s
18:40:51  tasktracker-db-0   0/1     Running             0          5s
18:40:57  tasktracker-db-0   1/1     Running             0          11s
18:40:57  tasktracker-db-0   1/1     Running             0          11s
18:40:57  tasktracker-backend-6fb5447795-8tlqn   0/1     Pending             0          0s
18:40:57  tasktracker-backend-6fb5447795-8tlqn   0/1     Pending             0          0s
18:40:57  tasktracker-backend-6fb5447795-8tlqn   0/1     ContainerCreating   0          0s
18:40:57  tasktracker-backend-6fb5447795-8tlqn   0/1     ContainerCreating   0          0s
18:40:57  tasktracker-backend-6fb5447795-8tlqn   0/1     Running             0          0s
18:41:02  tasktracker-backend-6fb5447795-8tlqn   0/1     Running             0          5s
18:41:02  tasktracker-backend-6fb5447795-8tlqn   0/1     Running             0          5s
18:41:02  tasktracker-backend-6fb5447795-8tlqn   1/1     Running             0          5s
18:41:02  tasktracker-frontend-59c8d8bc8b-k8b5l   0/1     Pending             0          0s
18:41:02  tasktracker-frontend-59c8d8bc8b-k8b5l   0/1     Pending             0          0s
18:41:02  tasktracker-frontend-59c8d8bc8b-k8b5l   0/1     ContainerCreating   0          0s
18:41:03  tasktracker-frontend-59c8d8bc8b-k8b5l   0/1     ContainerCreating   0          1s
18:41:03  tasktracker-frontend-59c8d8bc8b-k8b5l   0/1     Running             0          1s
18:41:04  tasktracker-frontend-59c8d8bc8b-k8b5l   1/1     Running             0          2s
18:41:04  tasktracker-smoke-test-q6qvc            0/1     Pending             0          0s
18:41:04  tasktracker-smoke-test-q6qvc            0/1     Pending             0          0s
18:41:04  tasktracker-smoke-test-q6qvc            0/1     ContainerCreating   0          0s
18:41:05  tasktracker-smoke-test-q6qvc            0/1     ContainerCreating   0          1s
18:41:05  tasktracker-frontend-59c8d8bc8b-k8b5l   1/1     Running             0          3s
18:41:06  tasktracker-smoke-test-q6qvc            1/1     Running             0          2s
18:41:07  tasktracker-smoke-test-q6qvc            0/1     Completed           0          3s
18:41:08  tasktracker-smoke-test-q6qvc            0/1     Completed           0          4s
18:41:08  tasktracker-smoke-test-q6qvc            0/1     Completed           0          4s
18:41:09  tasktracker-smoke-test-q6qvc            0/1     Completed           0          5s
18:41:09  tasktracker-smoke-test-q6qvc            0/1     Completed           0          5s
```

### Applications during the first dev deployment (`kubectl get applications -n argocd -w`, excerpt)
```text
18:39:16  NAME               SYNC STATUS   HEALTH STATUS
18:39:16  platform-dev       Synced        Healthy
18:39:16  platform-staging   Synced        Healthy
18:39:16  root               Synced        Healthy
18:39:16  sealed-secrets     Synced        Healthy
18:40:37  sealed-secrets     Synced        Healthy
18:40:38  root               Synced        Healthy
18:40:38  platform-staging   Synced        Healthy
18:40:38  root               Synced        Healthy
18:40:38  root               OutOfSync     Healthy
18:40:40  platform-dev       Synced        Healthy
18:40:41  root               OutOfSync     Healthy
18:40:43  root               OutOfSync     Healthy
18:40:45  root               OutOfSync     Healthy
18:40:45  tasktracker-staging                 
18:40:45  tasktracker-dev                     
18:40:45  root                  OutOfSync     Healthy
18:40:45  root                  OutOfSync     Healthy
18:40:45  root                  OutOfSync     Healthy
18:40:45  root                  OutOfSync     Healthy
18:40:45  root                  OutOfSync     Healthy
18:40:45  root                  Synced        Progressing
18:40:45  root                  Synced        Progressing
18:40:45  tasktracker-staging   OutOfSync     Missing
18:40:46  tasktracker-dev                     
18:40:46  tasktracker-dev       OutOfSync     Missing
18:40:46  tasktracker-dev       OutOfSync     Missing
18:40:46  root                  Synced        Healthy
18:40:46  tasktracker-dev       OutOfSync     Healthy
18:40:46  tasktracker-dev       OutOfSync     Progressing
18:40:46  root                  Synced        Progressing
18:40:48  tasktracker-dev       OutOfSync     Progressing
18:40:48  tasktracker-dev       OutOfSync     Progressing
18:40:57  tasktracker-dev       OutOfSync     Healthy
18:40:57  tasktracker-dev       OutOfSync     Healthy
18:40:57  root                  Synced        Healthy
18:40:57  tasktracker-dev       OutOfSync     Progressing
18:40:57  root                  Synced        Progressing
18:40:59  tasktracker-dev       OutOfSync     Progressing
18:40:59  tasktracker-dev       OutOfSync     Progressing
18:41:02  tasktracker-dev       OutOfSync     Healthy
18:41:02  root                  Synced        Healthy
18:41:02  tasktracker-dev       Synced        Progressing
18:41:02  root                  Synced        Progressing
18:41:04  tasktracker-dev       Synced        Healthy
18:41:04  root                  Synced        Healthy
18:41:04  tasktracker-dev       Synced        Healthy
18:41:04  tasktracker-dev       Synced        Healthy
18:41:04  tasktracker-dev       Synced        Healthy
18:41:09  tasktracker-dev       Synced        Healthy
18:41:09  tasktracker-dev       Synced        Healthy
18:41:09  tasktracker-dev       Synced        Healthy
18:41:38  platform-staging      Synced        Healthy
18:41:40  sealed-secrets        Synced        Healthy
18:42:35  platform-dev          Synced        Healthy
18:42:39  root                  Synced        Healthy
18:42:40  tasktracker-dev       Synced        Healthy
18:42:42  tasktracker-staging   OutOfSync     Missing
18:43:35  platform-dev          Synced        Healthy
18:43:40  sealed-secrets        Synced        Healthy
```

### Dev: Applications, Pods, smoke-test log, `argocd app get`
```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   OutOfSync     Missing

$ kubectl get pods,job,svc -n dso202-dev
NAME                                        READY   STATUS      RESTARTS   AGE
pod/tasktracker-backend-6fb5447795-8tlqn    1/1     Running     0          93s
pod/tasktracker-db-0                        1/1     Running     0          104s
pod/tasktracker-frontend-59c8d8bc8b-k8b5l   1/1     Running     0          88s
pod/tasktracker-smoke-test-q6qvc            0/1     Completed   0          86s

NAME                               STATUS     COMPLETIONS   DURATION   AGE
job.batch/tasktracker-smoke-test   Complete   1/1           5s         86s

NAME                           TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)          AGE
service/tasktracker-backend    ClusterIP   10.96.147.255   <none>        8080/TCP         93s
service/tasktracker-db         ClusterIP   None            <none>        5432/TCP         104s
service/tasktracker-frontend   NodePort    10.96.221.210   <none>        8080:30080/TCP   88s

$ kubectl logs job/tasktracker-smoke-test -n dso202-dev
[{"id":1,"title":"Set up kind cluster","description":"Bring up the local cluster from Practical 1","status":"done","created_at":"2026-11-29T12:40:52.620Z"},{"id":2,"title":"Write namespace manifest","description":"One namespace for all assignment resources","status":"in_progress","created_at":"2026-11-29T12:40:52.620Z"},{"id":3,"title":"Wire ConfigMap and Secret","description":"DB_* and POSTGRES_* must carry matching values","status":"pending","created_at":"2026-11-29T12:40:52.620Z"}]
$ argocd app get tasktracker-dev
Name:               argocd/tasktracker-dev
Project:            dso202
Server:             https://kubernetes.default.svc
Namespace:          dso202-dev
URL:                https://localhost:8080/applications/tasktracker-dev
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           main
  Path:             charts/tasktracker
  Helm Values:      ../../environments/dev/values.yaml
SyncWindow:         Sync Allowed
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main (671dd8e)
Health Status:      Healthy

GROUP  KIND            NAMESPACE   NAME                         STATUS     HEALTH   HOOK      MESSAGE
       ServiceAccount  dso202-dev  tasktracker-db               Synced                        serviceaccount/tasktracker-db created
       ServiceAccount  dso202-dev  tasktracker-backend          Synced                        serviceaccount/tasktracker-backend created
       ServiceAccount  dso202-dev  tasktracker-frontend         Synced                        serviceaccount/tasktracker-frontend created
       ConfigMap       dso202-dev  tasktracker-db-config        Synced                        configmap/tasktracker-db-config created
       Service         dso202-dev  tasktracker-db               Synced     Healthy            service/tasktracker-db created
apps   StatefulSet     dso202-dev  tasktracker-db               Synced     Healthy            statefulset rolling update complete 1 pods at revision tasktracker-db-9f8b97747...
       ConfigMap       dso202-dev  tasktracker-backend-config   Synced                        configmap/tasktracker-backend-config created
       Service         dso202-dev  tasktracker-backend          Synced     Healthy            service/tasktracker-backend created
apps   Deployment      dso202-dev  tasktracker-backend          Synced     Healthy            deployment.apps/tasktracker-backend created
       ConfigMap       dso202-dev  tasktracker-frontend-config  Synced                        configmap/tasktracker-frontend-config created
       ConfigMap       dso202-dev  tasktracker-frontend-nginx   Synced                        configmap/tasktracker-frontend-nginx created
       Service         dso202-dev  tasktracker-frontend         Synced     Healthy            service/tasktracker-frontend created
apps   Deployment      dso202-dev  tasktracker-frontend         Synced     Healthy            deployment.apps/tasktracker-frontend created
batch  Job             dso202-dev  tasktracker-smoke-test       Succeeded  Synced   PostSync  Reached expected number of succeeded pods
```

### CRUD cycle in dev (through the frontend NodePort and its `/api/` proxy)
```text
$ curl -s -o /dev/null -w 'GET / -> HTTP %{http_code}
' http://localhost:30080/
GET / -> HTTP 200

$ curl -s -X POST -H 'Content-Type: application/json' -d '{"title":"Task 5 CRUD check","description":"created through the dev NodePort","status":"pending"}' http://localhost:30080/api/tasks
{"id":4,"title":"Task 5 CRUD check","description":"created through the dev NodePort","status":"pending","created_at":"2026-11-29T12:42:50.686Z"}
$ curl -s http://localhost:30080/api/tasks/4
{"id":4,"title":"Task 5 CRUD check","description":"created through the dev NodePort","status":"pending","created_at":"2026-11-29T12:42:50.686Z"}
$ curl -s -X PUT -H 'Content-Type: application/json' -d '{"title":"Task 5 CRUD check","description":"updated through the dev NodePort","status":"done"}' http://localhost:30080/api/tasks/4
{"id":4,"title":"Task 5 CRUD check","description":"updated through the dev NodePort","status":"done","created_at":"2026-11-29T12:42:50.686Z"}
$ curl -s -o /dev/null -w 'DELETE -> HTTP %{http_code}
' -X DELETE http://localhost:30080/api/tasks/4
DELETE -> HTTP 204

$ curl -s -o /dev/null -w 'GET deleted -> HTTP %{http_code}
' http://localhost:30080/api/tasks/4
GET deleted -> HTTP 404

$ curl -s http://localhost:30080/api/tasks | grep -o '"id":[0-9]*'
"id":1
"id":2
"id":3
```

### Root Application before the first staging sync
```text
$ kubectl get application root tasktracker-staging -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
root                  Synced        Healthy
tasktracker-staging   OutOfSync     Missing

$ kubectl get application root -n argocd -o jsonpath='{range .status.resources[*]}{.kind}/{.name}  sync={.status}  health={.health.status}{"
"}{end}'
AppProject/dso202  sync=Synced  health=
Application/platform-dev  sync=Synced  health=
Application/platform-staging  sync=Synced  health=
Application/sealed-secrets  sync=Synced  health=
Application/tasktracker-dev  sync=Synced  health=
Application/tasktracker-staging  sync=Synced  health=

$ argocd app get root
Name:               argocd/root
Project:            platform
Server:             https://kubernetes.default.svc
Namespace:          argocd
URL:                https://localhost:8080/applications/root
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           main
  Path:             argocd
SyncWindow:         Sync Allowed
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main (671dd8e)
Health Status:      Healthy

GROUP        KIND         NAMESPACE  NAME                 STATUS  HEALTH   HOOK  MESSAGE
argoproj.io  Application  argocd     tasktracker-dev      Synced  Healthy        application.argoproj.io/tasktracker-dev unchanged
argoproj.io  Application  argocd     tasktracker-staging  Synced  Missing        application.argoproj.io/tasktracker-staging unchanged
argoproj.io  AppProject   argocd     dso202               Synced                 
argoproj.io  Application  argocd     platform-dev         Synced  Healthy        
argoproj.io  Application  argocd     platform-staging     Synced  Healthy        
argoproj.io  Application  argocd     sealed-secrets       Synced  Healthy        

$ argocd app get tasktracker-staging
Name:               argocd/tasktracker-staging
Project:            dso202
Server:             https://kubernetes.default.svc
Namespace:          dso202-staging
URL:                https://localhost:8080/applications/tasktracker-staging
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           v1.0.0
  Path:             charts/tasktracker
  Helm Values:      ../../environments/staging/values.yaml
SyncWindow:         Sync Allowed
Sync Policy:        Manual
Sync Status:        OutOfSync from v1.0.0 (5f9760f)
Health Status:      Missing

GROUP  KIND            NAMESPACE       NAME                         STATUS     HEALTH   HOOK  MESSAGE
       ConfigMap       dso202-staging  tasktracker-backend-config   OutOfSync  Missing        
       ConfigMap       dso202-staging  tasktracker-db-config        OutOfSync  Missing        
       ConfigMap       dso202-staging  tasktracker-frontend-config  OutOfSync  Missing        
       ConfigMap       dso202-staging  tasktracker-frontend-nginx   OutOfSync  Missing        
       Service         dso202-staging  tasktracker-backend          OutOfSync  Missing        
       Service         dso202-staging  tasktracker-db               OutOfSync  Missing        
       Service         dso202-staging  tasktracker-frontend         OutOfSync  Missing        
       ServiceAccount  dso202-staging  tasktracker-backend          OutOfSync  Missing        
       ServiceAccount  dso202-staging  tasktracker-db               OutOfSync  Missing        
       ServiceAccount  dso202-staging  tasktracker-frontend         OutOfSync  Missing        
apps   Deployment      dso202-staging  tasktracker-backend          OutOfSync  Missing        
apps   Deployment      dso202-staging  tasktracker-frontend         OutOfSync  Missing        
apps   StatefulSet     dso202-staging  tasktracker-db               OutOfSync  Missing
```

### Staging: manual sync, Pods, smoke test, reachable through port-forward
```text
$ argocd app sync tasktracker-staging --timeout 300
TIMESTAMP                  GROUP        KIND       NAMESPACE                      NAME           STATUS    HEALTH        HOOK  MESSAGE
2026-11-29T18:44:14+06:00          ConfigMap      dso202-staging  tasktracker-frontend-nginx   OutOfSync  Missing              
2026-11-29T18:44:14+06:00            Service      dso202-staging        tasktracker-db         OutOfSync  Missing              
2026-11-29T18:44:14+06:00            Service      dso202-staging  tasktracker-frontend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging  tasktracker-frontend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00   apps  Deployment      dso202-staging   tasktracker-backend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00   apps  Deployment      dso202-staging  tasktracker-frontend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00          ConfigMap      dso202-staging  tasktracker-frontend-config  OutOfSync  Missing              
2026-11-29T18:44:14+06:00            Service      dso202-staging   tasktracker-backend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging   tasktracker-backend         OutOfSync  Missing              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging        tasktracker-db         OutOfSync  Missing              
2026-11-29T18:44:14+06:00   apps  StatefulSet     dso202-staging        tasktracker-db         OutOfSync  Missing              
2026-11-29T18:44:14+06:00          ConfigMap      dso202-staging  tasktracker-backend-config   OutOfSync  Missing              
2026-11-29T18:44:14+06:00          ConfigMap      dso202-staging  tasktracker-db-config        OutOfSync  Missing              
2026-11-29T18:44:14+06:00            Service      dso202-staging        tasktracker-db     Synced  Healthy              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging   tasktracker-backend     Synced  Missing              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging        tasktracker-db     Synced  Missing              
2026-11-29T18:44:14+06:00         ServiceAccount  dso202-staging  tasktracker-frontend     Synced  Missing              
2026-11-29T18:44:14+06:00          ConfigMap      dso202-staging  tasktracker-db-config    Synced  Missing              
2026-11-29T18:44:15+06:00   apps  StatefulSet  dso202-staging        tasktracker-db    Synced  Progressing              
2026-11-29T18:44:16+06:00          ConfigMap      dso202-staging  tasktracker-db-config    Synced  Missing                  configmap/tasktracker-db-config created
2026-11-29T18:44:16+06:00            Service      dso202-staging        tasktracker-db     Synced  Healthy                  service/tasktracker-db created
2026-11-29T18:44:16+06:00   apps  StatefulSet     dso202-staging        tasktracker-db     Synced  Progressing              statefulset.apps/tasktracker-db created
2026-11-29T18:44:16+06:00         ServiceAccount  dso202-staging   tasktracker-backend     Synced  Missing                  serviceaccount/tasktracker-backend created
2026-11-29T18:44:16+06:00         ServiceAccount  dso202-staging  tasktracker-frontend     Synced  Missing                  serviceaccount/tasktracker-frontend created
2026-11-29T18:44:16+06:00         ServiceAccount  dso202-staging        tasktracker-db     Synced  Missing                  serviceaccount/tasktracker-db created
2026-11-29T18:44:24+06:00   apps  StatefulSet  dso202-staging        tasktracker-db    Synced  Healthy              statefulset.apps/tasktracker-db created
2026-11-29T18:44:24+06:00   apps  Deployment  dso202-staging   tasktracker-backend          Synced  Progressing              
2026-11-29T18:44:24+06:00          ConfigMap  dso202-staging  tasktracker-backend-config    Synced  Missing                  
2026-11-29T18:44:24+06:00            Service  dso202-staging   tasktracker-backend          Synced  Healthy                  
2026-11-29T18:44:26+06:00          ConfigMap   dso202-staging  tasktracker-backend-config    Synced  Missing                  configmap/tasktracker-backend-config created
2026-11-29T18:44:26+06:00   apps  StatefulSet  dso202-staging        tasktracker-db          Synced  Healthy                  statefulset rolling update complete 1 pods at revision tasktracker-db-9f8b97747...
2026-11-29T18:44:26+06:00            Service   dso202-staging   tasktracker-backend          Synced  Healthy                  service/tasktracker-backend created
2026-11-29T18:44:26+06:00   apps  Deployment   dso202-staging   tasktracker-backend          Synced  Progressing              deployment.apps/tasktracker-backend created
2026-11-29T18:44:30+06:00   apps  Deployment  dso202-staging   tasktracker-backend    Synced  Healthy              deployment.apps/tasktracker-backend created
2026-11-29T18:44:30+06:00          ConfigMap  dso202-staging  tasktracker-frontend-config    Synced  Missing              
2026-11-29T18:44:30+06:00            Service  dso202-staging  tasktracker-frontend           Synced  Healthy              
2026-11-29T18:44:30+06:00          ConfigMap  dso202-staging  tasktracker-frontend-nginx     Synced  Missing              
2026-11-29T18:44:30+06:00   apps  Deployment  dso202-staging  tasktracker-frontend    Synced  Progressing              
2026-11-29T18:44:31+06:00   apps  Deployment  dso202-staging  tasktracker-frontend    Synced  Healthy              
2026-11-29T18:44:32+06:00          ConfigMap  dso202-staging  tasktracker-frontend-config    Synced  Missing              configmap/tasktracker-frontend-config created
2026-11-29T18:44:32+06:00          ConfigMap  dso202-staging  tasktracker-frontend-nginx     Synced  Missing              configmap/tasktracker-frontend-nginx created
2026-11-29T18:44:32+06:00            Service  dso202-staging  tasktracker-frontend           Synced  Healthy              service/tasktracker-frontend created
2026-11-29T18:44:32+06:00   apps  Deployment  dso202-staging  tasktracker-frontend           Synced  Healthy              deployment.apps/tasktracker-frontend created
2026-11-29T18:44:32+06:00  batch         Job  dso202-staging  tasktracker-smoke-test   Running   Synced    PostSync  job.batch/tasktracker-smoke-test created
2026-11-29T18:44:36+06:00  batch         Job  dso202-staging  tasktracker-smoke-test  Succeeded   Synced    PostSync  Reached expected number of succeeded pods

Name:               argocd/tasktracker-staging
Project:            dso202
Server:             https://kubernetes.default.svc
Namespace:          dso202-staging
URL:                https://localhost:8080/applications/tasktracker-staging
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           v1.0.0
  Path:             charts/tasktracker
  Helm Values:      ../../environments/staging/values.yaml
SyncWindow:         Sync Allowed
Sync Policy:        Manual
Sync Status:        Synced to v1.0.0 (5f9760f)
Health Status:      Healthy

Operation:          Sync
Sync Revision:      5f9760f071fc6fba48697f9214bf0ee29aa78de2
Phase:              Succeeded
Start:              2026-11-29 18:44:14 +0600 +06
Finished:           2026-11-29 18:44:36 +0600 +06
Duration:           22s
Message:            successfully synced (no more tasks)

GROUP  KIND            NAMESPACE       NAME                         STATUS     HEALTH   HOOK      MESSAGE
       ServiceAccount  dso202-staging  tasktracker-backend          Synced                        serviceaccount/tasktracker-backend created
       ServiceAccount  dso202-staging  tasktracker-db               Synced                        serviceaccount/tasktracker-db created
       ServiceAccount  dso202-staging  tasktracker-frontend         Synced                        serviceaccount/tasktracker-frontend created
       ConfigMap       dso202-staging  tasktracker-db-config        Synced                        configmap/tasktracker-db-config created
       Service         dso202-staging  tasktracker-db               Synced     Healthy            service/tasktracker-db created
apps   StatefulSet     dso202-staging  tasktracker-db               Synced     Healthy            statefulset rolling update complete 1 pods at revision tasktracker-db-9f8b97747...
       ConfigMap       dso202-staging  tasktracker-backend-config   Synced                        configmap/tasktracker-backend-config created
       Service         dso202-staging  tasktracker-backend          Synced     Healthy            service/tasktracker-backend created
apps   Deployment      dso202-staging  tasktracker-backend          Synced     Healthy            deployment.apps/tasktracker-backend created
       ConfigMap       dso202-staging  tasktracker-frontend-config  Synced                        configmap/tasktracker-frontend-config created
       ConfigMap       dso202-staging  tasktracker-frontend-nginx   Synced                        configmap/tasktracker-frontend-nginx created
       Service         dso202-staging  tasktracker-frontend         Synced     Healthy            service/tasktracker-frontend created
apps   Deployment      dso202-staging  tasktracker-frontend         Synced     Healthy            deployment.apps/tasktracker-frontend created
batch  Job             dso202-staging  tasktracker-smoke-test       Succeeded  Synced   PostSync  Reached expected number of succeeded pods

$ kubectl get pods,job,svc -n dso202-staging
NAME                                        READY   STATUS      RESTARTS   AGE
pod/tasktracker-backend-6fb5447795-nnbf2    1/1     Running     0          14s
pod/tasktracker-db-0                        1/1     Running     0          24s
pod/tasktracker-frontend-59c8d8bc8b-hbwwm   1/1     Running     0          8s
pod/tasktracker-smoke-test-2l4kb            0/1     Completed   0          6s

NAME                               STATUS     COMPLETIONS   DURATION   AGE
job.batch/tasktracker-smoke-test   Complete   1/1           3s         6s

NAME                           TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)          AGE
service/tasktracker-backend    ClusterIP   10.96.37.220   <none>        8080/TCP         14s
service/tasktracker-db         ClusterIP   None           <none>        5432/TCP         24s
service/tasktracker-frontend   NodePort    10.96.170.68   <none>        8080:30081/TCP   8s

$ kubectl logs job/tasktracker-smoke-test -n dso202-staging
[{"id":1,"title":"Set up kind cluster","description":"Bring up the local cluster from Practical 1","status":"done","created_at":"2026-11-29T12:44:19.904Z"},{"id":2,"title":"Write namespace manifest","description":"One namespace for all assignment resources","status":"in_progress","created_at":"2026-11-29T12:44:19.904Z"},{"id":3,"title":"Wire ConfigMap and Secret","description":"DB_* and POSTGRES_* must carry matching values","status":"pending","created_at":"2026-11-29T12:44:19.904Z"}]
$ kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080   # in a second terminal

$ curl -s -o /dev/null -w 'staging GET / -> HTTP %{http_code}
' http://localhost:8081/
staging GET / -> HTTP 200

$ curl -s http://localhost:8081/api/tasks | grep -o '"title":"[^"]*"'
"title":"Set up kind cluster"
"title":"Write namespace manifest"
"title":"Wire ConfigMap and Secret"
```

### Root Application after the first staging sync
```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy

$ argocd app get root
Name:               argocd/root
Project:            platform
Server:             https://kubernetes.default.svc
Namespace:          argocd
URL:                https://localhost:8080/applications/root
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           main
  Path:             argocd
SyncWindow:         Sync Allowed
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main (671dd8e)
Health Status:      Healthy

GROUP        KIND         NAMESPACE  NAME                 STATUS  HEALTH   HOOK  MESSAGE
argoproj.io  Application  argocd     tasktracker-dev      Synced  Healthy        application.argoproj.io/tasktracker-dev unchanged
argoproj.io  Application  argocd     tasktracker-staging  Synced  Healthy        application.argoproj.io/tasktracker-staging unchanged
argoproj.io  AppProject   argocd     dso202               Synced                 
argoproj.io  Application  argocd     platform-dev         Synced  Healthy        
argoproj.io  Application  argocd     platform-staging     Synced  Healthy        
argoproj.io  Application  argocd     sealed-secrets       Synced  Healthy
```

**Observation.** Before the staging sync the root was `Synced`/`Healthy` while it listed
`tasktracker-staging` as `Missing`. Argo CD v3.5.6 does not let a child in `Missing` health lower
the parent's health (the brief expected `Progressing`). `Progressing` does propagate: see 18:40:46
in the watch above, when the root went `Synced`/`Progressing` while `tasktracker-dev` rolled out.
Answer Q3: README.md, section 7.

**Screenshot:** `tasktracker-dev` Healthy and Synced to `main`: ConfigMaps, Services, ServiceAccounts, the two Deployments with their ReplicaSets and Pods, the database StatefulSet with `tasktracker-db-0`, and the PostSync `tasktracker-smoke-test` hook Job (anchor icon) whose Pod completed.

![tasktracker-dev resource tree](screenshots/task5-dev-tree.png)

**Screenshot:** the dev frontend on NodePort `30080` (`http://localhost:30080`): status badge "BACKEND + DB ONLINE", and task #5 created through the UI and stored in the dev database.

![dev frontend on localhost:30080](screenshots/task5-dev-frontend.png)

**Screenshot:** the staging frontend through `kubectl port-forward` on `http://localhost:8081`. Tasks #4 and #5 differ from dev's: staging has its own database, credentials and namespace.

![staging frontend on localhost:8081](screenshots/task5-staging-frontend.png)

---

## Task 6

### Steps 1–3 — account, password, permissions before the logs rule
```text
$ argocd account list
NAME      ENABLED  CAPABILITIES
admin     true     login
reviewer  true     login

$ argocd account update-password --account reviewer   # prompts answered; passwords not recorded
  Password updated

$ argocd login localhost:8080 --username reviewer --insecure --name reviewer
'reviewer:login' logged in successfully
Context 'reviewer' updated

$ argocd --argocd-context reviewer app list
NAME                        CLUSTER                         NAMESPACE       PROJECT  STATUS  HEALTH   SYNCPOLICY  CONDITIONS  REPO                                          PATH                TARGET
argocd/tasktracker-dev      https://kubernetes.default.svc  dso202-dev      dso202   Synced  Healthy  Auto-Prune  <none>      https://github.com/Wangpos/dso202-gitops.git  charts/tasktracker  main
argocd/tasktracker-staging  https://kubernetes.default.svc  dso202-staging  dso202   Synced  Healthy  Manual      <none>      https://github.com/Wangpos/dso202-gitops.git  charts/tasktracker  v1.0.0

$ argocd --argocd-context reviewer account can-i get applications 'dso202/tasktracker-dev'
yes

$ argocd --argocd-context reviewer account can-i sync applications 'dso202/tasktracker-dev'
no

$ argocd --argocd-context reviewer account can-i get logs 'dso202/tasktracker-dev'
no

$ argocd --argocd-context reviewer proj get platform
{"level":"fatal","msg":"rpc error: code = PermissionDenied desc = permission denied: projects, get, platform, sub: reviewer, iat: 2026-11-29T12:45:00Z","time":"2026-11-29T18:45:01+06:00"}

$ argocd --argocd-context reviewer app sync tasktracker-dev
{"level":"fatal","msg":"rpc error: code = PermissionDenied desc = permission denied: applications, sync, dso202/tasktracker-dev, sub: reviewer, iat: 2026-11-29T12:45:00Z","time":"2026-11-29T18:45:01+06:00"}
```

### Step 4 — logs rule enabled by a commit and the bootstrap layer re-applied

After the rule was applied, `can-i get logs` answered `yes`, but every log request (also as
`admin`) returned no lines, because Argo CD hides resource-tree children whose kind is not in the
project whitelist, and the Pods were therefore not part of the application's tree. `ReplicaSet` and
`Pod` were added to the `dso202` whitelist in commit `7695903` (delivered by the root), after which
the Pods appear in the tree and their logs are readable by `reviewer`.
```text
$ git log --oneline -1
51a215c Task 6: grant the reviewer account read access to logs in project dso202

$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts | grep -E "configmap/argocd-(rbac-)?cm"
configmap/argocd-cm serverside-applied
configmap/argocd-cmd-params-cm serverside-applied
configmap/argocd-rbac-cm serverside-applied

$ argocd --argocd-context reviewer account can-i get logs 'dso202/tasktracker-dev'
yes

$ argocd --argocd-context reviewer account can-i get logs 'platform/platform-dev'
no

$ argocd context
CURRENT  NAME            SERVER
*        localhost:8080  localhost:8080
         reviewer        localhost:8080

$ kubectl get appproject dso202 -n argocd -o jsonpath='{.spec.namespaceResourceWhitelist[*].kind}'
Deployment StatefulSet Service ConfigMap ServiceAccount Job ReplicaSet Pod
$ argocd --argocd-context reviewer app logs tasktracker-dev --group apps --kind Deployment --name tasktracker-backend --tail 5
[db] connected
[server] listening on :8080

$ argocd --argocd-context reviewer app logs tasktracker-dev --kind StatefulSet --group apps --name tasktracker-db --tail 3
2026-11-29 12:40:52.753 UTC [1] LOG:  database system is ready to accept connections
2026-11-29 12:45:52.847 UTC [62] LOG:  checkpoint starting: time
2026-11-29 12:45:57.692 UTC [62] LOG:  checkpoint complete: wrote 51 buffers (0.3%); 0 WAL file(s) added, 0 removed, 0 recycled; write=4.837 s, sync=0.003 s, total=4.845 s; sync files=16, longest=0.001 s, average=0.001 s; distance=279 kB, estimate=279 kB; lsn=0/196B1D0, redo lsn=0/196B178

$ argocd --argocd-context reviewer app sync tasktracker-dev
{"level":"fatal","msg":"rpc error: code = PermissionDenied desc = permission denied: applications, sync, dso202/tasktracker-dev, sub: reviewer, iat: 2026-11-29T12:45:00Z","time":"2026-11-29T18:47:25+06:00"}

$ argocd context
CURRENT  NAME            SERVER
*        localhost:8080  localhost:8080
         reviewer        localhost:8080
```

**Screenshot:** `reviewer` signed in (private window): the Applications page lists only the two `dso202` Applications; the four `platform` Applications are not visible.

![reviewer sees only the dso202 Applications](screenshots/task6-reviewer-apps.png)

**Screenshot:** the same `reviewer` session reading the logs of the backend Pod `tasktracker-backend-6fb5447795-rzr5h` (Logs tab): `[db] connected` and `[server] listening on :8080`. This works because of the `logs, get, dso202/*` policy and the ReplicaSet/Pod entries in the `dso202` whitelist.

![reviewer reading backend Pod logs](screenshots/task6-reviewer-logs.png)

**Screenshot:** the same session pressing **Sync → Synchronize** on `tasktracker-dev`. The API server refuses it: `permission denied: applications, sync, dso202/tasktracker-dev, sub: reviewer`. No policy grants `sync`, and `policy.default` is empty.

![reviewer sync attempt denied](screenshots/task6-reviewer-sync-denied.png)

Answer Q4: README.md, section 7.

---

## Task 7

> **Images used: self-built stand-ins, not the published `1.1` images.** The `1.1` tags of
> `sarojsanyasi/dso202-frontend` and `sarojsanyasi/dso202-backend` that this task depends on
> have never been published (proof below). To carry out the whole GitOps workflow anyway, two
> stand-in images were built locally from the published `1.0` images and loaded into kind with
> `kind load docker-image` (section 13). They are named **`wangpos/dso202-frontend:1.1`** and
> **`wangpos/dso202-backend:1.1`** so that they can never be mistaken for the instructor's
> images. They were never pushed to a registry. Their build files are in
> [`docs/task7-standin/`](task7-standin/). They reproduce the behaviour the brief describes:
>
> | Stand-in | Built from | Change compared with `1.0` |
> |---|---|---|
> | `wangpos/dso202-frontend:1.1` | `sarojsanyasi/dso202-frontend:1.0` | Page header reads "task tracker — **release 1.1**" (visible change) |
> | `wangpos/dso202-backend:1.1` | `sarojsanyasi/dso202-backend:1.0` | Refuses to start unless `APP_ENV` is `dev`, `staging` or `production` (the new required value) |
>
> Everything else is exactly as the brief asks: every change went through a branch and a
> squash-merged pull request, the tags `v1.1.0` and `v1.2.0` are real, and no live object was
> edited by hand.

### Why stand-ins: the published images have no `1.1` tag

Docker Hub on 29 November 2026 listed only tag `1.0` for `sarojsanyasi/dso202-frontend`,
`sarojsanyasi/dso202-backend` and `sarojsanyasi/dso202-db`. They were checked again on
30 November 2026 at 05:24 (UTC+6) with the Docker Hub registry API, listing every tag of each
repository:

```text
$ for r in frontend backend db; do curl -s "https://hub.docker.com/v2/repositories/sarojsanyasi/dso202-$r/tags?page_size=100" | <list names>; done
sarojsanyasi/dso202-frontend  count=1 tags=1.0 (pushed 2026-08-18)
sarojsanyasi/dso202-backend  count=1 tags=1.0 (pushed 2026-08-18)
sarojsanyasi/dso202-db  count=1 tags=1.0 (pushed 2026-08-18)
```

![dso202-frontend on Docker Hub: only tag 1.0](screenshots/task7-dockerhub-frontend-1.0-only.png)

![dso202-backend on Docker Hub: only tag 1.0](screenshots/task7-dockerhub-backend-1.0-only.png)

```text
$ docker build -t wangpos/dso202-frontend:1.1 docs/task7-standin/frontend
$ docker build -t wangpos/dso202-backend:1.1  docs/task7-standin/backend
$ kind load docker-image wangpos/dso202-frontend:1.1 wangpos/dso202-backend:1.1 --name dso202-gitops
$ docker images | grep wangpos
wangpos/dso202-backend:1.1     1ce0bc46945a   164MB
wangpos/dso202-frontend:1.1    e09e8ce52c45   79.5MB
```

### Pull requests

All six pull requests were squash-merged, and each branch was deleted after its merge.

```text
$ gh pr list --state all
6	Promote staging to v1.2.0	promote/staging-v1.2.0	MERGED	2026-11-30T11:11:55Z
5	Release: backend 1.1 with APP_ENV (fix forward)	fix/backend-1.1-app-env	MERGED	2026-11-30T11:10:44Z
4	Revert: backend 1.1 (crash-loops without APP_ENV)	revert/backend-1.1	MERGED	2026-11-30T11:09:20Z
3	Release: backend 1.1	release/backend-1.1	MERGED	2026-11-30T09:30:34Z
2	Promote staging to v1.1.0	promote/staging-v1.1.0	MERGED	2026-11-30T08:51:41Z
1	Release: frontend 1.1	release/frontend-1.1	MERGED	2026-11-30T08:48:12Z
```

(`gh` prints merge times in UTC; the times below are local, UTC+6.)

### Part A — a successful release

**Step 1: frontend `1.1` in both values files (PR #1 → `9a63718`, merged 14:48:23).**
Only `frontend.image` changes, in `environments/dev/values.yaml` and
`environments/staging/values.yaml`.

**Step 2: dev deploys it without anyone touching the cluster.** Polled every ~5 s:

```text
14:50:41 rev=18fb041 op=Succeeded health=Healthy img=sarojsanyasi/dso202-frontend:1.0
14:50:46 rev=9a63718 op=Running health=Healthy img=sarojsanyasi/dso202-frontend:1.0
14:50:52 rev=9a63718 op=Running health=Progressing img=wangpos/dso202-frontend:1.1
14:50:57 rev=9a63718 op=Running health=Healthy img=wangpos/dso202-frontend:1.1
14:51:02 rev=9a63718 op=Succeeded health=Healthy img=wangpos/dso202-frontend:1.1

$ kubectl get pods -n dso202-dev
NAME                                   READY   STATUS      RESTARTS   AGE
tasktracker-backend-6fb5447795-rzr5h   1/1     Running     0          19h
tasktracker-db-0                       1/1     Running     0          19h
tasktracker-frontend-67dcf5b87-rgb42   1/1     Running     0          34s
tasktracker-smoke-test-5gdsg           0/1     Completed   0          28s

$ curl -s http://localhost:30080/ | grep -o 'class="subhead">[^<]*'
class="subhead">task tracker &mdash; release 1.1
```

The change took about 2 min 20 s to reach dev: the polling interval, then a 15 s rollout with the
PostSync smoke test passing. Only the frontend Pod was replaced.

**Step 3: tag the release.**

```text
$ git tag -a v1.1.0 9a63718 -m "Release: frontend 1.1" && git push origin v1.1.0
$ git ls-remote --tags origin        # peeled (commit) lines
5f9760f071fc6fba48697f9214bf0ee29aa78de2	refs/tags/v1.0.0^{}
9a63718a15ab9305308e1b06aa67afd8f9b7cca0	refs/tags/v1.1.0^{}
```

**Step 4: promote staging (PR #2 → `a6a7e15`)**. The PR changes only `targetRevision: v1.0.0` →
`v1.1.0` in `argocd/applications/tasktracker-staging.yaml`.

**Step 5: staging waits at the gate.** After the merge the root Application updated
`tasktracker-staging`, but staging has no automated sync, so nothing was deployed:

```text
$ argocd app get tasktracker-staging
  Target:           v1.1.0
Sync Policy:        Manual
Sync Status:        OutOfSync from v1.1.0 (9a63718)
Health Status:      Healthy
...
apps   Deployment      dso202-staging  tasktracker-frontend         OutOfSync  Healthy            deployment.apps/tasktracker-frontend unchanged

$ curl -s http://localhost:8081/ | grep -o 'class="subhead">[^<]*'      # staging still serves the old header
class="subhead">task tracker &mdash; unit i deployment demo
$ kubectl get deploy tasktracker-frontend -n dso202-staging -o jsonpath='{..image}'
sarojsanyasi/dso202-frontend:1.0
```

![tasktracker-staging OutOfSync from v1.1.0, before the manual sync](screenshots/task7-staging-outofsync.png)

![staging on port 8081 still showing the old 1.0 header](screenshots/task7-staging-old-header.png)

**Step 6: manual sync.**

```text
$ argocd app sync tasktracker-staging          # 15:29:44
...
2026-11-30T15:29:51+06:00   apps  Deployment  dso202-staging  tasktracker-frontend           Synced  Healthy              deployment.apps/tasktracker-frontend configured
2026-11-30T15:29:56+06:00  batch         Job  dso202-staging  tasktracker-smoke-test  Succeeded   Synced    PostSync  Reached expected number of succeeded pods
Sync Status:        Synced to v1.1.0 (9a63718)
Health Status:      Healthy
Phase:              Succeeded
Message:            successfully synced (no more tasks)

$ curl -s http://localhost:8081/ | grep -o 'class="subhead">[^<]*'
class="subhead">task tracker &mdash; release 1.1
```

### Part B — a faulty release, revert, fix forward

**Step 1: backend `1.1` without its new required value (PR #3).**
**Bad commit: `31d33ce`** ("Release: backend 1.1 (dev and staging values)", merged 15:30:45).
It changes only `backend.image` in both values files.

**Steps 2–5: observed without intervening.**

```text
15:31:36 rev=a6a7e15 sync=Synced health=Healthy op=Succeeded
15:31:41 rev=31d33ce sync=OutOfSync health=Healthy op=Running
15:31:46 rev=31d33ce sync=Synced health=Progressing op=Running
   ... (Progressing for 2 minutes) ...
15:33:41 rev=31d33ce sync=Synced health=Progressing op=Running
15:33:46 rev=31d33ce sync=Synced health=Degraded op=Running

$ argocd app get tasktracker-dev
Sync Status:        Synced to main (31d33ce)
Health Status:      Degraded
apps   Deployment      dso202-dev  tasktracker-backend          Synced  Degraded        Deployment "tasktracker-backend" exceeded its progress deadline

$ kubectl get deploy tasktracker-backend -n dso202-dev -o jsonpath='{range .status.conditions[*]}{.type}={.status} {.reason}: {.message}{"\n"}{end}'
Available=True MinimumReplicasAvailable: Deployment has minimum availability.
Progressing=False ProgressDeadlineExceeded: ReplicaSet "tasktracker-backend-6f4b8cd6" has timed out progressing.

$ kubectl get pods -n dso202-dev
NAME                                  READY  STATUS            RESTARTS  AGE
tasktracker-backend-6f4b8cd6-tq5jc    0/1    CrashLoopBackOff  4         (48s
tasktracker-backend-6fb5447795-rzr5h  1/1    Running           0         20h
tasktracker-db-0                      1/1    Running           0         20h
tasktracker-frontend-67dcf5b87-rgb42  1/1    Running           0         43m
tasktracker-smoke-test-5gdsg          0/1    Completed         0         43m

$ kubectl get job tasktracker-smoke-test -n dso202-dev -o custom-columns=NAME:.metadata.name,CREATED:.metadata.creationTimestamp,DONE:.status.succeeded
NAME                     CREATED                DONE
tasktracker-smoke-test   2026-11-30T08:50:54Z   1              # the Part A run (14:50:54); not re-run

$ curl -s -o /dev/null -w 'frontend http: %{http_code}\n' http://localhost:30080/
frontend http: 200
$ curl -s -o /dev/null -w 'api via frontend: %{http_code}\n' http://localhost:30080/api/tasks
api via frontend: 200

$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Degraded
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Degraded
tasktracker-staging   Synced        Healthy
```

| Brief's question | Observation |
|---|---|
| Sync status | **Synced** to `main (31d33ce)`: the Deployment in the cluster matches Git exactly |
| Health status | **Degraded** after `progressDeadlineSeconds: 120` (Progressing 15:31:46 → Degraded 15:33:46) |
| New backend Pod | `tasktracker-backend-6f4b8cd6-tq5jc`, **CrashLoopBackOff**, 0/1 |
| Old backend Pod | `tasktracker-backend-6fb5447795-rzr5h` **still Running 1/1**, because `maxUnavailable: 0` never removes it while the new one is not Ready |
| Smoke test | **Did not run.** The backend (wave 1) never became Healthy, so the sync operation never reached the frontend wave or the PostSync hook. The Argo CD UI later reported "Sync failed to 31d33ce" (15:42:06) |
| Is the application reachable? | **Yes.** The frontend and `/api/tasks` both return 200, served by the old backend Pod |
| Root | Turned **Degraded** too: unlike `Missing` (Q3), a `Degraded` child propagates to the parent |
| Staging | Unaffected: Synced/Healthy on `v1.1.0`, which does not contain `31d33ce` |

![tasktracker-dev Synced to 31d33ce but Degraded, last sync failed](screenshots/task7-dev-degraded.png)

**Step 6: diagnose.** The new Pod's `kubectl describe`:

```text
$ kubectl describe pod tasktracker-backend-6f4b8cd6-tq5jc -n dso202-dev
Containers:
  backend:
    Image:          wangpos/dso202-backend:1.1
    State:          Waiting
      Reason:       CrashLoopBackOff
    Last State:     Terminated
      Reason:       Error
      Exit Code:    1
    Ready:          False
    Restart Count:  23
Events:
  Normal   Pulled   4m7s (x24 over 97m)   kubelet  spec.containers{backend}: Container image "wangpos/dso202-backend:1.1" already present on machine and can be accessed by the pod
  Warning  BackOff  100s (x122 over 97m)  kubelet  spec.containers{backend}: Back-off restarting failed container backend in pod tasktracker-backend-6f4b8cd6-tq5jc_dso202-dev(...)
```

The image was pulled without error, so this is not a pull or registry fault. The container
starts and exits immediately with code 1. The log gives the reason:

```text
$ kubectl logs tasktracker-backend-6f4b8cd6-tq5jc -n dso202-dev
[config] APP_ENV is required since release 1.1 (one of: dev, staging, production); got "". Refusing to start.
```

**Exact log line:** `[config] APP_ENV is required since release 1.1 (one of: dev, staging, production); got "". Refusing to start.`
Release `1.1` needs a configuration value that `1.0` did not need, and the chart does not supply it.

**Step 6 (cont.): try a rollback.** It is refused:

```text
$ argocd app rollback tasktracker-dev
{"level":"fatal","msg":"rpc error: code = FailedPrecondition desc = rollback cannot be initiated when auto-sync is enabled","time":"2026-11-30T17:09:03+06:00"}
exit code: 20
```

The reason is answered in Q5 of the README.

**Step 7: revert through Git (PR #4 → `a9bcbb4`).** The branch was `revert/backend-1.1`.
PR #3 was squash-merged, so `31d33ce` is a normal single-parent commit and a plain revert
applies (no `-m 1`):

```text
$ git switch -c revert/backend-1.1
$ git revert --no-commit 31d33ce && git commit      # 'Revert "Release: backend 1.1 (dev and staging values)"'
 environments/dev/values.yaml     | 4 +---
 environments/staging/values.yaml | 4 +---
$ git push -u origin revert/backend-1.1 && gh pr create ... && gh pr merge 4 --squash --delete-branch

17:09:43 OutOfSync a9bcbb4 Degraded Running
17:09:53 Synced    a9bcbb4 Healthy  Running
17:10:03 Synced    a9bcbb4 Healthy  Succeeded

$ kubectl get pods -n dso202-dev
NAME                                   READY   STATUS      RESTARTS   AGE
tasktracker-backend-6fb5447795-rzr5h   1/1     Running     0          22h
tasktracker-db-0                       1/1     Running     0          22h
tasktracker-frontend-67dcf5b87-rgb42   1/1     Running     0          139m
tasktracker-smoke-test-xrghn           0/1     Completed   0          19s
$ kubectl get deploy tasktracker-backend -n dso202-dev -o jsonpath='{..image}'
sarojsanyasi/dso202-backend:1.0
```

Dev was Healthy again about 20 s after the merge. The Deployment went back to the `1.0` template,
so the failing ReplicaSet was scaled to 0, and the old Pod, which had served traffic the whole
time, was kept. The smoke test passed.

**Step 8: fix forward (PR #5 → `e330a0d`).** Backend `1.1` again, now with the required
value. Under requirement **C2** the value is not baked into the image or the Deployment: it goes
into the chart's `backend.env` map, which the chart merges with its defaults into the
`tasktracker-backend-config` ConfigMap (loaded through `envFrom`):

```diff
 backend:
   image:
-    tag: "1.0"
+    # Task 7: self-built stand-in for the unpublished sarojsanyasi/dso202-backend:1.1
+    repository: wangpos/dso202-backend
+    tag: "1.1"
   replicas: 1
+  # C2 - release 1.1 refuses to start without APP_ENV. Merged with the
+  # chart defaults into the tasktracker-backend-config ConfigMap.
+  env:
+    APP_ENV: "dev"          # "staging" in environments/staging/values.yaml
```

```text
17:11:03 OutOfSync e330a0d Healthy Running
17:11:13 Synced    e330a0d Healthy Running
17:11:23 Synced    e330a0d Healthy Succeeded

$ kubectl get pods -n dso202-dev
NAME                                   READY   STATUS        RESTARTS   AGE
tasktracker-backend-6fb5447795-rzr5h   1/1     Terminating   0          22h
tasktracker-backend-796fd7db48-xhh55   1/1     Running       0          30s
tasktracker-db-0                       1/1     Running       0          22h
tasktracker-frontend-67dcf5b87-rgb42   1/1     Running       0          140m
tasktracker-smoke-test-svh7v           0/1     Completed     0          22s
$ kubectl get deploy tasktracker-backend -n dso202-dev -o jsonpath='{..image}'
wangpos/dso202-backend:1.1
$ kubectl get cm tasktracker-backend-config -n dso202-dev -o jsonpath='APP_ENV={.data.APP_ENV}'
APP_ENV=dev
$ kubectl logs tasktracker-backend-796fd7db48-xhh55 -n dso202-dev
[config] release 1.1, APP_ENV=dev
[db] connected
[server] listening on :8080
$ curl -s -o /dev/null -w '%{http_code}\n' http://localhost:30080/api/tasks
200
```

**Step 9: tag and promote (tag `v1.2.0` → `e330a0d`; PR #6 → `8d3a3ae`).**

```text
$ git tag -a v1.2.0 e330a0d -m "Release 1.2.0: frontend 1.1 + backend 1.1 with APP_ENV" && git push origin v1.2.0
$ git tag -n1
v1.0.0          Baseline release: images 1.0
v1.1.0          Release: frontend 1.1
v1.2.0          Release 1.2.0: frontend 1.1 + backend 1.1 with APP_ENV

$ argocd app get tasktracker-staging      # 17:12:29, after merging PR #6, before the manual sync
  Target:           v1.2.0
Sync Policy:        Manual
Sync Status:        OutOfSync from v1.2.0 (e330a0d)
Health Status:      Healthy
       ConfigMap       dso202-staging  tasktracker-backend-config   OutOfSync
apps   Deployment      dso202-staging  tasktracker-backend          OutOfSync  Healthy

$ argocd app sync tasktracker-staging     # 17:12:38
$ argocd app get tasktracker-staging      # 17:13:06
  Target:           v1.2.0
Sync Status:        Synced to v1.2.0 (e330a0d)
Health Status:      Healthy

$ kubectl get pods -n dso202-staging
NAME                                   READY   STATUS        RESTARTS   AGE
tasktracker-backend-5dccd54557-bzfqd   1/1     Running       0          14s
tasktracker-backend-6fb5447795-wwphs   1/1     Terminating   0          12h
tasktracker-db-0                       1/1     Running       0          22h
tasktracker-frontend-67dcf5b87-qwdks   1/1     Running       0          103m
tasktracker-smoke-test-gnrxj           0/1     Completed     0          5s
$ kubectl get cm tasktracker-backend-config -n dso202-staging -o jsonpath='APP_ENV={.data.APP_ENV}'
APP_ENV=staging
$ kubectl logs tasktracker-backend-5dccd54557-bzfqd -n dso202-staging
[config] release 1.1, APP_ENV=staging
[db] connected
[server] listening on :8080
$ curl -s http://localhost:8081/ | grep -o 'task tracker[^<]*'; curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8081/api/tasks
task tracker &mdash; release 1.1
200
```

**Step 10: staging never ran the faulty backend.** Its history contains only the three
tags. `31d33ce` is not reachable from `v1.1.0`, and `v1.2.0` contains both the commit and its
revert, so no staging sync ever rendered `wangpos/dso202-backend:1.1` without `APP_ENV`.

### Git history and Argo CD history

```text
$ git log --oneline --graph --decorate -n 15
* 8d3a3ae (HEAD -> main, origin/main, origin/HEAD) Promote staging to v1.2.0 (#6)
* e330a0d (tag: v1.2.0) Release: backend 1.1 with APP_ENV (fix forward) (#5)
* a9bcbb4 Revert "Release: backend 1.1 (dev and staging values)" (#4)
* 31d33ce Release: backend 1.1 (dev and staging values) (#3)
* a6a7e15 Promote staging to v1.1.0 (#2)
* 9a63718 (tag: v1.1.0) Release: frontend 1.1 (dev and staging values) (#1)
* 18fb041 Docs: Docker Hub screenshots showing the Task 7 images have no 1.1 tag
* edf26ea Docs: state that Task 7 is blocked on the unpublished 1.1 images
* 3ee4b68 Docs: tick the screenshots that are done
* e7ef325 Docs: screenshot of the repository tags (v1.0.0)
* 098d834 Docs: screenshot of the staging drift diff (Task 8, Drill 2)
* c3a75e1 Docs: screenshot of the dev self-heal drill (Task 8, Drill 1)
* 95a1369 Docs: screenshot of the staging frontend on port 8081 (Task 5)
* e85745b Docs: screenshot of the dev frontend on port 30080 (Task 5)
* f825d48 Docs: screenshot of the reviewer's sync attempt being denied (Task 6)

$ argocd app history tasktracker-dev
SOURCE  https://github.com/Wangpos/dso202-gitops.git
ID      DATE                           REVISION
0       2026-11-29 19:08:06 +0600 +06  main (9b9cecf)

SOURCE  https://github.com/Wangpos/DSO202_Assignment_4.git
ID      DATE                           REVISION
1       2026-11-30 05:07:35 +0600 +06  main (95a1369)
2       2026-11-30 14:50:58 +0600 +06  main (9a63718)
3       2026-11-30 17:09:54 +0600 +06  main (a9bcbb4)
4       2026-11-30 17:11:16 +0600 +06  main (e330a0d)

$ argocd app history tasktracker-staging
SOURCE  https://github.com/Wangpos/dso202-gitops.git
ID      DATE                           REVISION
0       2026-11-29 19:08:55 +0600 +06  v1.0.0 (5f9760f)

SOURCE  https://github.com/Wangpos/DSO202_Assignment_4.git
ID      DATE                           REVISION
1       2026-11-30 05:16:36 +0600 +06  v1.0.0 (5f9760f)
2       2026-11-30 15:29:56 +0600 +06  v1.1.0 (9a63718)
3       2026-11-30 17:12:53 +0600 +06  v1.2.0 (e330a0d)
```

`31d33ce` is **absent from the dev history too**, even though dev ran it for 1 h 38 min. Argo CD
adds a history entry only when a sync operation **completes successfully**. The `31d33ce`
operation stalled at wave 1 and finally failed, so it was never recorded. Git, not Argo CD
history, is therefore the complete record of what was released. Entry 0 of each Application was
recorded before the repository move (see "Repository move").

```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy
```

Answer Q5: README.md, section 7. The Synced ≠ Healthy case above is discussed in Q3.

---

## Task 8

### Drill 1 — drift in dev is reverted

**Prediction (written before running):** dev has `selfHeal: true`, so Argo CD detects the replica
drift and scales the backend straight back to 1; the extra Pods are terminated within seconds.
```text
$ kubectl get deployment -n dso202-dev
NAME                   READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend    1/1     1            1           6m44s
tasktracker-frontend   1/1     1            1           6m39s

$ kubectl scale deployment/tasktracker-backend -n dso202-dev --replicas=3
deployment.apps/tasktracker-backend scaled

$ kubectl get deployment/tasktracker-backend -n dso202-dev -w   # started before the scale; timestamps added
18:47:41  NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
18:47:41  tasktracker-backend   1/1     1            1           6m44s
18:47:44  tasktracker-backend   1/3     1            1           6m47s
18:47:44  tasktracker-backend   1/3     1            1           6m47s
18:47:44  tasktracker-backend   1/3     1            1           6m47s
18:47:44  tasktracker-backend   1/3     3            1           6m47s
18:47:44  tasktracker-backend   1/1     3            1           6m47s
18:47:44  tasktracker-backend   1/1     3            1           6m47s
18:47:44  tasktracker-backend   1/1     3            1           6m47s
18:47:44  tasktracker-backend   1/1     1            1           6m47s
18:48:14  tasktracker-backend   1/1     1            1           7m17s
18:48:14  tasktracker-backend   1/1     1            1           7m17s

$ kubectl get deployment/tasktracker-backend -n dso202-dev
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   1/1     1            1           7m45s

$ kubectl get events -n dso202-dev --field-selector involvedObject.name=tasktracker-backend --sort-by=.lastTimestamp | tail -4
LAST SEEN   TYPE     REASON              OBJECT                           MESSAGE
7m45s       Normal   ScalingReplicaSet   deployment/tasktracker-backend   Scaled up replica set tasktracker-backend-6fb5447795 from 0 to 1
58s         Normal   ScalingReplicaSet   deployment/tasktracker-backend   Scaled up replica set tasktracker-backend-6fb5447795 from 1 to 3
58s         Normal   ScalingReplicaSet   deployment/tasktracker-backend   Scaled down replica set tasktracker-backend-6fb5447795 from 3 to 1
```

**Result:** prediction held. The Deployment went to 3 desired replicas at 18:47:44 and back to 1 in
the same second; the events show `Scaled up ... from 1 to 3` followed by `Scaled down ... from 3 to 1`.
Explained by `syncPolicy.automated.selfHeal: true` in `tasktracker-dev` (principle 4, continuously
reconciled).

**Screenshot:** the drill repeated on 30 November at 05:07:23 and seen in the Argo CD UI (backend
Deployment → Events). `spec.replicas` went back to 1 at 05:07:28, about 5 seconds later.

![dev drift reverted by self-heal](screenshots/task8-drill1-selfheal.png)

### Drill 2 — drift in staging is reported, not reverted

**Prediction:** staging has no `automated` block, so the 3 replicas stay; Argo CD still compares
and reports `tasktracker-staging` OutOfSync with a `replicas` diff, and nothing changes until a
person syncs.
```text
$ kubectl scale deployment/tasktracker-backend -n dso202-staging --replicas=3
deployment.apps/tasktracker-backend scaled

$ kubectl get deployment/tasktracker-backend -n dso202-staging
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   3/3     3            3           4m57s

$ argocd app get tasktracker-staging --refresh | sed -n "/Sync Status/,/Health Status/p;/Deployment/p"
Sync Status:        OutOfSync from v1.0.0 (5f9760f)
Health Status:      Healthy
apps   Deployment      dso202-staging  tasktracker-backend          OutOfSync  Healthy            deployment.apps/tasktracker-backend created
apps   Deployment      dso202-staging  tasktracker-frontend         Synced     Healthy            deployment.apps/tasktracker-frontend created

$ argocd app diff tasktracker-staging

===== apps/Deployment dso202-staging/tasktracker-backend ======
175c175
<   replicas: 3
---
>   replicas: 1

$ kubectl get deployment/tasktracker-backend -n dso202-staging   # 75 s later: still 3, nothing reverted it
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   3/3     3            3           5m43s

$ argocd app sync tasktracker-staging --timeout 300 | sed -n "/Phase/p;/Message/p;/Deployment/p"
2026-11-29T18:50:12+06:00   apps  Deployment      dso202-staging   tasktracker-backend         OutOfSync  Healthy              
2026-11-29T18:50:12+06:00   apps  Deployment      dso202-staging  tasktracker-frontend           Synced   Healthy              
2026-11-29T18:50:15+06:00   apps  Deployment  dso202-staging   tasktracker-backend    Synced  Healthy              
2026-11-29T18:50:17+06:00   apps  Deployment   dso202-staging   tasktracker-backend          Synced  Healthy              deployment.apps/tasktracker-backend configured
2026-11-29T18:50:19+06:00   apps  Deployment  dso202-staging  tasktracker-frontend           Synced  Healthy              deployment.apps/tasktracker-frontend unchanged
Phase:              Succeeded
Message:            successfully synced (no more tasks)
apps   Deployment      dso202-staging  tasktracker-backend          Synced     Healthy            deployment.apps/tasktracker-backend configured
apps   Deployment      dso202-staging  tasktracker-frontend         Synced     Healthy            deployment.apps/tasktracker-frontend unchanged

$ kubectl get deployment/tasktracker-backend -n dso202-staging
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   1/1     1            1           6m2s

$ kubectl get application tasktracker-staging -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
tasktracker-staging   Synced        Healthy
```

**Result:** prediction held. 75 seconds after the change staging still ran 3 replicas, the
Application was OutOfSync and `argocd app diff` showed `replicas: 3` vs `1`; the manual sync restored
1 replica. Explained by the manual sync policy of `tasktracker-staging`: comparison is continuous,
application is gated by a person.

**Screenshot:** the drill repeated on 30 November and seen in the UI (`tasktracker-staging` → App
Diff, Compact diff). Live state on the left (`replicas: 3`), desired state from Git on the right
(`replicas: 1`). Staging stayed OutOfSync until the manual sync.

![staging drift shown as a diff](screenshots/task8-drill2-diff.png)

### Drill 3 — removing a file prunes the object

**Prediction:** `platform-dev` has `prune: true`, so after the file is deleted from Git the
`prune-drill` ConfigMap disappears from `dso202-dev` within about a minute of the push. (Deleting
`platform/dev/namespace.yaml` would *not* delete the namespace, because it carries
`argocd.argoproj.io/sync-options: Prune=false`; Argo CD would report it as requiring pruning but
skip it. Not tested, as instructed.)
```text
$ git add platform/dev/prune-drill.yaml && git commit -q -m "Task 8 drill 3: add prune-drill ConfigMap (Listing 16)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git push -q && git log --oneline -1
7550b41 Task 8 drill 3: add prune-drill ConfigMap (Listing 16)

$ kubectl get configmap prune-drill -n dso202-dev
NAME          DATA   AGE
prune-drill   1      6s

$ git rm -q platform/dev/prune-drill.yaml && git commit -q -m "Task 8 drill 3: remove prune-drill ConfigMap from Git

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git push -q && git log --oneline -1 && date +%T
1fb7b08 Task 8 drill 3: remove prune-drill ConfigMap from Git
18:52:45

$ date +%T; kubectl get configmap prune-drill -n dso202-dev
18:54:47
Error from server (NotFound): configmaps "prune-drill" not found

$ argocd app get platform-dev | sed -n "/Sync Status/,/Health Status/p"
Sync Status:        Synced to main (1fb7b08)
Health Status:      Healthy

$ kubectl get namespace dso202-dev -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/sync-options}'
Prune=false
```

**Result:** prediction held. The ConfigMap was created after the add commit and was gone after the
`git rm` commit; `platform-dev` is Synced to the removal commit `1fb7b08`. Explained by
`syncPolicy.automated.prune: true` (principles 1 and 4: Git is the complete description, and what is
not in Git is removed).

### Drill 4 — the project rejects a resource it does not permit

**Prediction:** `ResourceQuota` is not in the `dso202` whitelist, so the sync of `tasktracker-dev`
fails with "resource :ResourceQuota is not permitted in project dso202" and nothing is created;
staging is unaffected because it reads tag `v1.0.0`, which does not contain the file, and it has
no automated sync.
```text
$ git add charts/tasktracker/templates/drill-quota.yaml && git commit -q -m "Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" && git push -q && git log --oneline -1
f80fa04 Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)

$ argocd app get tasktracker-dev
Name:               argocd/tasktracker-dev
Project:            dso202
Server:             https://kubernetes.default.svc
Namespace:          dso202-dev
URL:                https://localhost:8080/applications/tasktracker-dev
Source:
- Repo:             https://github.com/Wangpos/dso202-gitops.git
  Target:           main
  Path:             charts/tasktracker
  Helm Values:      ../../environments/dev/values.yaml
SyncWindow:         Sync Allowed
Sync Policy:        Automated (Prune)
Sync Status:        OutOfSync from main (f80fa04)
Health Status:      Healthy

GROUP  KIND            NAMESPACE   NAME                         STATUS   HEALTH   HOOK  MESSAGE
       ResourceQuota   dso202-dev  drill-quota                  Unknown  Missing        resource :ResourceQuota is not permitted in project dso202
       ConfigMap       dso202-dev  tasktracker-backend-config   Synced                  
       ConfigMap       dso202-dev  tasktracker-db-config        Synced                  
       ConfigMap       dso202-dev  tasktracker-frontend-config  Synced                  
       ConfigMap       dso202-dev  tasktracker-frontend-nginx   Synced                  
       Service         dso202-dev  tasktracker-backend          Synced   Healthy        
       Service         dso202-dev  tasktracker-db               Synced   Healthy        
       Service         dso202-dev  tasktracker-frontend         Synced   Healthy        
       ServiceAccount  dso202-dev  tasktracker-backend          Synced                  
       ServiceAccount  dso202-dev  tasktracker-db               Synced                  
       ServiceAccount  dso202-dev  tasktracker-frontend         Synced                  
apps   Deployment      dso202-dev  tasktracker-backend          Synced   Healthy        
apps   Deployment      dso202-dev  tasktracker-frontend         Synced   Healthy        
apps   StatefulSet     dso202-dev  tasktracker-db               Synced   Healthy        
batch  Job             dso202-dev  tasktracker-smoke-test                Healthy        

$ kubectl get application tasktracker-dev -n argocd -o jsonpath='{range .status.conditions[*]}{.type}: {.message}{"
"}{end}{.status.operationState.phase}: {.status.operationState.message}{"
"}'
Running: one or more synchronization tasks are not valid: resource :ResourceQuota is not permitted in project dso202. Retrying attempt #1 at 12:55PM.

$ kubectl get resourcequota -n dso202-dev
NAME                REQUEST                                                                                                          LIMIT                                          AGE
tasktracker-quota   count/services: 3/5, persistentvolumeclaims: 1/4, pods: 3/10, requests.cpu: 400m/2, requests.memory: 448Mi/2Gi   limits.cpu: 950m/4, limits.memory: 896Mi/4Gi   16m

$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       OutOfSync     Healthy
tasktracker-staging   Synced        Healthy

$ argocd app get tasktracker-staging | sed -n "/Target/p;/Sync Status/,/Health Status/p"
  Target:           v1.0.0
Sync Status:        Synced to v1.0.0 (5f9760f)
Health Status:      Healthy

$ git revert --no-edit f80fa04 && git push -q && git log --oneline -2
[main 4086150] Revert "Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)"
 Date: Sun Nov 29 18:55:21 2026 +0600
 1 file changed, 15 deletions(-)
 delete mode 100644 charts/tasktracker/templates/drill-quota.yaml
4086150 Revert "Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)"
f80fa04 Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)

$ argocd app get tasktracker-dev | sed -n "/Sync Status/,/Health Status/p"
Sync Status:        Synced to main (4086150)
Health Status:      Healthy

$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy

$ kubectl get application tasktracker-dev -n argocd -o jsonpath='sync={.status.sync.status} revision={.status.sync.revision} health={.status.health.status}  last-operation={.status.operationState.phase} for {.status.operationState.syncResult.revision}{"
"}'
sync=Synced revision=4086150e8f795fce0215b0b3a6263048ea950f5a health=Healthy  last-operation=Failed for f80fa04733840fad93553c55c6c58cfc318a54cf
```

**Result:** prediction held. The exact message was
`resource :ResourceQuota is not permitted in project dso202`; no `drill-quota` object was created
(only the platform's `tasktracker-quota` exists) and the running workloads stayed Healthy
(OutOfSync but Healthy). Staging stayed `Synced to v1.0.0`. After `git revert` the Application
returned to Synced/Healthy on `4086150`; the last *operation* is the rejected sync of `f80fa04`, which
exhausted its 5 retries. Explained by `namespaceResourceWhitelist` in `argocd/projects/dso202.yaml`
(least privilege: the workload project cannot loosen its own limits).

---

## Task 9

### Step 1 — fresh key backup, HEAD and state before the rebuild
```text
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ../dso202-keys/sealing-key.backup.yaml && chmod 600 ../dso202-keys/sealing-key.backup.yaml && ls -l ../dso202-keys/sealing-key.backup.yaml
-rw-------@ 1 tsheringwangpodorji  staff  7087 Nov 29 19:04 ../dso202-keys/sealing-key.backup.yaml

$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o name
secret/sealed-secrets-keyvnqvq

$ git rev-parse HEAD
9b9cecf498f8e1c77848a99800dd279464cd0f81

$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy

$ argocd app get tasktracker-staging | grep -E 'Target|Sync Status'
  Target:           v1.0.0
Sync Status:        Synced to v1.0.0 (5f9760f)
```

### Step 2 — delete and recreate the cluster (start time)

The images were copied into the new nodes with `kind load` (see the note at the top); this creates
no Kubernetes objects.
```text
$ date
Sun Nov 29 19:04:52 +06 2026

$ kind delete cluster --name dso202-gitops
Deleting cluster "dso202-gitops" ...
Deleted nodes: ["dso202-gitops-control-plane" "dso202-gitops-worker2" "dso202-gitops-worker"]

$ kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml 2>&1 | grep -E "Creating|✓|Set kubectl"
Creating cluster "dso202-gitops" ...
 ✓ Ensuring node image (kindest/node:v1.36.1) 🖼
 ✓ Preparing nodes 📦 📦 📦 
 ✓ Writing configuration 📜
 ✓ Starting control-plane 🕹️
 ✓ Installing CNI 🔌
 ✓ Installing StorageClass 💾
 ✓ Joining worker nodes 🚜
Set kubectl context to "kind-dso202-gitops"

$ kind load docker-image quay.io/argoproj/argocd:v3.5.6 ghcr.io/dexidp/dex:v2.45.1 public.ecr.aws/docker/library/redis:8.2.3-alpine docker.io/bitnami/sealed-secrets-controller:0.40.0 busybox:1.37 sarojsanyasi/dso202-frontend:1.0 sarojsanyasi/dso202-backend:1.0 sarojsanyasi/dso202-db:1.0 --name dso202-gitops 2>&1 | grep -c loading
24
```

### Step 3 — restore the sealing key before the controller exists
```text
$ kubectl create namespace sealed-secrets
namespace/sealed-secrets created

$ kubectl apply -f ../dso202-keys/sealing-key.backup.yaml
secret/sealed-secrets-keyvnqvq created
```

### Step 4 — the two bootstrap steps (nothing else applied by hand)
```text
$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts | tail -3
networkpolicy.networking.k8s.io/argocd-redis-network-policy serverside-applied
networkpolicy.networking.k8s.io/argocd-repo-server-network-policy serverside-applied
networkpolicy.networking.k8s.io/argocd-server-network-policy serverside-applied

$ kubectl wait --for=condition=Available deployment --all -n argocd --timeout=300s
deployment.apps/argocd-applicationset-controller condition met
deployment.apps/argocd-dex-server condition met
deployment.apps/argocd-notifications-controller condition met
deployment.apps/argocd-redis condition met
deployment.apps/argocd-repo-server condition met
deployment.apps/argocd-server condition met

$ kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=300s
partitioned roll out complete: 1 new pods have been updated...

$ kubectl apply -f bootstrap/root 2>&1 | grep -v Warning
appproject.argoproj.io/platform created
application.argoproj.io/root created
```

### Step 5 — Applications become Healthy in wave order

Order: `sealed-secrets` (wave −2, 19:07:43) → `platform-dev`, `platform-staging` (wave −1, 19:07:44;
Healthy means the restored key decrypted both SealedSecrets) → `root` → `tasktracker-dev` (wave 0,
19:08:02). `tasktracker-staging` stays OutOfSync/Missing until the manual sync in step 6.
```text
$ kubectl get applications -n argocd -w   # timestamps added; first time each Application reported Synced + Healthy
19:07:43  sealed-secrets   Synced        Healthy
19:07:44  platform-staging   Synced        Healthy
19:07:44  platform-dev       Synced        Healthy
19:07:45  root                  Synced        Healthy
19:08:02  tasktracker-dev       Synced        Healthy
```

### Step 6 — sign in again and synchronise staging
```text
$ argocd admin initial-password -n argocd | sed "1s/.*/<new initial password redacted>/"
<new initial password redacted>

 This password must be only used for first time login. We strongly recommend you update the password using `argocd account update-password`.

$ argocd login localhost:8080 --username admin --insecure
'admin:login' logged in successfully
Context 'localhost:8080' updated

$ argocd app sync tasktracker-staging --timeout 300 | sed -n "/Phase/p;/Message/p;/Job/p"
2026-11-29T19:08:52+06:00  batch         Job  dso202-staging  tasktracker-smoke-test   Running   Synced    PostSync  job.batch/tasktracker-smoke-test created
2026-11-29T19:08:55+06:00  batch         Job  dso202-staging  tasktracker-smoke-test  Succeeded   Synced    PostSync  Reached expected number of succeeded pods
Phase:              Succeeded
Message:            successfully synced (no more tasks)
batch  Job             dso202-staging  tasktracker-smoke-test       Succeeded  Synced   PostSync  Reached expected number of succeeded pods

$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy
```

### Step 7 — both environments verified
```text
$ curl -s -o /dev/null -w 'dev frontend http://localhost:30080/ -> HTTP %{http_code}
' http://localhost:30080/
dev frontend http://localhost:30080/ -> HTTP 200

$ curl -s -X POST -H 'Content-Type: application/json' -d '{"title":"Created after rebuild (dev)","description":"Task 9","status":"pending"}' http://localhost:30080/api/tasks
{"id":4,"title":"Created after rebuild (dev)","description":"Task 9","status":"pending","created_at":"2026-11-29T13:09:13.891Z"}
$ curl -s -o /dev/null -w 'staging frontend http://localhost:8081/ (port-forward) -> HTTP %{http_code}
' http://localhost:8081/
staging frontend http://localhost:8081/ (port-forward) -> HTTP 200

$ curl -s -X POST -H 'Content-Type: application/json' -d '{"title":"Created after rebuild (staging)","description":"Task 9","status":"pending"}' http://localhost:8081/api/tasks
{"id":4,"title":"Created after rebuild (staging)","description":"Task 9","status":"pending","created_at":"2026-11-29T13:09:13.941Z"}
$ kubectl get job -A -l app.kubernetes.io/component=smoke-test
NAMESPACE        NAME                     STATUS     COMPLETIONS   DURATION   AGE
dso202-dev       tasktracker-smoke-test   Complete   1/1           3s         70s
dso202-staging   tasktracker-smoke-test   Complete   1/1           3s         21s

$ kubectl logs job/tasktracker-smoke-test -n dso202-dev | cut -c1-120
[{"id":1,"title":"Set up kind cluster","description":"Bring up the local cluster from Practical 1","status":"done","crea

$ kubectl logs job/tasktracker-smoke-test -n dso202-staging | cut -c1-120
[{"id":1,"title":"Set up kind cluster","description":"Bring up the local cluster from Practical 1","status":"done","crea

$ argocd app get tasktracker-staging | grep -E 'Target|Sync Status|Health Status'
  Target:           v1.0.0
Sync Status:        Synced to v1.0.0 (5f9760f)
Health Status:      Healthy

$ date
Sun Nov 29 19:09:14 +06 2026

Elapsed: kind create cluster (started 19:04:52, cluster ready 19:05:19) -> working dev frontend at 19:08:02-19:08:11; root applied -> dev Healthy in 40 s
```

**Elapsed time:** `kind delete`/`kind create cluster` started at 19:04:52; the dev frontend answered
HTTP 200 and `tasktracker-dev` was Healthy at 19:08:02, so **about 3 min 10 s** from start to a
working dev frontend (40 s from `kubectl apply -f bootstrap/root`). Staging was synchronised and
verified at 19:09:14.

### Step 8 — fresh key backup from the rebuilt cluster

The restored key was adopted by the controller (same name `sealed-secrets-keyvnqvq`, no new key
generated). The backup is larger than before because `kubectl apply` added a
`last-applied-configuration` annotation, which itself contains the key: the file is protected
in the same way (`chmod 600`, outside the repository).
```text
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o name
secret/sealed-secrets-keyvnqvq

$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ../dso202-keys/sealing-key.backup.yaml && chmod 600 ../dso202-keys/sealing-key.backup.yaml && ls -l ../dso202-keys/
total 64
-rw-------@ 1 tsheringwangpodorji  staff     17 Nov 29 19:08 argocd-admin-initial-password.txt
-rw-------@ 1 tsheringwangpodorji  staff     17 Nov 29 18:44 argocd-reviewer-password.txt
-rw-------@ 1 tsheringwangpodorji  staff    120 Nov 29 18:10 credentials-dev.env
-rw-------@ 1 tsheringwangpodorji  staff    120 Nov 29 18:10 credentials-staging.env
-rw-------@ 1 tsheringwangpodorji  staff  14199 Nov 29 19:09 sealing-key.backup.yaml

$ date
Sun Nov 29 19:09:22 +06 2026

$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o custom-columns=NAME:.metadata.name,CREATED:.metadata.creationTimestamp
NAME                      CREATED
sealed-secrets-keyvnqvq   2026-11-29T13:06:35Z
```

Answer Q6: README.md, section 7.

---

## Commit history
```text
$ git log --oneline --graph --decorate
* 9b9cecf (HEAD -> main, origin/main, origin/HEAD) Docs: README with versions, rebuild sequence, cleanup, credential handling and Q1-Q6
* 4086150 Revert "Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)"
* f80fa04 Task 8 drill 4: add a ResourceQuota to the workload chart (Listing 17)
* 1fb7b08 Task 8 drill 3: remove prune-drill ConfigMap from Git
* 7550b41 Task 8 drill 3: add prune-drill ConfigMap (Listing 16)
* 7695903 Task 6: permit ReplicaSet and Pod in dso202 so Pods appear in the tree
* 51a215c Task 6: grant the reviewer account read access to logs in project dso202
* 671dd8e Task 5: tasktracker-dev (main, automated) and tasktracker-staging (v1.0.0, manual) Applications
* 5f9760f (tag: v1.0.0) Task 5: PostSync smoke-test hook in the chart (Listing 13)
* ecf654e Task 4: platform layer for dev and staging with sealed credentials
* 18e75c5 Task 4: install the Sealed Secrets controller (chart 2.20.0) through Git
* 585d5ca Task 3: platform and dso202 AppProjects and the root Application (app of apps)
* b7030ba Task 2: pinned declarative Argo CD v3.5.6 install with Kustomize patches
* d8b5d49 Task 1: Task Tracker chart, environment values, kind config and Assignment 2 platform objects
* c6551b2 Add .gitignore before any other file (Listing 1)
```

---

## Repository move (30 November 2026)

The submitted repository is `https://github.com/Wangpos/DSO202_Assignment_4.git`. The history
built in `Wangpos/dso202-gitops` was pushed there unchanged (all commits and the `v1.0.0` tag),
and commit `cbce23d` changed every Application `repoURL` and both projects' `sourceRepos`.
The two hand-applied bootstrap objects were re-applied once:

```text
$ git remote set-url origin https://github.com/Wangpos/DSO202_Assignment_4.git
$ git push --force origin main && git push origin v1.0.0
$ kubectl apply -f bootstrap/root/platform-project.yaml -f bootstrap/root/root-app.yaml
appproject.argoproj.io/platform configured
application.argoproj.io/root configured
```

The root Application then re-applied the `dso202` project (wave -3) and the five child
Applications from the new repository. Nothing in the rendered workloads changed, so no Pod was
replaced (same names, 0 restarts) and staging stayed Synced on `v1.0.0` without a manual sync:

```text
$ kubectl get appproject dso202 platform -n argocd -o custom-columns=NAME:.metadata.name,SOURCE_REPOS:.spec.sourceRepos
NAME       SOURCE_REPOS
dso202     [https://github.com/Wangpos/DSO202_Assignment_4.git]
platform   [https://github.com/Wangpos/DSO202_Assignment_4.git https://bitnami.github.io/sealed-secrets]

$ kubectl get applications -n argocd -o custom-columns=NAME:.metadata.name,REPO:.spec.source.repoURL,TARGET:.spec.source.targetRevision,SYNC:.status.sync.status,HEALTH:.status.health.status
NAME                  REPO                                                 TARGET   SYNC     HEALTH
platform-dev          https://github.com/Wangpos/DSO202_Assignment_4.git   main     Synced   Healthy
platform-staging      https://github.com/Wangpos/DSO202_Assignment_4.git   main     Synced   Healthy
root                  https://github.com/Wangpos/DSO202_Assignment_4.git   main     Synced   Healthy
sealed-secrets        https://bitnami.github.io/sealed-secrets             2.20.0   Synced   Healthy
tasktracker-dev       https://github.com/Wangpos/DSO202_Assignment_4.git   main     Synced   Healthy
tasktracker-staging   https://github.com/Wangpos/DSO202_Assignment_4.git   v1.0.0   Synced   Healthy

$ kubectl get pods -n dso202-dev; kubectl get pods -n dso202-staging
NAME                                    READY   STATUS      RESTARTS   AGE
tasktracker-backend-6fb5447795-rzr5h    1/1     Running     0          9h
tasktracker-db-0                        1/1     Running     0          9h
tasktracker-frontend-59c8d8bc8b-pq655   1/1     Running     0          9h
tasktracker-smoke-test-8pv9z            0/1     Completed   0          9h
NAME                                    READY   STATUS      RESTARTS   AGE
tasktracker-backend-6fb5447795-bm4vz    1/1     Running     0          9h
tasktracker-db-0                        1/1     Running     0          9h
tasktracker-frontend-59c8d8bc8b-kgssl   1/1     Running     0          9h
tasktracker-smoke-test-t9pkn            0/1     Completed   0          9h

$ curl -s -o /dev/null -w "%{http_code}\n" http://localhost:30080/api/tasks
200
```

**Screenshot:** the tags page of the submitted repository. `v1.0.0` points to commit `5f9760f`,
the same revision Argo CD reports for `tasktracker-staging` ("Synced to v1.0.0 (5f9760f)").

![v1.0.0 tag in DSO202_Assignment_4](screenshots/repo-tags.png)
