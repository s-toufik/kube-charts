{{- define "app.name" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "app.version" -}}
{{- .Values.image.tag | default .Chart.AppVersion | toString -}}
{{- end -}}

{{- define "app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "app.labels" -}}
{{ include "app.selectorLabels" . }}
app.kubernetes.io/version: {{ include "app.version" . | trunc 63 | trimSuffix "-" | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: homelab
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
{{- end -}}

{{- define "app.image" -}}
{{- printf "%s:%s" (required "image.repository is required" .Values.image.repository) (include "app.version" .) -}}
{{- end -}}

{{- define "app.platformEnv" -}}
{{- $tailnet := required "global.site.tailnet is required" .Values.global.site.tailnet -}}
{{- $keycloak := "http://keycloak.identity.svc:8080/realms/homelab/protocol/openid-connect" -}}
{{- $env := dict
  "OTEL_SERVICE_NAME" (include "app.name" .)
  "OTEL_EXPORTER_OTLP_ENDPOINT" "http://k8s-monitoring-alloy-receiver.telemetry.svc:4317"
  "OTEL_EXPORTER_OTLP_PROTOCOL" "grpc"
  "OTEL_RESOURCE_ATTRIBUTES" (printf "service.namespace=homelab,service.version=%s,deployment.environment.name=%s" (include "app.version" .) (required "global.cluster is required" .Values.global.cluster))
  "OIDC_ISSUER" (printf "https://keycloak.%s/realms/homelab" $tailnet)
  "OIDC_JWKS_URL" (printf "%s/certs" $keycloak)
  "OIDC_TOKEN_URL" (printf "%s/token" $keycloak)
  "OIDC_AUDIENCE" "homelab-api"
-}}
{{- with .Values.global.app.role }}{{ $_ := set $env "APP_REQUIRED_ROLE" . }}{{ end -}}
{{- with .Values.global.app.path }}{{ $_ := set $env "APP_ROOT_PATH" (trimSuffix "/" .) }}{{ end -}}
{{- toYaml $env -}}
{{- end -}}

{{- define "app.container" -}}
{{- $root := .root -}}
{{- $env := merge (deepCopy (.env | default dict)) (deepCopy ($root.Values.env | default dict)) (include "app.platformEnv" $root | fromYaml) -}}
- name: {{ .name }}
  image: {{ include "app.image" $root | quote }}
  imagePullPolicy: {{ $root.Values.image.pullPolicy }}
  {{- with .command }}
  command:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with .args }}
  args:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  env:
    {{- range $name := keys $env | sortAlpha }}
    - name: {{ $name }}
      value: {{ tpl (toString (index $env $name)) $root | quote }}
    {{- end }}
    {{- range $name := keys ($root.Values.secretEnv | default dict) | sortAlpha }}
    {{- $ref := index $root.Values.secretEnv $name }}
    - name: {{ $name }}
      valueFrom:
        secretKeyRef:
          name: {{ required (printf "secretEnv.%s.secret is required" $name) $ref.secret | quote }}
          key: {{ required (printf "secretEnv.%s.key is required" $name) $ref.key | quote }}
    {{- end }}
  {{- $envFrom := list }}
  {{- $name := include "app.name" $root }}
  {{- if $root.Values.global.app.database }}{{ $envFrom = append $envFrom (printf "%s-postgres" $name) }}{{ end }}
  {{- if $root.Values.global.app.kafka }}{{ $envFrom = append $envFrom (printf "%s-kafka" $name) }}{{ end }}
  {{- if $root.Values.global.app.client }}{{ $envFrom = append $envFrom (printf "%s-oidc" $name) }}{{ end }}
  {{- with $root.Values.global.app.secrets }}{{ $envFrom = append $envFrom (printf "%s-secrets" (kindIs "string" . | ternary . $name)) }}{{ end }}
  {{- with $envFrom }}
  envFrom:
    {{- range . }}
    - secretRef:
        name: {{ . }}
    {{- end }}
  {{- end }}
  {{- if .serve }}
  ports:
    - name: http
      containerPort: {{ $root.Values.port }}
      protocol: TCP
  {{- with $root.Values.probes.startup }}
  startupProbe:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with $root.Values.probes.readiness }}
  readinessProbe:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with $root.Values.probes.liveness }}
  livenessProbe:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- end }}
  resources:
    {{- toYaml (.resources | default $root.Values.resources) | nindent 4 }}
  securityContext:
    allowPrivilegeEscalation: false
    readOnlyRootFilesystem: true
    capabilities:
      drop:
        - ALL
  {{- $mounts := list }}
  {{- range $index, $path := $root.Values.writablePaths }}
  {{- $mounts = append $mounts (dict "name" (printf "writable-%d" $index) "mountPath" $path) }}
  {{- end }}
  {{- if .serve }}
  {{- range $volume := keys ($root.Values.persistence | default dict) | sortAlpha }}
  {{- $mounts = append $mounts (dict "name" (printf "data-%s" $volume) "mountPath" (required (printf "persistence.%s.mountPath is required" $volume) (index $root.Values.persistence $volume).mountPath)) }}
  {{- end }}
  {{- end }}
  {{- with $mounts }}
  volumeMounts:
    {{- toYaml . | nindent 4 }}
  {{- end }}
{{- end -}}

