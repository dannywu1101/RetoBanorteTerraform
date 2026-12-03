#!/usr/bin/env bash
# Cuenta hallazgos activos, incluso silenciados. Solo consulta SCC.
set -euo pipefail

if [[ ! "${1:-}" =~ ^[0-9]+$ || $# -gt 2 ]]; then
  echo "Uso: $0 ID_NUMERICO_DE_ORGANIZACION [UBICACION_SCC]" >&2
  exit 1
fi

findings=$(gcloud scc findings list "organizations/$1" --source=- --location="${2:-global}" \
  --filter='state="ACTIVE" AND (severity="CRITICAL" OR severity="HIGH")' \
  --format=json)

summary=$(jq -e --arg fecha "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
  if type != "array" then error("Se esperaba una lista de hallazgos") else
    reduce .[] as $row ({critical: 0, high: 0, measured_at: $fecha};
      if $row.finding.severity == "CRITICAL" then .critical += 1
      elif $row.finding.severity == "HIGH" then .high += 1
      else error("Hallazgo sin severidad válida")
      end)
  end
' <<< "$findings")
printf '%s\n' "$summary"
if ! jq -e '.critical == 0 and .high == 0' > /dev/null <<< "$summary"; then
  exit 2
fi
