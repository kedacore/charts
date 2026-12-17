{{- define "keda-gcp-infra.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "keda-gcp-infra.accountName" -}}
{{ .Release.Name }}-gsa
{{- end -}}

{{- define "keda-gcp-infra.accountEmail" -}}
{{ .Values.googleServiceAccount.id }}@{{ .Values.projectId }}.iam.gserviceaccount.com
{{- end -}}

{{- define "keda-gcp-infra.roleId" -}}
keda_{{ replace "-" "_" .Values.googleServiceAccount.id }}
{{- end -}}
