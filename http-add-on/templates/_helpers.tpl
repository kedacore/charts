{{/* vim: set filetype=mustache: */}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "keda-http-add-on.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Generate match labels
IMPORTANT: Any change of these labels will block
future upgrades
*/}}
{{- define "keda-http-add-on.matchLabels" }}
app.kubernetes.io/part-of: {{ .Chart.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Generate basic labels
*/}}
{{- define "keda-http-add-on.labels" }}
{{- include "keda-http-add-on.matchLabels" . }}
app.kubernetes.io/version: {{ .Values.images.tag | default .Chart.AppVersion }}
helm.sh/chart: {{ include "keda-http-add-on.chart" . }}
{{- if .Values.additionalLabels }}
{{ toYaml .Values.additionalLabels }}
{{- end }}
{{- end }}

{{/*
Resolve effective networkPolicy settings with complete defaults so upgrades using
`helm upgrade --reuse-values --set networkPolicy.enabled=true` from releases without
networkPolicy values still render valid, functional NetworkPolicies while preserving
explicit empty lists or custom selectors supplied by the user.
*/}}
{{- define "keda-http-add-on.networkPolicy" -}}
{{- $np := dict -}}
{{- if kindIs "map" .Values.networkPolicy -}}
  {{- $np = .Values.networkPolicy -}}
{{- end -}}
{{- $op := dict -}}
{{- if and (hasKey $np "operator") (kindIs "map" $np.operator) -}}
  {{- $op = $np.operator -}}
{{- end -}}
{{- $sc := dict -}}
{{- if and (hasKey $np "scaler") (kindIs "map" $np.scaler) -}}
  {{- $sc = $np.scaler -}}
{{- end -}}
{{- $in := dict -}}
{{- if and (hasKey $np "interceptor") (kindIs "map" $np.interceptor) -}}
  {{- $in = $np.interceptor -}}
{{- end -}}

{{- $kubeApiServerEgress := list (dict "ports" (list (dict "protocol" "TCP" "port" 443) (dict "protocol" "TCP" "port" 6443))) -}}
{{- if and (hasKey $np "kubeApiServerEgress") (not (kindIs "invalid" $np.kubeApiServerEgress)) -}}
  {{- $kubeApiServerEgress = $np.kubeApiServerEgress -}}
{{- end -}}

{{- $kedaOpPodSelector := dict "matchLabels" (dict "app" "keda-operator") -}}
{{- if and (hasKey $sc "kedaOperatorPodSelector") (not (kindIs "invalid" $sc.kedaOperatorPodSelector)) -}}
  {{- $kedaOpPodSelector = $sc.kedaOperatorPodSelector -}}
{{- end -}}

{{- $proxyIngressFrom := list (dict "namespaceSelector" (dict)) -}}
{{- if and (hasKey $in "proxyIngressFrom") (not (kindIs "invalid" $in.proxyIngressFrom)) -}}
  {{- $proxyIngressFrom = $in.proxyIngressFrom -}}
{{- end -}}

{{- $backendEgressTo := list (dict "namespaceSelector" (dict)) -}}
{{- if and (hasKey $in "backendEgressTo") (not (kindIs "invalid" $in.backendEgressTo)) -}}
  {{- $backendEgressTo = $in.backendEgressTo -}}
{{- end -}}

{{- $resolved := dict
  "enabled" (and (hasKey $np "enabled") $np.enabled)
  "kubeApiServerEgress" $kubeApiServerEgress
  "operator" (dict
    "extraIngressRules" (ternary $op.extraIngressRules (list) (and (hasKey $op "extraIngressRules") (not (kindIs "invalid" $op.extraIngressRules))))
    "extraEgressRules" (ternary $op.extraEgressRules (list) (and (hasKey $op "extraEgressRules") (not (kindIs "invalid" $op.extraEgressRules))))
  )
  "scaler" (dict
    "kedaOperatorNamespaceSelector" (ternary $sc.kedaOperatorNamespaceSelector (dict) (and (hasKey $sc "kedaOperatorNamespaceSelector") (not (kindIs "invalid" $sc.kedaOperatorNamespaceSelector))))
    "kedaOperatorPodSelector" $kedaOpPodSelector
    "extraIngressRules" (ternary $sc.extraIngressRules (list) (and (hasKey $sc "extraIngressRules") (not (kindIs "invalid" $sc.extraIngressRules))))
    "extraEgressRules" (ternary $sc.extraEgressRules (list) (and (hasKey $sc "extraEgressRules") (not (kindIs "invalid" $sc.extraEgressRules))))
  )
  "interceptor" (dict
    "proxyIngressFrom" $proxyIngressFrom
    "backendEgressTo" $backendEgressTo
    "extraIngressRules" (ternary $in.extraIngressRules (list) (and (hasKey $in "extraIngressRules") (not (kindIs "invalid" $in.extraIngressRules))))
    "extraEgressRules" (ternary $in.extraEgressRules (list) (and (hasKey $in "extraEgressRules") (not (kindIs "invalid" $in.extraEgressRules))))
  )
-}}
{{- toJson $resolved -}}
{{- end -}}
