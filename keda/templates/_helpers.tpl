{{/* vim: set filetype=mustache: */}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "keda.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Generate basic labels for CRD
*/}}
{{- define "keda.crd-labels" }}
helm.sh/chart: {{ include "keda.chart" . }}
app.kubernetes.io/component: operator
app.kubernetes.io/managed-by: {{ .Values.customManagedBy | default .Release.Service }}
app.kubernetes.io/part-of: {{ .Values.operator.name }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion }}
{{- end }}
{{- end }}

{{/*
Generate basic labels
*/}}
{{- define "keda.labels" -}}
{{- include "keda.crd-labels" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- if .Values.additionalLabels }}
{{ toYaml .Values.additionalLabels }}
{{- end }}
{{- end }}

{{/*
Arguments that restrict which scaler trigger types can be used.
Rendered on both the operator and the admission webhooks so that they enforce the same list.
*/}}
{{- define "keda.scalerFilterArgs" -}}
{{- if and .Values.enabledScalers .Values.disabledScalers -}}
{{- fail "enabledScalers and disabledScalers are mutually exclusive, set only one of them" -}}
{{- end -}}
{{- with .Values.enabledScalers -}}
- "--enabled-scalers={{ join "," . }}"
{{- end -}}
{{- with .Values.disabledScalers -}}
- "--disabled-scalers={{ join "," . }}"
{{- end -}}
{{- end }}
