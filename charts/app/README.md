# app

The base chart of a homelab app. It runs one container image as a Deployment, wired to what the app declares in homelab-infra's apps registry: its database, Kafka user, Keycloak client, secrets, route and role.

## Using app

### What the platform gives every app

| Comes from | Becomes |
|---|---|
| always | `OTEL_SERVICE_NAME`, `OTEL_EXPORTER_OTLP_ENDPOINT` (the Alloy receiver, gRPC), `OTEL_RESOURCE_ATTRIBUTES`; `OIDC_ISSUER`, `OIDC_JWKS_URL`, `OIDC_TOKEN_URL`, `OIDC_AUDIENCE` (`homelab-api`) |
| `global.site.tailnet`, required | the tailnet name in `OIDC_ISSUER` |
| `global.cluster`, required | `deployment.environment.name` in `OTEL_RESOURCE_ATTRIBUTES` |
| `global.app.role` | `APP_REQUIRED_ROLE` |
| `global.app.path` | `APP_ROOT_PATH` |
| `global.app.database` | every key of the Secret `<app>-postgres` as variables |
| `global.app.kafka` | every key of the Secret `<app>-kafka` as variables |
| `global.app.client` | every key of the Secret `<app>-oidc` as variables |
| `global.app.secrets` | every key of `<app>-secrets`, or of `<name>-secrets` when it names a shared set |

### Keys

| Key | Does | Default |
|---|---|---|
| `image.repository`, `image.tag`, `image.pullPolicy` | the image; an empty tag means the chart's `appVersion`, set by the release workflow | `IfNotPresent` |
| `replicas`, `command`, `args` | the main container | `1` |
| `port` | the container port, named `http`, behind the Service on port 80 | `8000` |
| `user` | the user, group and file-system group the pod runs as | `1000` |
| `env` | plain variables, rendered with `tpl`; never secrets | |
| `secretEnv.<NAME>` | a variable from another Secret: `secret`, `key` | |
| `probes.startup`, `probes.readiness`, `probes.liveness` | raw probes; the defaults call `/actuator/health`, `/readiness` and `/liveness` on `http` | |
| `resources` | requests and limits, also used by migrations, cron jobs and sidecars unless they set their own | 50m CPU, 128Mi, limit 512Mi |
| `writablePaths` | paths backed by an empty directory, because the root file system is read-only | `/tmp` |
| `persistence.<name>` | a volume that survives restarts: `mountPath`, `size` | |
| `sidecars.<name>` | another container of the same image: `command`, `args`, `env`, `readinessProbe`, `resources`, `writablePaths` | |
| `migrations.command` | a Job that runs before every sync (Argo CD `PreSync`) | |
| `cronJobs.<name>` | a scheduled Job: `schedule`, `command`, `args`, `env`, `resources`, `activeDeadlineSeconds` | |
| `metrics.path`, `metrics.interval` | a ServiceMonitor on `http` | `30s` |
| `ingressFrom` | the namespaces allowed to call the app | `tailscale`, `apps`, `monitoring` |

### Example

```yaml
port: 8003
env:
  LOG_LEVEL: INFO
migrations:
  command:
    - orders-api-migrate
cronJobs:
  refresh:
    schedule: "0 4 * * 1"
    command:
      - orders-api-refresh
```

## Working on app

### What the chart guarantees

- Every object is named after the release. Other pods reach the app at `http://<app>.apps.svc`.
- Pods run as non-root with the RuntimeDefault seccomp profile, a read-only root file system, no privilege escalation, every capability dropped and no service account token.
- A NetworkPolicy admits only the namespaces in `ingressFrom`.
- Volumes keep their data when the Application goes (`Delete=false`).
- Migrations run before the new version starts. If they fail, the sync stops and the old version keeps running.
- Reloader restarts the pod when a Secret it reads changes.

### Test values

| File | Covers |
|---|---|
| `ci/minimal-values.yaml` | an app with only an image |
| `ci/full-values.yaml` | every key at once |
