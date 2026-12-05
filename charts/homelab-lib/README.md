# homelab-lib

The helpers `app` and `pg-cluster` share. A library chart: built into them, never deployed.

| Helper | Gives | Call |
|---|---|---|
| `homelab.name` | The release name, so a release `caddy` names its objects `caddy`. | `include "homelab.name" .` |
| `homelab.selectorLabels`, `homelab.labels` | `app.kubernetes.io/*` labels; `labels` adds version, chart and `part-of: homelab`. | `include "homelab.labels" .` |
| `homelab.imageTag` | `image.tag`, else the chart's `appVersion` (the version CI published). | `include "homelab.imageTag" .` |
| `homelab.image` | `repository:tag` of the main image, or of an image dict passed as `.image`. | `include "homelab.image" (dict "root" $ "image" $img)` |
| `homelab.tpl` | A value rendered with `tpl`, so values can use `{{ .Values.global.domain }}`. | `include "homelab.tpl" (dict "value" $v "root" $)` |
| `homelab.env` | Container `env` from `env` (`NAME: value`) and `secretEnv` (`NAME: { secret, key }`), Secrets first, each sorted by name. | `include "homelab.env" (dict "env" $env "secretEnv" $secretEnv "root" $)` |
| `homelab.podSecurityContext` | RuntimeDefault seccomp, merged with the values' `podSecurityContext`. | `include "homelab.podSecurityContext" (dict "podSecurityContext" .Values.podSecurityContext)` |
| `homelab.securityContext` | No privilege escalation, no capabilities, merged with the values' `securityContext`. | `include "homelab.securityContext" (dict "securityContext" $values)` |

The `app` chart's own `app.container` helper builds one container from a dict: `root`, `name`, `spec` (`image`, `command`, `args`, `env`, `secretEnv`, `resources`, `securityContext`, `ports`, `probes`, `workingDir`), `configFiles` and `persistence` (names to mount) and `volumeMounts` (raw).
