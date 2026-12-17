---
name: homelab-rbac
description: Plan, implement, or review Kubernetes permissions and Argo CD authorization in Jake's Homelab and application repositories. Use for AppProjects, sync impersonation, runtime grants, permission denials, and ownership transfers.
---

# Homelab RBAC

Start in the active Homelab checkout. Read the relevant sections of `vmetal/docs/argocd-authorization-adr.md` and `vmetal/docs/argocd-runtime-rbac.md`. Check the actual Application or its ApplicationSet template and resolved chart revision. A staged project or account alone proves nothing about the active writer.

## Identify the caller

| Caller | Owner and control |
| --- | --- |
| Human or automation using Argo | Homelab AppProject roles and Argo RBAC govern actions such as get and sync. |
| Argo applying resources | Homelab owns registration, `vmetal/argocd/projects/` and `vmetal/argocd/identities/`. Use one project and one named `argocd-sync` service account per independently deployed Application. |
| Running Pod, controller or release step | The application repository owns native Kubernetes RBAC in its workload chart or manifests. Deliver through the same Application. For Homelab-owned workloads check `vmetal/runtime-rbac/<app>/` and the registered sources. |

For example, a release verifier reading two Applications needs a Role in `argocd` with `get` on `applications.argoproj.io` and the two exact resourceNames. Bind the verifier's existing service account from its own namespace. Leave the sync identity alone unless its deployment authority also needs a change.

## Scope the grant

- Restrict repositories, destinations and resource kinds in the AppProject first. Kind lists apply across its destinations. Use Roles and RoleBindings in each target namespace to enforce different verbs or kinds. A reusable ClusterRole bound by a RoleBinding stays namespace-scoped.
- Scope owned apps by resource, verb and name. A vendor app can use broad namespaced access only in its dedicated namespace after reviewing the trust boundary. Scope cross-namespace and cluster access separately, including for vendor controllers.
- Prefer named server-side apply where supported. Kubernetes RBAC cannot constrain top-level create by resourceNames. Verify actual sync, pruning and hooks. Argo skips tracking annotations on CRDs. Check exact CRD names and ownership before handing off or pruning.
- Keep deployment authority, impersonation grants and platform protections outside the workload's sources. Use native YAML. Avoid new Nix grant generators, separate privileged RBAC apps and admission policies for ordinary authorization.
- For a documented delegation gap, inspect `vmetal/argocd/exceptions/runtime/`. Check the complete rendered rules, binding subjects and roleRefs before changing a pin. Never grant broad bind, escalate or impersonate to clear a sync failure. Preserve existing controls until the replacement works.

## Verify the change

From Homelab, regenerate with `rtk nix run ./vmetal#generate-argocd-apps` when registration or generated inputs change. Review the rendered diff including other sources and generated children. Run focused tests under `vmetal/ci/appprojects/` and the owning repo's checks. Use `rtk python3 -B vmetal/ci/appprojects/check.py --help` for inventory, chart and live comparison options.

When live inspection is authorized, confirm context and check the feature flag, the Application's actual project and its destination mapping.

```sh
rtk kubectl config current-context
rtk kubectl -n argocd get cm argocd-cm -o json | rtk jq '.data["application.sync.impersonation.enabled"]'
rtk kubectl -n argocd get application "$app" -o json | rtk jq '.spec | {project,destination}'
rtk kubectl -n argocd get appproject "$project" -o json | rtk jq '.spec.destinationServiceAccounts'
```

Check effective access for the exact caller with authorization reviews including service-account groups. Prove the intended action succeeds and an adjacent name, wrong namespace and authority change fail. Confirm the API audit identity and real reconciliation when deploying. Distinguish isolated tests, staged grants and verified live use in the report.

The impersonation switch is global. During migration coordinate with the platform owner, verify all active and generated apps, and preserve independent rollback. For ownership transfers pause competing writers and pruning, record UIDs, verify adoption and only then retire the old grants. Keep application repos from editing their own ceilings.
