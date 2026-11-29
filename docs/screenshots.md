<!--
=============================================================================
File        : docs/screenshots.md
Assignment  : DSO202 Assignment 4
Descriptor  : Unit IV 4.1-4.4 (evidence)
Purpose     : Checklist of the screenshots to take, how to get the system into
              the right state for each one, what must be visible, the file name
              to save it as (in docs/screenshots/), and where it is referenced
              in docs/evidence.md and the report.
=============================================================================
-->

# Screenshot checklist

Save every image in **`docs/screenshots/`** with the exact file name given, so the links in
`docs/evidence.md` and the report work without changes. Tick each box when the file is saved.

- **Required** = the brief asks for it explicitly (marks depend on it).
- **Recommended** = not required, but makes the report clearer.

---

## 0. Before you start (one-time setup)

1. Install the pinned CLIs on your own `PATH`: `argocd` **v3.5.6** and `kubeseal` **v0.40.0**
   (release pages listed in README section 2). Check them with:
   ```bash
   argocd version --client && kubeseal --version
   ```
2. Make sure the cluster is running and everything is green:
   ```bash
   kubectl config current-context          # kind-dso202-gitops
   kubectl get applications -n argocd      # all Synced / Healthy
   ```
3. Start the port-forwards, each in its **own terminal**, and leave them running:
   ```bash
   kubectl port-forward svc/argocd-server -n argocd 8080:443                 # Argo CD UI
   kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080 # staging frontend
   ```
4. Sign in to the CLI as admin. The password is in `../dso202-keys/argocd-admin-initial-password.txt`:
   ```bash
   argocd login localhost:8080 --username admin --insecure
   ```
5. **Reset the `reviewer` password.** It was lost when the cluster was rebuilt in Task 9, because
   passwords are not stored in Git:
   ```bash
   argocd account update-password --account reviewer   # 1st prompt: admin password, then the new one
   ```
   Save the new password in `../dso202-keys/argocd-reviewer-password.txt` or in your password manager.

---

## 1. Required screenshots (the brief asks for these)

### ☐ 1.1 Argo CD UI after sign-in (Task 2)
- **File:** `docs/screenshots/task2-argocd-ui.png`
- **How:** open <https://localhost:8080>, accept the certificate warning, sign in as `admin`.
- **Must show:** the Applications page with all 6 Applications (`root`, `sealed-secrets`,
  `platform-dev`, `platform-staging`, `tasktracker-dev`, `tasktracker-staging`), each **Synced**
  and **Healthy**. The `localhost:8080` address bar should be visible.
- **Used in:** `docs/evidence.md` → Task 2.

### ☐ 1.2 Root Application resource tree (Task 3)
- **File:** `docs/screenshots/task3-root-tree.png`
- **How:** in the UI, click the **root** Application and use the tree view (the default).
- **Must show:** `root` on the left, with children: the `dso202` AppProject and the five child
  Applications. Zoom out so the whole tree fits.
- **Used in:** `docs/evidence.md` → Task 3 (proves `dso202` is created by the root).

### ☐ 1.3 `tasktracker-dev` resource tree (Task 5)
- **File:** `docs/screenshots/task5-dev-tree.png`
- **How:** click **tasktracker-dev**.
- **Must show:** the Deployments, StatefulSet, Services, ConfigMaps, ServiceAccounts, the
  ReplicaSets and Pods under them, and the **PostSync** `tasktracker-smoke-test` Job (Succeeded).
  The header must read **Synced** / **Healthy** and the revision on `main`.
- **Used in:** `docs/evidence.md` → Task 5.

### ☐ 1.4 Reviewer session showing Pod logs (Task 6)
- **File:** `docs/screenshots/task6-reviewer-logs.png`
- **How:** open a **private/incognito** window → <https://localhost:8080> → sign in as `reviewer`
  (the password from step 0.5) → open **tasktracker-dev** → click a backend Pod → **Logs** tab.
- **Must show:** the user is `reviewer` (top-left/user menu), only `tasktracker-dev` and
  `tasktracker-staging` are listed on the Applications page, and the Pod log lines
  (`[db] connected`, `[server] listening on :8080`).
- **Used in:** `docs/evidence.md` → Task 6.

### ☐ 1.5 Pull request list (Task 7) — **after the `1.1` images are published**
- **File:** `docs/screenshots/task7-pull-requests.png`
- **How:** <https://github.com/Wangpos/DSO202_Assignment_4/pulls?q=is%3Apr> (show **Closed/Merged**).
- **Must show:** every Task 7 pull request with its number and title (frontend 1.1, promote to
  v1.1.0, backend 1.1, revert, fix-forward, promote to v1.2.0).
- **Note:** the brief also accepts a **text** list instead of a screenshot (`gh pr list --state all`).
- **Used in:** `docs/evidence.md` → Task 7.

---

## 2. Recommended screenshots (useful in the report)

### ☐ 2.1 Reviewer cannot sync (Task 6)
- **File:** `docs/screenshots/task6-reviewer-sync-denied.png`
- **How:** still signed in as `reviewer`, open `tasktracker-dev` → **Sync** → **Synchronize**.
- **Must show:** the "permission denied" error message.

