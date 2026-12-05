# app

The generic chart for any container image. An app's `devops/helm/values.yml` sets only the keys it needs; the server adds `global` and its own overrides at deploy time. [`values.schema.json`](values.schema.json) checks every key.

## Using app

### Values

| Key | What it does | Example |
|---|---|---|
| `global.domain`, `global.hostIP`, `global.timezone` | Set by the server for every release: the gateway's name, the Tailscale address that published ports listen on, the time zone. Other values can use them. | `"https://{{ .Values.global.domain }}"` |
| `image.repository`, `image.tag`, `image.pullPolicy` | The main image. An empty tag means the chart's `appVersion`, which is the version CI published with the chart. | `repository: toufik142/myapi` |
| `kind` | `Deployment`; `StatefulSet` for a database-like service with one volume per pod; `None` for a release that only runs jobs (database migrations). | `kind: StatefulSet` |
| `replicas`, `command`, `args` | The main container's replicas, entrypoint and arguments. | `args: [--port, "8000"]` |
| `env` | Plain environment variables, rendered with `tpl`. Never secrets. | `LOG_LEVEL: INFO` |
| `secretEnv` | Variables read from Secrets created on the server. | `LLM_API_KEY: { secret: agent-runtime, key: llm-api-key }` |
| `ports` | Container ports; the Service exposes them all inside the cluster. `hostPort` publishes one on the Tailscale address only. | `- { name: http, port: 8000, hostPort: 8000 }` |
| `service.enabled` | Creates the Service. | `enabled: false` |
| `probes` | Raw Kubernetes `readiness`, `liveness` and `startup` probes for the main container. | `readiness: { httpGet: { path: /actuator/health/readiness, port: http } }` |
| `resources` | Requests and limits of the main container. | `{ requests: { cpu: 100m, memory: 128Mi }, limits: { memory: 512Mi } }` |
| `persistence.<name>` | A volume that survives restarts, upgrades and uninstalls: `mountPath`, `size`, optional `subPath`, `accessMode`, `storageClass`. | `data: { mountPath: /data, size: 1Gi }` |
| `configFiles.<name>` | Read-only files from a ConfigMap: `mountPath`, `files`; `template: true` renders them with `tpl` (off by default, because dashboards contain `{{ }}`). Changing one restarts the pod. | `config: { mountPath: /etc/myapp, files: { config.yml: "key: value" } }` |
| `podSecurityContext`, `securityContext` | Merged over the secure defaults (below). | `securityContext: { readOnlyRootFilesystem: true }` |
| `serviceAccount.automount`, `rbac.rules`, `rbac.clusterRules` | Kubernetes API access: rules in the namespace (Role) or across the cluster (ClusterRole). Without rules the pod gets no token. | `rules: [{ apiGroups: [""], resources: [pods], verbs: [get, list] }]` |
| `networkPolicy.ingress`, `networkPolicy.egress` | Raw NetworkPolicy rules. Unset: no restriction. Once a direction is set, everything else in it is denied. | `egress: [{ to: [{ podSelector: { matchLabels: { app.kubernetes.io/name: mongodb } } }] }]` |
| `metrics.port`, `metrics.path` | Prometheus scrapes the pod when set. | `{ port: 8080, path: /metrics }` |
| `jobs.<name>` | A Job on every install and upgrade, once the workload is ready. Same keys as the main container (`image`, `command`, `args`, `env`, `secretEnv`, `resources`), plus `configFiles` (names to mount), `hook`, `hookWeight`, `backoffLimit` (3), `activeDeadlineSeconds` (900). | `sync: { command: [/bin/bash, /scripts/sync.sh], configFiles: [scripts] }` |
| `cronJobs.<name>` | A scheduled job: the keys of `jobs` plus `schedule` and `persistence` (names to mount); `backoffLimit` (2), `activeDeadlineSeconds` (3600). Never two runs at once; it uses `global.timezone`. | `backup: { schedule: "0 3 * * *" }` |
| `podAnnotations` | Annotations on every pod of the release: the workload's, its Jobs' and its CronJobs'. | `homelab.io/logs: otlp` |
| `podLabels` | Extra labels on the workload's pods. | `homelab.io/role: agent` |
| `enableServiceLinks` | Kubernetes' `<SERVICE>_PORT`-style variables; off, because images that read every variable with their prefix (Kafka's `KAFKA_*`) take them as settings. | `false` |
| `hostNetwork` | The server's own network instead of the pod's, to see the server's traffic. Listen on the node address `10.250.0.1`, never on every address. | `true` |
| `strategy` | The Deployment's update strategy. Empty: rolling, or `Recreate` when the pod has volumes or host ports. | `{ type: Recreate }` |
| `nodeSelector`, `tolerations`, `terminationGracePeriodSeconds` | Plain pod settings. | `terminationGracePeriodSeconds: 60` |
| `initContainers`, `extraContainers`, `extraVolumes`, `extraVolumeMounts` | Raw Kubernetes objects added to the pod. | `extraVolumes: [{ name: host-proc, hostPath: { path: /proc } }]` |
| `extraManifests` | Other Kubernetes objects deployed with the release, rendered with `tpl`. | `- apiVersion: v1 …` |

## Working on app

### What the chart guarantees
- **Names**: every object is named after the release, so the release `caddy` gives the Deployment, the Service and the ConfigMaps `caddy`, and other pods reach it at `caddy:<port>`. A config file's ConfigMap is `<release>-<name>`.
- **Volumes**: a Deployment's claim is `<release>-<name>`; a StatefulSet's comes from its volume claim template, `data-<name>-<release>-0`. Claims carry `helm.sh/resource-policy: keep`: uninstalling never deletes data.
- **Restarts**: a checksum of `configFiles` restarts the pods when a file changes; Reloader (`reloader.stakater.com/auto`) restarts them when a Secret or ConfigMap they use changes.
- **Updates**: with volumes or host ports the old pod must free them first, so the default strategy is `Recreate`.
- **Jobs**: Helm hooks (`post-install,post-upgrade`); the last run stays for its logs. Job pods don't carry the workload's labels, so its Service and NetworkPolicy never select them.
- **Env**: Secret variables come first, sorted by name, so plain values can build on them with `$(SECRET_NAME)`.
- **Host network**: the pod gets `dnsPolicy: ClusterFirstWithHostNet`, so Service names still resolve.
- **Secure defaults**: RuntimeDefault seccomp, no privilege escalation, every capability dropped; no service account token without RBAC rules.

### Test values
`ci/*-values.yaml` are rendered and schema-checked by `make check`:

| File | Covers |
|---|---|
| `full-values.yaml` | every key at once |
| `host-network-values.yaml` | a pod on the server's own network (like Alloy) |
| `jobs-only-values.yaml` | a release with no workload, only migration jobs |
