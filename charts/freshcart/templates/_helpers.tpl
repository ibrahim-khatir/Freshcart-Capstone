{{/* ---------- names ---------- */}}
{{- define "freshcart.name" -}}
{{- .Chart.Name -}}
{{- end -}}

{{- define "freshcart.fullname" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/* ---------- labels ----------
Usage: include "freshcart.labels" (dict "ctx" $ "component" "api")
Selector labels must never change after the first install, so they exclude the version. */}}
{{- define "freshcart.selectorLabels" -}}
app.kubernetes.io/name: {{ include "freshcart.name" .ctx }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{- define "freshcart.labels" -}}
{{ include "freshcart.selectorLabels" . }}
app.kubernetes.io/part-of: freshcart
app.kubernetes.io/version: {{ .version | default .ctx.Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .ctx.Chart.Name .ctx.Chart.Version }}
{{- end -}}

{{/* ---------- images ----------
Usage: include "freshcart.image" (dict "ctx" $ "image" .Values.api.image) */}}
{{- define "freshcart.image" -}}
{{- $registry := .image.registry | default .ctx.Values.global.imageRegistry -}}
{{- $tag := .image.tag | default .ctx.Chart.AppVersion -}}
{{- printf "%s/%s:%s" $registry .image.repository $tag -}}
{{- end -}}

{{/* ---------- security ---------- */}}
{{- define "freshcart.podSecurityContext" -}}
runAsNonRoot: true
seccompProfile:
  type: RuntimeDefault
{{- end -}}

{{- define "freshcart.containerSecurityContext" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
capabilities:
  drop: ["ALL"]
{{- end -}}

{{/* ---------- scheduling ---------- */}}
{{- define "freshcart.generalNodeAffinity" -}}
nodeAffinity:
  requiredDuringSchedulingIgnoredDuringExecution:
    nodeSelectorTerms:
      - matchExpressions:
          - key: {{ .Values.nodePools.general.labelKey }}
            operator: In
            values: [{{ .Values.nodePools.general.labelValue | quote }}]
{{- end -}}

{{- define "freshcart.batchScheduling" -}}
nodeSelector:
  {{ .Values.nodePools.batch.labelKey }}: {{ .Values.nodePools.batch.labelValue | quote }}
tolerations:
  - key: {{ .Values.nodePools.batch.taintKey }}
    operator: Equal
    value: {{ .Values.nodePools.batch.labelValue | quote }}
    effect: NoSchedule
{{- end -}}

{{/* ---------- database connection for psql-based jobs ---------- */}}
{{- define "freshcart.pgEnv" -}}
- name: PGHOST
  value: {{ include "freshcart.fullname" . }}-db
- name: PGPORT
  value: "5432"
- name: PGDATABASE
  value: {{ .Values.db.database | quote }}
- name: PGUSER
  valueFrom:
    secretKeyRef:
      name: {{ .Values.db.existingSecret }}
      key: username
- name: PGPASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .Values.db.existingSecret }}
      key: password
{{- end -}}

{{/* Init container that waits until PostgreSQL accepts connections. */}}
{{- define "freshcart.waitForDb" -}}
- name: wait-for-db
  image: {{ include "freshcart.image" (dict "ctx" . "image" .Values.db.image) }}
  command: ["/bin/sh", "-c", "until pg_isready -t 2; do echo waiting for db; sleep 2; done"]
  env:
    {{- include "freshcart.pgEnv" . | nindent 4 }}
  resources:
    {{- toYaml .Values.jobs.resources | nindent 4 }}
  securityContext:
    {{- include "freshcart.containerSecurityContext" . | nindent 4 }}
{{- end -}}
