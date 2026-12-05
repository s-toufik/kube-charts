# pg-cluster

A PostgreSQL cluster run by the CloudNativePG operator, with its roles and databases declared.

## Using pg-cluster

| Key | What it does | Example |
|---|---|---|
| `global.timezone` | Set by the server for every release. | `UTC` |
| `instances`, `imageName` | Number of instances and the PostgreSQL image. | `imageName: ghcr.io/cloudnative-pg/postgresql:18.6-standard-trixie` |
| `storage.size`, `storage.storageClass` | The data volume. | `size: 20Gi` |
| `database`, `owner` | Created with the cluster; the operator generates the owner's password in Secret `<release>-app`. | `database: homelab` |
| `superuserAccess` | Secret `<release>-superuser` with the `postgres` password, for migrations and admin shells. | `true` |
| `parameters` | `postgresql.conf` settings. | `shared_buffers: 1GB` |
| `resources` | Requests and limits of each instance. | `{ requests: { cpu: 250m, memory: 1Gi }, limits: { memory: 4Gi } }` |
| `roles` | Roles the operator creates and keeps as declared (attributes, memberships, password). `passwordSecret` is a `kubernetes.io/basic-auth` Secret with `username` = the role. | `- { name: keycloak, login: true, passwordSecret: { name: pg-role-keycloak } }` |
| `databases` | Databases the operator creates, kept when removed from the list. Each is a Database object `<release>-<name>`, with `_` turned into `-`. | `- { name: keycloak, owner: keycloak }` |
| `metrics` | Prometheus scrapes each instance's built-in exporter (port 9187). | `true` |

## Working on pg-cluster
- The Cluster carries `helm.sh/resource-policy: keep`: uninstalling the release leaves the cluster and its data in place.
- `primaryUpdateStrategy: unsupervised`: with one instance the operator restarts it in place for updates instead of waiting for a switchover.
- `ci/roles-values.yaml` is rendered and schema-checked by `make check`.
