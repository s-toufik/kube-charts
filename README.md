# kube-charts

The base chart of every homelab app. An app repository keeps only a small `devops/helm/values.yml`. Its release workflow builds the app's own chart from the `app` chart and that file, then publishes it to GHCR. homelab-infra deploys it.

## Using kube-charts

### How an app chart is made

```text
 kube-charts                       app repository                         GHCR
 ───────────                       ──────────────                         ────
 charts/app ──make publish──► oci://ghcr.io/<owner>/charts/app:<A.B.C>
                                         │
                                         │ helm pull app <A.B.C>
                                         ▼
                              devops/helm/values.yml ──merged over──► chart <app>:<X.Y.Z>
                              tag vX.Y.Z (release workflow)            image <app>:<X.Y.Z>
                                                                              │
                                                                              ▼
                                  homelab-infra's promote workflow deploys <X.Y.Z> (make deploy: snapshots, rollbacks)
```

- The app's release workflow (`ci-workflows/release.yml`, input `app-chart-version`) pulls the `app` chart at that version. It renames the chart after the app, merges the app's `values.yml` over the defaults (maps merge, lists are replaced), sets the image and the version, then lints, packages, pushes and signs the chart.
- homelab-infra adds `global` at deploy time: the site, the cluster name and the app's entry in its apps registry.

### Use the app chart in an app

1. Write `devops/helm/values.yml` with only the keys the app needs ([app chart keys](charts/app/README.md)).
2. In the app's CI, call the release workflow with `app-chart-version: <A.B.C>`.
3. Declare the app in homelab-infra's apps registry. Its next release tag deploys it; `make deploy` in homelab-infra deploys a snapshot or rolls back.

### Commands

| Command | Raw command | Does |
|---|---|---|
| `make check` | `helm lint --strict charts/<chart> -f charts/<chart>/ci/<values>.yaml` and `helm template example charts/<chart> -f … \| kubeconform -strict …` | lints every chart with each test values file, renders it and validates the manifests |
| `make publish` | `helm package charts/<chart>` and `helm push <chart>-<version>.tgz oci://ghcr.io/<owner>/charts` | pushes every chart version the registry does not have yet |

CI runs `make check` on every push and pull request to develop and main. It publishes from main.

## Working on kube-charts

### Layout

```text
charts/
  app/
    Chart.yaml          version of the base chart
    values.yaml         the contract: every key, with its default
    values.schema.json  checks every key
    templates/          Deployment, Service, NetworkPolicy, ServiceMonitor, volumes, migrations, cron jobs
    ci/                 test values rendered by make check
.github/workflows/charts.yml
Makefile
```

### Change the app chart

1. Change the templates, `values.yaml` and `values.schema.json` together.
2. Cover the change in `ci/full-values.yaml`, or in a new `ci/<case>-values.yaml`.
3. Bump `version` in `Chart.yaml`: a published version is never overwritten.
4. Run `make check`.
5. Merge to develop, then to main: CI publishes the new version.
6. Raise `app-chart-version` in each app's CI, and release the apps.
