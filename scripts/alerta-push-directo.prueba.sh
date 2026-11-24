#!/usr/bin/env bash
# Simulación de scripts/alerta-push-directo.sh con un `gh` falso. No toca
# GitHub ni la red. Uso: ./scripts/alerta-push-directo.prueba.sh
#
# El `gh` falso responde con JSON guardado en archivos, una línea por llamada
# (la última se repite), y aplica el filtro --jq con el jq real, así que los
# filtros del script también quedan probados. Una línea "ERROR" simula un
# fallo de la API (gh sale con 1).
set -euo pipefail

aqui="$(cd "$(dirname "$0")" && pwd)"
script="$aqui/alerta-push-directo.sh"
command -v jq > /dev/null || { echo "Falta jq para la simulación"; exit 2; }

SHA_OK="1111111111111111111111111111111111111111"
OTRO="2222222222222222222222222222222222222222"
PR='[{"number":7}]'
LISTA_CON="[{\"number\":7,\"merged_at\":\"2026-11-24T18:14:31Z\",\"merge_commit_sha\":\"$SHA_OK\"}]"
# Ninguno cuenta: uno fusionado con otro commit y uno cerrado SIN fusionar.
LISTA_SIN="[{\"number\":8,\"merged_at\":\"2026-11-24T18:00:00Z\",\"merge_commit_sha\":\"$OTRO\"},{\"number\":9,\"merged_at\":null,\"merge_commit_sha\":\"$SHA_OK\"}]"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'FALSO'
#!/usr/bin/env bash
set -euo pipefail
responder() { # $1 = archivo de respuestas, $2 = filtro jq
  local archivo="$1" n linea
  n=$(cat "$archivo.n" 2> /dev/null || echo 0); n=$((n + 1)); echo "$n" > "$archivo.n"
  linea=$(sed -n "${n}p" "$archivo"); [ -n "$linea" ] || linea=$(tail -n 1 "$archivo")
  if [ "$linea" = "ERROR" ]; then echo "gh: HTTP 502 (simulado)" >&2; exit 1; fi
  if [ "$linea" = "BASURA" ]; then echo "no-es-un-numero"; exit 0; fi
  echo "$linea" | jq -r "$2"
}
if [ "$1" = "api" ]; then
  [ "$3" = "--jq" ] || { echo "gh falso: falta --jq" >&2; exit 9; }
  case "$2" in
    */commits/*/pulls) responder "$SIM/commits" "$4" ;;
    */pulls\?state=closed*) responder "$SIM/lista" "$4" ;;
    *) echo "gh falso: ruta inesperada $2" >&2; exit 9 ;;
  esac
elif [ "$1 $2" = "issue create" ]; then
  if [ -e "$SIM/issue-falla" ]; then echo "gh: HTTP 403 (simulado)" >&2; exit 1; fi
  echo "$*" >> "$SIM/issues"
  echo "https://example.invalid/issues/1"
else
  echo "gh falso: comando inesperado $*" >&2; exit 9
fi
FALSO
chmod +x "$tmp/bin/gh"

fallos=0
# caso <nombre> <salida esperada> <issues esperados> <llamadas a commits esperadas> <sha> <commits...> -- <lista...>
caso() {
  local nombre="$1" esperado="$2" issues_esp="$3" llamadas_esp="$4" sha="$5"; shift 5
  local sim="$tmp/sim"; rm -rf "$sim"; mkdir "$sim"
  while [ "$1" != "--" ]; do echo "$1" >> "$sim/commits"; shift; done; shift
  for l in "$@"; do
    if [ "$l" = "ISSUE-FALLA" ]; then touch "$sim/issue-falla"; else echo "$l" >> "$sim/lista"; fi
  done
  local salida=0
  SIM="$sim" PATH="$tmp/bin:$PATH" REPO="dueno/repo" SHA="$sha" ACTOR="alguien" \
    INTENTOS=4 ESPERA_SEGUNDOS=0 bash "$script" > "$sim/out" 2>&1 || salida=$?
  local issues=0 llamadas=0
  [ -e "$sim/issues" ] && issues=$(grep -c . "$sim/issues")
  [ -e "$sim/commits.n" ] && llamadas=$(cat "$sim/commits.n")
  if [ "$salida" = "$esperado" ] && [ "$issues" = "$issues_esp" ] && [ "$llamadas" = "$llamadas_esp" ]; then
    echo "PASA   $nombre (salida $salida, issues $issues, consultas $llamadas)"
  else
    echo "FALLA  $nombre: salida $salida (esperada $esperado), issues $issues (esperados $issues_esp), consultas $llamadas (esperadas $llamadas_esp)"
    sed 's/^/         | /' "$sim/out"
    fallos=$((fallos + 1))
  fi
}

#     nombre                                                        sal iss cons sha
caso "1 PR visible a la primera"                                    0 0 1 "$SHA_OK" "$PR" -- "$LISTA_SIN"
caso "2 vacía dos veces y luego se llena: pasa"                     0 0 3 "$SHA_OK" "[]" "[]" "$PR" -- "$LISTA_SIN"
caso "3 vacía siempre, pero la lista de PR fusionados lo trae"      0 0 2 "$SHA_OK" "[]" -- "$LISTA_SIN" "$LISTA_CON"
caso "4 vacía siempre (push directo): abre issue y falla"           1 1 4 "$SHA_OK" "[]" -- "$LISTA_SIN"
caso "5 error de la API a la primera: falla sin issue"              2 0 1 "$SHA_OK" "ERROR" -- "$LISTA_SIN"
caso "6 error de la API tras dos vacías: falla sin reintentar"      2 0 3 "$SHA_OK" "[]" "[]" "ERROR" -- "$LISTA_SIN"
caso "7 error de la API en la lista de PR: falla sin issue"         2 0 1 "$SHA_OK" "[]" -- "ERROR"
caso "8 respuesta que no es un número: falla sin issue"             2 0 1 "$SHA_OK" "BASURA" -- "$LISTA_SIN"
caso "9 SHA con forma inválida: falla sin consultar"                2 0 0 "abc; rm -rf" "$PR" -- "$LISTA_SIN"
caso "10 push directo y no se puede crear el issue: falla distinto" 2 0 4 "$SHA_OK" "[]" -- "$LISTA_SIN" "ISSUE-FALLA"

if [ "$fallos" -gt 0 ]; then echo "$fallos caso(s) fallaron"; exit 1; fi
echo "Todos los casos pasan"
