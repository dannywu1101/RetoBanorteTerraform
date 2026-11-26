#!/usr/bin/env bash
# Corre en local todas las verificaciones del repositorio, sin tocar GCP:
#   1. terraform fmt -check
#   2. terraform init -backend=false + validate en cada módulo, ejemplo y raíz
#   3. terraform test donde haya carpeta tests/
#   4. tflint (con el plugin google)
#   5. checkov
#   6. conftest: formato y pruebas de las reglas de policies/
#
# Uso (desde cualquier carpeta):
#   ./scripts/verificar.sh            # todo
#   ./scripts/verificar.sh test       # solo terraform test
#   ./scripts/verificar.sh lint       # solo fmt, tflint y checkov
#   ./scripts/verificar.sh politicas  # solo las pruebas de policies/

set -uo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"

QUE="${1:-todo}"
FALLAS=0
VERDE=$'\033[32m'; ROJO=$'\033[31m'; GRIS=$'\033[90m'; FIN=$'\033[0m'

ok()    { printf "  %sOK%s    %s\n" "$VERDE" "$FIN" "$1"; }
falla() { printf "  %sFALLA%s %s\n" "$ROJO" "$FIN" "$1"; FALLAS=$((FALLAS + 1)); }

# Carpetas con código Terraform (módulos, ejemplos y raíces), sin cachés.
carpetas_tf() {
  find modules stages -name '*.tf' -not -path '*/.terraform/*' -exec dirname {} \; | sort -u
}

paso_fmt() {
  echo "== terraform fmt"
  if terraform fmt -check -recursive >/dev/null; then ok "formato"; else
    falla "formato (corrige con: terraform fmt -recursive)"
    terraform fmt -check -recursive
  fi
}

paso_validate() {
  echo "== terraform validate"
  for d in $(carpetas_tf); do
    if ! (cd "$d" && terraform init -backend=false -input=false >/dev/null 2>&1); then
      falla "$d (init)"; continue
    fi
    if salida=$(cd "$d" && terraform validate -no-color 2>&1); then ok "$d"; else
      falla "$d"; echo "$salida" | sed 's/^/        /'
    fi
  done
}

paso_test() {
  echo "== terraform test"
  for t in $(find modules stages -type d -name tests -not -path '*/.terraform/*' | sort); do
    d="$(dirname "$t")"
    (cd "$d" && terraform init -backend=false -input=false >/dev/null 2>&1)
    if salida=$(cd "$d" && terraform test -no-color 2>&1); then
      ok "$d  ${GRIS}$(echo "$salida" | tail -1)${FIN}"
    else
      falla "$d"; echo "$salida" | grep -E 'fail|Error|error' | sed 's/^/        /'
    fi
  done
}

paso_tflint() {
  echo "== tflint"
  if ! command -v tflint >/dev/null; then falla "tflint no está instalado"; return; fi
  tflint --init --config "$RAIZ/.tflint.hcl" >/dev/null
  if salida=$(tflint --recursive --config "$RAIZ/.tflint.hcl" --no-color 2>&1); then ok "0 hallazgos"; else
    falla "tflint"; echo "$salida" | sed 's/^/        /'
  fi
}

paso_checkov() {
  echo "== checkov"
  if ! command -v checkov >/dev/null; then falla "checkov no está instalado"; return; fi
  # En macOS con Homebrew, el Python de checkov necesita el libexpat de brew.
  local expat=/opt/homebrew/opt/expat/lib
  if salida=$(DYLD_LIBRARY_PATH="$([ -d $expat ] && echo $expat)" checkov -d . --config-file .checkov.yaml 2>&1); then
    ok "$(echo "$salida" | grep -E 'Passed checks')"
  else
    falla "checkov"; echo "$salida" | tail -40 | sed 's/^/        /'
  fi
}

# Las reglas se evalúan sobre el plan en el workflow Políticas; aquí solo se
# prueban con sus casos (no hace falta GCP).
paso_politicas() {
  echo "== conftest (policies/)"
  if ! command -v conftest >/dev/null; then falla "conftest no está instalado"; return; fi
  if ! conftest fmt --check policies >/dev/null; then
    falla "formato de Rego (corrige con: conftest fmt policies)"
  fi
  if salida=$(conftest verify -p policies --no-color 2>&1); then ok "$(echo "$salida" | tail -1)"; else
    falla "conftest verify"; echo "$salida" | sed 's/^/        /'
  fi
}

case "$QUE" in
  test) paso_test ;;
  lint) paso_fmt; paso_tflint; paso_checkov ;;
  politicas) paso_politicas ;;
  todo) paso_fmt; paso_validate; paso_test; paso_tflint; paso_checkov; paso_politicas ;;
  *) echo "Uso: $0 [todo|test|lint|politicas]"; exit 2 ;;
esac

echo
if [ "$FALLAS" -eq 0 ]; then printf "%sTodo en verde.%s\n" "$VERDE" "$FIN"; else
  printf "%s%d verificación(es) fallaron.%s\n" "$ROJO" "$FALLAS" "$FIN"; exit 1
fi