### ☐ 2.2 Dev frontend in the browser (Task 5)
- **File:** `docs/screenshots/task5-dev-frontend.png`
- **How:** open <http://localhost:30080> and create a task, then edit it and delete it.
- **Must show:** the Task Tracker page served on port **30080** with the task list.

### ☐ 2.3 Staging frontend through port-forward (Task 5)
- **File:** `docs/screenshots/task5-staging-frontend.png`
- **How:** open <http://localhost:8081> (needs the staging port-forward from step 0.3).
- **Must show:** the Task Tracker page on port **8081**.

### ☐ 2.4 Staging waiting at the gate (Task 7, Part A step 3) — **after the `1.1` images**
- **File:** `docs/screenshots/task7-staging-outofsync.png`
- **How:** after merging the PR that moves staging to `v1.1.0`, **before** you press Sync.
- **Must show:** `tasktracker-staging` **OutOfSync**, target revision `v1.1.0`, not yet deployed.

### ☐ 2.5 Faulty backend release (Task 7, Part B step 5) — **after the `1.1` images**
- **File:** `docs/screenshots/task7-dev-degraded.png`
- **How:** after the backend `1.1` PR is merged, wait ~2 minutes (progressDeadlineSeconds 120).
- **Must show:** `tasktracker-dev` **Synced** but **Degraded**, the new backend Pod failing and
  the old one still running.

### ☐ 2.6 Dev drift reverted (Task 8, Drill 1)
- **File:** `docs/screenshots/task8-drill1-selfheal.png`
- **How:** open **tasktracker-dev** → backend Deployment → **Events**, right after running
  `kubectl scale deployment/tasktracker-backend -n dso202-dev --replicas=3`.
- **Must show:** the scale up to 3 immediately followed by the scale down to 1.

### ☐ 2.7 Staging drift diff (Task 8, Drill 2)
- **File:** `docs/screenshots/task8-drill2-diff.png`
- **How:** run `kubectl scale deployment/tasktracker-backend -n dso202-staging --replicas=3`,
  open **tasktracker-staging** → **App Diff**. Take the screenshot, then press **Sync** to restore.
- **Must show:** `replicas: 3` (live) vs `replicas: 1` (desired) and the OutOfSync status.

### ☐ 2.8 Project rejects a ResourceQuota (Task 8, Drill 4)
- **Already recorded as text** in `docs/evidence.md`. Repeating it just for a screenshot means
  adding and reverting the drill commit again, so take this one only if you want it.
- **File:** `docs/screenshots/task8-drill4-not-permitted.png`
- **Must show:** `resource :ResourceQuota is not permitted in project dso202`.

### ☐ 2.9 GitHub repository with tags (submission)
- **File:** `docs/screenshots/repo-tags.png`
- **How:** <https://github.com/Wangpos/DSO202_Assignment_4/tags>
- **Must show:** `v1.0.0` (and later `v1.1.0`, `v1.2.0`) and that the repository is **Public**.

---

## 3. Adding them to the evidence and the report

1. Save the files in `docs/screenshots/` using the names above.
2. In `docs/evidence.md`, replace each placeholder line, for example
   `**Screenshot:** _Argo CD UI after sign-in ... — to be added (...)._`
   with an image link:
   ```markdown
   **Screenshot:** Argo CD UI after sign-in as `admin`.

   ![Argo CD UI after sign-in](screenshots/task2-argocd-ui.png)
   ```
   (Paths in `docs/evidence.md` are relative to `docs/`, so use `screenshots/...`.
   From the repository root, for example in `README.md`, use `docs/screenshots/...`.)
3. **Before committing, check that no screenshot shows a secret:** no password field with
   visible text, no `kubectl get secret -o yaml` output, nothing from `../dso202-keys/`.
4. Commit them together:
   ```bash
   git add docs/screenshots docs/evidence.md
   git commit -m "Docs: screenshots for Tasks 2, 3, 5 and 6"
   git push
   ```

## Summary

| # | File | Task | Type | Can be taken now? |
|---|---|---|---|---|
| 1.1 | `task2-argocd-ui.png` | 2 | Required | Yes |
| 1.2 | `task3-root-tree.png` | 3 | Required | Yes |
| 1.3 | `task5-dev-tree.png` | 5 | Required | Yes |
| 1.4 | `task6-reviewer-logs.png` | 6 | Required | Yes (reset reviewer password first) |
| 1.5 | `task7-pull-requests.png` | 7 | Required (or text) | After `1.1` images |
| 2.1 | `task6-reviewer-sync-denied.png` | 6 | Recommended | Yes |
| 2.2 | `task5-dev-frontend.png` | 5 | Recommended | Yes |
| 2.3 | `task5-staging-frontend.png` | 5 | Recommended | Yes |
| 2.4 | `task7-staging-outofsync.png` | 7 | Recommended | After `1.1` images |
| 2.5 | `task7-dev-degraded.png` | 7 | Recommended | After `1.1` images |
| 2.6 | `task8-drill1-selfheal.png` | 8 | Recommended | Yes |
| 2.7 | `task8-drill2-diff.png` | 8 | Recommended | Yes |
| 2.8 | `task8-drill4-not-permitted.png` | 8 | Optional | Only by repeating the drill |
| 2.9 | `repo-tags.png` | Submission | Recommended | Yes (again after Task 7) |
