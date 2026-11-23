#!/usr/bin/env bash
# Lanza el workflow Build (.github/workflows/build.yml) en main, lo sigue hasta
# el final e imprime el resultado: conclusión, duración total y duración de cada
# job. Sirve para la demo y para medir cuánto tarda el pipeline.
#
# OJO: esto NO es un simulacro. Dispara un Build real: construye, firma y
# despliega la imagen en dev.
#
# Uso (desde cualquier carpeta):
#   ./scripts/demo-build.sh        # una corrida
#   ./scripts/demo-build.sh 3      # tres corridas, una tras otra, con resumen
#
# Sale con código 0 solo si todas las corridas terminaron en "success".
#
# Requiere gh (con sesión iniciada) y jq.
#
# Qué imprime: nombres de jobs, estados, tiempos y la URL de la corrida. No
# vuelca los logs del workflow, para no mostrar el ID del proyecto ni correos.
#
# Cómo encuentra SU corrida (y no una vieja):
#   "gh workflow run" no devuelve el ID de la corrida, y GitHub tarda unos
#   segundos en registrarla. Si en ese hueco se toma "la última corrida", sale
#   una vieja: así se midió una vez, por error, una corrida del día anterior.
#   Por eso, antes de lanzar, se guardan dos cosas:
#     1. Los IDs de las corridas que ya existen. Esas nunca se aceptan.
#     2. La hora UTC. Solo se acepta una corrida con createdAt >= esa hora.
#   La hora sola no basta, por dos razones:
#     - createdAt viene en segundos enteros, así que una corrida creada en el
#       mismo segundo del lanzamiento puede parecer anterior.
#     - El reloj de esta máquina y el de GitHub pueden diferir 1 o 2 segundos.
#   Para eso la hora se compara con un margen (MARGEN_RELOJ) hacia atrás. El
#   margen por sí solo podría dejar pasar una corrida vieja creada segundos
#   antes; eso lo cierra la lista de IDs del punto 1.
#   Límite conocido: si otra persona lanza el Build a mano en esos mismos
#   segundos, no hay forma de distinguir su corrida de la nuestra.

set -uo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ" || exit 1

WORKFLOW="build.yml"
RAMA="main"
ESPERA_MAX=60     # segundos que se espera a que GitHub registre la corrida
PAUSA=3           # segundos entre consultas
MARGEN_RELOJ=5    # tolerancia de reloj, en segundos (ver la cabecera)
PREVIAS_LIMITE=20 # corridas existentes que se anotan antes de lanzar

VECES="${1:-1}"
VERDE=$'\033[32m'; ROJO=$'\033[31m'; GRIS=$'\033[90m'; FIN=$'\033[0m'
TAB=$'\t'

error() { printf "%sERROR%s %s\n" "$ROJO" "$FIN" "$1" >&2; }

# Segundos -> "4 min 12 s".
duracion() {
  local s="$1"
  if [ "$s" -lt 60 ]; then printf "%d s" "$s"; else printf "%d min %02d s" $((s / 60)) $((s % 60)); fi
}

comprobar_requisitos() {
  local c
  for c in gh jq; do
    if ! command -v "$c" >/dev/null 2>&1; then
      error "$c no está instalado (en macOS: brew install $c)"; exit 2
    fi
  done
  case "$VECES" in
    '' | *[!0-9]* | 0*) echo "Uso: $0 [veces]   (veces: entero mayor que 0; por defecto 1)" >&2; exit 2 ;;
  esac
}

