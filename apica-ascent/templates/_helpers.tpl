{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}
{{- define "logiq.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "logiq.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "logiq.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "logiq.labels" -}}
helm.sh/chart: {{ include "logiq.chart" . }}
{{ include "logiq.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels
*/}}
{{- define "logiq.selectorLabels" -}}
app.kubernetes.io/name: {{ include "logiq.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Create the name of the service account to use
*/}}
{{- define "logiq.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
    {{ default (include "logiq.fullname" .) .Values.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end -}}


{{/*
Generate a certificate pair shared with coffee/flash
*/}}
{{- define "logiq.gen-certs" -}}
{{- $ca := genCA "logiq-ca" 2555 -}}
{{- $cn := printf "%s.%s" .Release.Name .Release.Namespace -}}
{{- $cert := genSignedCert $cn nil nil 2555 $ca -}}
tls.crt: {{ $cert.Cert | b64enc }}
tls.key: {{ $cert.Key | b64enc }}
{{- end -}}

{{/*
Checksum of the values logiq-shared-secret is built from, so pods roll when
they change. Hashes the inputs, not the rendered Secret: under Argo CD lookup
returns nothing, and generated certs/keys would change the hash on every sync.
*/}}
{{- define "logiq.sharedSecretChecksum" -}}
{{- $env := .Values.global.environment -}}
{{- list $env.internal_cert_crt $env.internal_cert_key $env.AWS_ACCESS_KEY_ID $env.AWS_SECRET_ACCESS_KEY $env.s3_access $env.s3_secret $env.s3_bucket (default dict $env.s3_credentials_secret).name | toJson | sha256sum -}}
{{- end -}}

{{/*
Whether unauthenticated trace/RELP ingestion (14250/14268/20514) is exposed
through the Envoy Gateway. Normalizes .Values.envoyGateway.traceIngestion.enabled
(bool or string, unset defaults to false) to the literal string "true"/"false".
Single source of truth so envoy-gateway.yaml, envoy-httproute.yaml,
envoy-tcproute.yaml and envoy-httproutefilter.yaml can't drift from each other.
Usage: {{- if eq (include "logiq.traceIngestionEnabled" .) "true" }}
*/}}
{{- define "logiq.traceIngestionEnabled" -}}
{{- $trace := .Values.envoyGateway.traceIngestion | default dict -}}
{{- eq (lower (toString (default false $trace.enabled))) "true" -}}
{{- end -}}

{{/*
Preferred pod anti-affinity on hostname and on global.faultDomainTopologyKey,
for replicated workloads whose pod spec the chart writes directly. Preferred:
never blocks scheduling, also on small or single-node clusters.
Usage: {{- include "logiq.preferredPodAntiAffinity" (dict "root" . "labels" $podLabels) | nindent 4 }}
*/}}
{{- define "logiq.preferredPodAntiAffinity" -}}
podAntiAffinity:
  preferredDuringSchedulingIgnoredDuringExecution:
    - weight: 100
      podAffinityTerm:
        topologyKey: kubernetes.io/hostname
        labelSelector:
          matchLabels:
            {{- toYaml .labels | nindent 12 }}
    {{- with .root.Values.global.faultDomainTopologyKey }}
    # Different fault domain when there is room; no-op without the node label.
    - weight: 100
      podAffinityTerm:
        topologyKey: {{ . }}
        labelSelector:
          matchLabels:
            {{- toYaml $.labels | nindent 12 }}
    {{- end }}
{{- end -}}
