{{/* Resource names and selector labels. Changing them replaces the resources on upgrade. */}}
{{- define "q-rte.fullname" -}}
{{- printf "%s-q-rte" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "q-rte.labels" -}}
app.kubernetes.io/name: q-rte
app.kubernetes.io/instance: {{ .Release.Name | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
{{- end -}}

{{- define "q-rte.endpoints" -}}
{{- $root := .root -}}
{{- $port := .port -}}
{{- $stream := .stream -}}
{{- $suffix := "" -}}
{{- with $root.Values.rt.namespace -}}
{{- $suffix = printf ".%s.svc" . -}}
{{- end -}}
{{- $endpoints := list -}}
{{- range $i := until (int $root.Values.rt.replicas) -}}
{{- $endpoints = append $endpoints (printf "%s%s-%d%s:%v" $root.Values.rt.prefix $stream $i $suffix $port) -}}
{{- end -}}
{{- join "," $endpoints -}}
{{- end -}}

{{- define "q-rte.validate" -}}
{{- if empty (trim .Values.code.source) -}}
{{- fail "Supply the analytic q file with --set-file code.source=..." -}}
{{- end -}}
{{- if or (not (regexMatch "^[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]q$" .Values.code.entrypoint)) (eq .Values.code.entrypoint "rte.q") -}}
{{- fail "code.entrypoint must be a q filename without a directory; rte.q is reserved" -}}
{{- end -}}
{{- range $name, $content := .Values.code.extraFiles -}}
{{- if or (not (regexMatch "^[A-Za-z0-9_-][A-Za-z0-9_.-]*$" $name)) (eq $name "rte.q") (eq $name $.Values.code.entrypoint) -}}
{{- fail (printf "Invalid or reserved code.extraFiles filename: %s" $name) -}}
{{- end -}}
{{- end -}}
{{- if empty .Values.rt.inputTables -}}
{{- fail "Set rt.inputTables to the input tables already defined in DB Service" -}}
{{- end -}}
{{- if empty .Values.rt.outputTable -}}
{{- fail "Set rt.outputTable to the result table already defined in DB Service" -}}
{{- end -}}
{{- if has .Values.rt.outputTable .Values.rt.inputTables -}}
{{- fail "rt.outputTable must not appear in rt.inputTables (would create a feedback loop)" -}}
{{- end -}}
{{- if empty (trim (tpl .Values.rt.stream .)) -}}
{{- fail "rt.stream must not be empty" -}}
{{- end -}}
{{- $reserved := list "QHOME" "QLIC" "ANALYTIC_DIR" "RT_QPK_DIR" "RT_LOG_PATH" "RT_LOGLEVEL_CONSOLE" "RT_LOGFORMAT_CONSOLE" "ANALYTIC_LOG_LEVEL" "RT_STREAM" "RT_INPUT_STREAM" "RT_OUTPUT_STREAM" "RT_PUBLISH_ENDPOINTS" "RT_SUB_ENDPOINTS" "RT_SUB_PORT" "RT_INPUT_TABLES" "RT_OUTPUT_TABLE" "RT_START_POSITION" "RT_PUBLISHER_ID" -}}
{{- range $name, $value := .Values.extraEnv -}}
{{- if has $name $reserved -}}
{{- fail (printf "extraEnv cannot override reserved variable %s; use the corresponding chart setting" $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}
