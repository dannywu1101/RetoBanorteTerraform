#!/usr/bin/env bash
# Decide si el commit que llegó a main vino de un pull request fusionado. Lo usa
# .github/workflows/push-directo.yml (control detectivo, ADR 0007).
#
# GitHub tarda unos segundos en relacionar un commit de merge con su pull
# request: preguntar justo después del push puede devolver una lista vacía
# aunque el merge sea legítimo. Por eso se pregunta varias veces, y por dos
# vías, antes de dar el push por directo:
#   1. los pull requests asociados al commit;
#   2. los pull requests cerrados más recientes: alguno FUSIONADO cuyo commit
#      de merge sea exactamente este.
# Las dos respuestas las da GitHub, no el contenido del commit: el mensaje, el
# autor o la firma no cuentan, así que un push directo no puede hacerse pasar
# por un merge.
#
# Salidas:
#   0  el commit vino de un pull request
#   1  push directo: se abrió el issue
#   2  no se pudo decidir (error de la API o datos inválidos): no se abre issue
#      y el paso falla, para que nadie lo tome por un "todo bien"
#
# Variables: REPO (dueño/nombre), SHA, ACTOR, GH_TOKEN; opcionales INTENTOS y
# ESPERA_SEGUNDOS. Simulación: scripts/alerta-push-directo.prueba.sh
set -euo pipefail

: "${REPO:?Falta REPO}" "${SHA:?Falta SHA}" "${ACTOR:?Falta ACTOR}"
INTENTOS="${INTENTOS:-10}"
ESPERA_SEGUNDOS="${ESPERA_SEGUNDOS:-6}"
PR_RECIENTES=30

no_decidido() {
  echo "::error::$1. No se pudo decidir si $SHA vino de un pull request; no se abrió issue."
  exit 2
}

# El SHA entra en un filtro de jq: solo se acepta con forma de SHA.
if ! [[ "$SHA" =~ ^[0-9a-f]{40}$ ]]; then no_decidido "El SHA no tiene forma de SHA"; fi

respuesta="$(mktemp)"
trap 'rm -f "$respuesta"' EXIT

# contar <ruta de la API> <filtro jq que devuelve un número>
# Deja el número en $cuenta. Un error de la API corta de inmediato: no se
# reintenta ni se confunde con "no hay pull request".
contar() {
  if ! gh api "$1" --jq "$2" > "$respuesta"; then no_decidido "La API de GitHub falló ($1)"; fi
  cuenta="$(cat "$respuesta")"
  if ! [[ "$cuenta" =~ ^[0-9]+$ ]]; then no_decidido "Respuesta inesperada de la API ($1)"; fi
}

for intento in $(seq 1 "$INTENTOS"); do
  contar "repos/$REPO/commits/$SHA/pulls" 'length'
  if [ "$cuenta" -ge 1 ]; then
    echo "El commit $SHA viene de un pull request (intento $intento de $INTENTOS)."
    exit 0
  fi

  contar "repos/$REPO/pulls?state=closed&sort=updated&direction=desc&per_page=$PR_RECIENTES" \
    "[.[] | select(.merged_at != null and .merge_commit_sha == \"$SHA\")] | length"
  if [ "$cuenta" -ge 1 ]; then
    echo "El commit $SHA es el commit de merge de un pull request fusionado (intento $intento de $INTENTOS)."
    exit 0
  fi

  if [ "$intento" -lt "$INTENTOS" ]; then
    echo "Intento $intento de $INTENTOS: GitHub aún no relaciona $SHA con un pull request; se espera $ESPERA_SEGUNDOS s"
    sleep "$ESPERA_SEGUNDOS"
  fi
done

echo "Tras $INTENTOS intentos, $SHA no pertenece a ningún pull request: push directo."
if ! gh issue create --repo "$REPO" \
  --title "Push directo a main sin pull request ($SHA)" \
  --body "El usuario @$ACTOR subió el commit $SHA directo a main, sin pull request ni revisión. Revisa el cambio; si toca infraestructura, el pipeline de apply pudo haberlo desplegado."; then
  echo "::error::Push directo a main ($SHA) y NO se pudo abrir el issue."
  exit 2
fi
exit 1
