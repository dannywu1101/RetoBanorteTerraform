#!/usr/bin/env bash
# Escritor del simulacro de DR con carga.
#
# Inserta filas numeradas (writer, seq) en drill_writes de forma continua y
# escribe en la salida estándar UNA línea CSV por intento:
#
#   write,<log_ts>,<writer>,<region>,<seq>,<row_ts>,<resultado>,<detalle>
#
#   resultado = ok   la base confirmó el INSERT (psql salió con 0)
#               dup  la fila ya existía: un intento anterior sí se confirmó
#                    aunque el cliente no vio la respuesta (cuenta como ok)
#               err  no se confirmó; se reintenta el MISMO seq
#
# Una fila es "confirmada" solo si aparece con ok o dup. Esa es la fuente de
# verdad del RPO (scripts/simulacro_medir.py), no una consulta posterior.
#
# Corre en la imagen oficial de postgres (trae bash, psql y GNU date) junto al
# Cloud SQL Auth Proxy, que escucha en 127.0.0.1:5432 y entra con login IAM:
# aquí no hay contraseña.
#
# Variables:
#   WRITER_ID    obligatorio; [a-z0-9-], p. ej. usc1 o use4
#   REGION       obligatorio; p. ej. us-central1
#   INTERVAL_S   pausa entre intentos (por defecto 0.2)
#   MAX_ROWS     filas confirmadas y termina (0 = sin fin; por defecto 0)
#   PGHOST, PGPORT, PGDATABASE, PGUSER: los de libpq (los pone el manifiesto)
set -euo pipefail

: "${WRITER_ID:?falta WRITER_ID}"
: "${REGION:?falta REGION}"
INTERVAL_S="${INTERVAL_S:-0.2}"
MAX_ROWS="${MAX_ROWS:-0}"

# Cada intento falla rápido: así el registro muestra el corte casi al instante.
export PGCONNECT_TIMEOUT="${PGCONNECT_TIMEOUT:-3}"
export PGOPTIONS="${PGOPTIONS:--c statement_timeout=3000}"

if ! [[ "$WRITER_ID" =~ ^[a-z0-9-]{1,32}$ ]]; then
  echo "WRITER_ID inválido: usa minúsculas, dígitos o guiones" >&2
  exit 1
fi
if ! [[ "$MAX_ROWS" =~ ^[0-9]+$ ]]; then
  echo "MAX_ROWS debe ser un entero" >&2
  exit 1
fi

# Hora UTC con microsegundos. Se usa EPOCHREALTIME de bash 5 y no "date +%N":
# el date de busybox no tiene %N.
if [ -z "${EPOCHREALTIME:-}" ]; then
  echo "hace falta bash 5 o mayor (EPOCHREALTIME)" >&2
  exit 1
fi
now() {
  local t=$EPOCHREALTIME
  printf '%s.%s+00:00\n' "$(date -u -d "@${t%[.,]*}" +%Y-%m-%dT%H:%M:%S)" "${t#*[.,]}"
}

# Deja el detalle del error en una sola línea y sin comas (es CSV).
clean() { tr '\n,' '  ' | cut -c1-200; }

psql_q() { psql -X -q -A -t -v ON_ERROR_STOP=1 "$@"; }

# Retoma después de la última fila confirmada de este escritor: un reinicio del
# pod no vuelve a numerar desde 1.
next_seq() {
  psql_q -v w="$WRITER_ID" <<'SQL'
SELECT coalesce(max(seq), 0) + 1 FROM drill_writes WHERE writer = :'w';
SQL
}

echo "# writer=$WRITER_ID region=$REGION interval_s=$INTERVAL_S inicio=$(now)"

seq=""
until seq=$(next_seq 2>&1) && [[ "$seq" =~ ^[0-9]+$ ]]; do
  echo "write,$(now),$WRITER_ID,$REGION,0,,err,$(printf '%s' "$seq" | clean)"
  sleep "$INTERVAL_S"
done

confirmed=0
row_ts=""
while [ "$MAX_ROWS" -eq 0 ] || [ "$confirmed" -lt "$MAX_ROWS" ]; do
  # La hora de la fila se fija la primera vez que se intenta ese seq y se
  # conserva en los reintentos: es la que queda guardada en la base.
  [ -n "$row_ts" ] || row_ts=$(now)

  set +e
  out=$(psql_q -v w="$WRITER_ID" -v s="$seq" -v t="$row_ts" -v r="$REGION" 2>&1 <<'SQL'
INSERT INTO drill_writes (writer, seq, client_ts, region)
VALUES (:'w', :s, :'t', :'r')
RETURNING seq;
SQL
  )
  rc=$?
  set -e

  if [ "$rc" -eq 0 ]; then
    result=ok
    detail=""
  elif printf '%s' "$out" | grep -q 'duplicate key'; then
    result=dup
    detail="ya existía"
  else
    result=err
    detail=$(printf '%s' "$out" | clean)
  fi

  echo "write,$(now),$WRITER_ID,$REGION,$seq,$row_ts,$result,$detail"

  if [ "$result" != err ]; then
    seq=$((seq + 1))
    row_ts=""
    confirmed=$((confirmed + 1))
  fi
  sleep "$INTERVAL_S"
done
