#!/usr/bin/env bash
# Junta en una carpeta local lo que necesita scripts/simulacro_medir.py:
# registros del escritor y del tráfico de cada clúster y el volcado de la tabla
# drill_writes. Solo LEE: kubectl logs y un SELECT por kubectl exec.
#
# Uso:
#   CTX_USC1=<contexto> CTX_USE4=<contexto> scripts/simulacro-exportar.sh <usc1|use4|promovida> <carpeta>
#
#   usc1       registros de us-central1 y volcado de la primaria (cruce). Correr
#              ANTES de borrar la carga de us-central1: kubectl logs se pierde
#              con el pod.
#   use4       registros de us-east4.
#   promovida  volcado de la base promovida (desde el escritor de DR, que ya
#              apunta a ella). Correr DESPUÉS de la promoción.
#
# Respaldo: los contenedores escriben en stdout, que GKE manda a Cloud Logging;
# si un pod se perdió, se recupera de ahí (filtro por container_name).
set -euo pipefail

NAMESPACE="${NAMESPACE:-app}"
what="${1:-}"
out="${2:-}"
if [ -z "$what" ] || [ -z "$out" ]; then
  sed -n '2,17p' "$0" >&2
  exit 1
fi
mkdir -p "$out"

# Volcado con hora en ISO 8601 y 6 decimales, sin depender del formato de psql.
read -r -d '' DUMP_SQL <<'SQL' || true
\copy (SELECT writer, seq, to_char(client_ts AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"+00:00"') AS client_ts, region FROM drill_writes ORDER BY writer, seq) TO STDOUT WITH CSV HEADER
SQL

k() {
  local ctx="$1"
  shift
  kubectl --context "$ctx" --namespace "$NAMESPACE" "$@"
}

logs() {
  local ctx="$1" deploy="$2" container="$3" file="$4"
  k "$ctx" logs "deployment/$deploy" -c "$container" --tail=-1 >"$file"
  echo "$file: $(grep -c '' "$file") líneas"
}

dump() {
  local ctx="$1" file="$2"
  printf '%s\n' "$DUMP_SQL" | k "$ctx" exec -i deployment/drill-writer -c writer -- \
    psql -X -q -v ON_ERROR_STOP=1 >"$file"
  echo "$file: $(($(grep -c '' "$file") - 1)) filas"
}

case "$what" in
  usc1)
    : "${CTX_USC1:?falta CTX_USC1}"
    logs "$CTX_USC1" drill-writer writer "$out/writes-usc1.log"
    logs "$CTX_USC1" drill-traffic traffic "$out/traffic-usc1.log"
    dump "$CTX_USC1" "$out/primary.csv"
    ;;
  use4)
    : "${CTX_USE4:?falta CTX_USE4}"
    logs "$CTX_USE4" drill-writer writer "$out/writes-use4.log"
    logs "$CTX_USE4" drill-traffic traffic "$out/traffic-use4.log"
    ;;
  promovida)
    : "${CTX_USE4:?falta CTX_USE4}"
    dump "$CTX_USE4" "$out/promoted.csv"
    ;;
  *)
    echo "primer argumento: usc1, use4 o promovida" >&2
    exit 1
    ;;
esac