# Lanza el workflow y deja en ID_CORRIDA el ID de la corrida recién creada.
# Devuelve 1 si no se pudo lanzar o si la corrida no apareció a tiempo.
lanzar_y_detectar() {
  local previas umbral limite lista id
  ID_CORRIDA=""

  # 1. Corridas que ya existen (de cualquier evento): nunca son la nuestra.
  if ! previas=$(gh run list --workflow="$WORKFLOW" --limit "$PREVIAS_LIMITE" --json databaseId \
    | jq -c '[.[].databaseId]'); then
    error "no se pudieron listar las corridas existentes (¿gh auth status?)"; return 1
  fi

  # 2. Hora UTC justo antes de lanzar, en segundos, menos el margen de reloj.
  umbral=$(($(date -u +%s) - MARGEN_RELOJ))

  if ! gh workflow run "$WORKFLOW" --ref "$RAMA" >/dev/null; then
    error "no se pudo lanzar $WORKFLOW en $RAMA"; return 1
  fi
  echo "  lanzado; esperando a que GitHub registre la corrida..."

  limite=$(($(date -u +%s) + ESPERA_MAX))
  while :; do
    # Una consulta fallida (red) no aborta: se reintenta hasta el tope.
    if lista=$(gh run list --workflow="$WORKFLOW" --event workflow_dispatch --limit 5 \
      --json databaseId,createdAt 2>/dev/null); then
      # Corridas que no existían antes y creadas desde el umbral. Si hubiera
      # más de una, la más antigua: la primera creada tras nuestro lanzamiento.
      id=$(printf '%s' "$lista" | jq -r --argjson previas "$previas" --argjson umbral "$umbral" '
        [ .[]
          | select(.databaseId as $i | $previas | index($i) | not)
          | select((.createdAt | fromdateiso8601) >= $umbral) ]
        | sort_by(.databaseId) | .[0].databaseId // empty')
      if [ -n "$id" ]; then ID_CORRIDA="$id"; return 0; fi
    fi
    if [ "$(date -u +%s)" -ge "$limite" ]; then
      error "la corrida nueva no apareció en ${ESPERA_MAX} s. No se toma ninguna corrida anterior."
      echo "        Revisa a mano: gh run list --workflow=$WORKFLOW --limit 5" >&2
      return 1
    fi
    sleep "$PAUSA"
  done
}

# Imprime el resultado de la corrida y deja en CONCLUSION y SEGUNDOS sus datos.
imprimir_resultado() {
  local id="$1" datos nombre estado seg color
  CONCLUSION="desconocida"; SEGUNDOS=0

  if ! datos=$(gh run view "$id" --json conclusion,createdAt,updatedAt,jobs,url); then
    error "no se pudo consultar la corrida $id"; return 1
  fi

  # Una corrida sin terminar (o cancelada a medias) puede venir sin conclusión.
  CONCLUSION=$(printf '%s' "$datos" | jq -r 'if (.conclusion // "") == "" then "sin conclusión" else .conclusion end')
  SEGUNDOS=$(printf '%s' "$datos" | jq -r '(.updatedAt | fromdateiso8601) - (.createdAt | fromdateiso8601)')

  if [ "$CONCLUSION" = "success" ]; then color="$VERDE"; else color="$ROJO"; fi
  echo
  printf "  conclusión:     %s%s%s\n" "$color" "$CONCLUSION" "$FIN"
  printf "  duración total: %s\n" "$(duracion "$SEGUNDOS")"
  echo "  jobs:"
  # Un job saltado no tiene tiempos válidos: su duración se muestra como "-".
  printf '%s' "$datos" | jq -r '
    .jobs[]
    | [ .name,
        (if (.conclusion // "") == "" then (.status // "-") else .conclusion end),
        ( (try ((.completedAt | fromdateiso8601) - (.startedAt | fromdateiso8601)) catch null)
          | if . == null or . < 0 then "-" else tostring end ) ]
    | @tsv' \
    | while IFS="$TAB" read -r nombre estado seg; do
      if [ "$seg" = "-" ] || [ "$estado" = "skipped" ]; then seg="-"; else seg="$(duracion "$seg")"; fi
      printf "    %-32s %-10s %s\n" "$nombre" "$estado" "$seg"
    done
  printf "  %s%s%s\n" "$GRIS" "$(printf '%s' "$datos" | jq -r '.url')" "$FIN"
}

comprobar_requisitos

FALLAS=0
RESUMEN=""
n=1
while [ "$n" -le "$VECES" ]; do
  echo "== Build, corrida $n de $VECES"
  if lanzar_y_detectar; then
    echo "  corrida $ID_CORRIDA"
    # --exit-status hace que gh salga distinto de 0 si la corrida falla; aquí
    # no se usa ese código: la conclusión se lee después con "gh run view".
    gh run watch "$ID_CORRIDA" --exit-status || true
    imprimir_resultado "$ID_CORRIDA" || true
    linea="$(printf "  %d  %-14s %-12s %s" "$n" "$CONCLUSION" "$(duracion "$SEGUNDOS")" "$ID_CORRIDA")"
  else
    CONCLUSION="no detectada"
    linea="$(printf "  %d  %-14s %-12s %s" "$n" "$CONCLUSION" "-" "-")"
  fi
  [ "$CONCLUSION" = "success" ] || FALLAS=$((FALLAS + 1))
  RESUMEN="${RESUMEN}${linea}
"
  # Sin corrida detectada no se sigue lanzando: se acumularían Builds a ciegas.
  if [ "$CONCLUSION" = "no detectada" ]; then FALLAS=$((FALLAS + VECES - n)); echo; break; fi
  n=$((n + 1))
  echo
done

if [ "$VECES" -gt 1 ]; then
  echo "== Resumen"
  printf "  %s  %-14s %-12s %s\n" "#" "resultado" "tiempo" "corrida"
  printf "%s" "$RESUMEN"
  echo
fi

if [ "$FALLAS" -eq 0 ]; then printf "%sTodo en verde.%s\n" "$VERDE" "$FIN"; else
  printf "%s%d corrida(s) no terminaron en success.%s\n" "$ROJO" "$FALLAS" "$FIN"; exit 1
fi
