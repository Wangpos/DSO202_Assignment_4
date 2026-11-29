{{/*
=============================================================================
File        : charts/tasktracker/templates/_helpers.tpl
Assignment  : DSO202 Assignment 4 (pattern from Assignment 3)
Descriptor  : Unit III 3.2 - named templates
Purpose     : Names and labels shared by every template. Files whose names
              begin with an underscore are never rendered as objects.
=============================================================================
*/}}

{{/* tasktracker.name: the chart name, or nameOverride when set. */}}
{{- define "tasktracker.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
tasktracker.fullname: base name of every object. With the fixed release
name 'tasktracker' (Listings 14 and 15) this is simply "tasktracker", so
object names are identical in dev and staging; the namespace separates them.
*/}}
{{- define "tasktracker.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/* Per-tier object names. */}}
{{- define "tasktracker.dbName" -}}{{ include "tasktracker.fullname" . }}-db{{- end }}
{{- define "tasktracker.backendName" -}}{{ include "tasktracker.fullname" . }}-backend{{- end }}
{{- define "tasktracker.frontendName" -}}{{ include "tasktracker.fullname" . }}-frontend{{- end }}

{{/* C3: the name of the Secret created by the platform layer. */}}
{{- define "tasktracker.secretName" -}}
{{- required "existingSecret must be set (C3): the chart never renders a Secret" .Values.existingSecret }}
{{- end }}

{{/*
tasktracker.image: "<repository>:<tag>" for one tier (C1). The tag is
required, so a missing environment file fails at render time instead of
silently deploying an unpinned image.
Usage: include "tasktracker.image" (dict "tier" "backend" "image" .Values.backend.image)
*/}}
{{- define "tasktracker.image" -}}
{{- $tag := required (printf "%s.image.tag must be set in environments/<env>/values.yaml" .tier) .image.tag -}}
{{- printf "%s:%s" .image.repository (toString $tag) }}
{{- end }}

{{/* Selector labels for one tier. Never changed after the first install. */}}
{{- define "tasktracker.selectorLabels" -}}
app.kubernetes.io/name: {{ include "tasktracker.name" .ctx }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
app.kubernetes.io/component: {{ .tier }}
{{- end }}

{{/* Full recommended label set for one tier. */}}
{{- define "tasktracker.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .ctx.Chart.Name .ctx.Chart.Version | replace "+" "_" | trunc 63 }}
{{ include "tasktracker.selectorLabels" . }}
app.kubernetes.io/part-of: task-tracker
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
{{- end }}