{{- define "app.sidecar" -}}
{{- $root := .root -}}
{{- $spec := .spec -}}
- name: {{ .name }}
  image: {{ include "app.image" $root | quote }}
  imagePullPolicy: {{ $root.Values.image.pullPolicy }}
  command:
    {{- toYaml (required (printf "sidecars.%s.command is required" .name) $spec.command) | nindent 4 }}
  {{- with $spec.args }}
  args:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with $spec.env }}
  env:
    {{- range $name := keys . | sortAlpha }}
    - name: {{ $name }}
      value: {{ index $spec.env $name | toString | quote }}
    {{- end }}
  {{- end }}
  {{- with $spec.readinessProbe }}
  readinessProbe:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml ($spec.resources | default $root.Values.resources) | nindent 4 }}
  securityContext:
    allowPrivilegeEscalation: false
    readOnlyRootFilesystem: true
    capabilities:
      drop:
        - ALL
  {{- with $spec.writablePaths }}
  volumeMounts:
    {{- range $index, $path := . }}
    - name: {{ $.name }}-writable-{{ $index }}
      mountPath: {{ $path }}
    {{- end }}
  {{- end }}
{{- end -}}

{{- define "app.pod" -}}
{{- $root := .root -}}
automountServiceAccountToken: false
enableServiceLinks: false
securityContext:
  runAsNonRoot: true
  runAsUser: {{ $root.Values.user }}
  runAsGroup: {{ $root.Values.user }}
  fsGroup: {{ $root.Values.user }}
  seccompProfile:
    type: RuntimeDefault
{{- if not .serve }}
restartPolicy: Never
{{- end }}
containers:
  {{- include "app.container" . | nindent 2 }}
  {{- if .serve }}
  {{- range $sidecar := keys ($root.Values.sidecars | default dict) | sortAlpha }}
  {{- include "app.sidecar" (dict "root" $root "name" $sidecar "spec" (index $root.Values.sidecars $sidecar)) | nindent 2 }}
  {{- end }}
  {{- end }}
{{- $volumes := list }}
{{- range $index, $path := $root.Values.writablePaths }}
{{- $volumes = append $volumes (dict "name" (printf "writable-%d" $index) "emptyDir" dict) }}
{{- end }}
{{- if .serve }}
{{- range $volume := keys ($root.Values.persistence | default dict) | sortAlpha }}
{{- $volumes = append $volumes (dict "name" (printf "data-%s" $volume) "persistentVolumeClaim" (dict "claimName" (printf "%s-%s" (include "app.name" $root) $volume))) }}
{{- end }}
{{- range $sidecar := keys ($root.Values.sidecars | default dict) | sortAlpha }}
{{- range $index, $path := (index $root.Values.sidecars $sidecar).writablePaths }}
{{- $volumes = append $volumes (dict "name" (printf "%s-writable-%d" $sidecar $index) "emptyDir" dict) }}
{{- end }}
{{- end }}
{{- end }}
{{- with $volumes }}
volumes:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
