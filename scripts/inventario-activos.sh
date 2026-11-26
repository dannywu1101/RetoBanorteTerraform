#!/usr/bin/env bash
# Compara lo que existe en el proyecto (Cloud Asset Inventory) contra el estado
# de Terraform, para el objetivo 2 del reto: cero recursos creados a mano.
#
# Solo lee: no cambia nada en GCP ni en el estado.
#
# Uso (desde cualquier carpeta):
#   ./scripts/inventario-activos.sh              # reporte
#   ./scripts/inventario-activos.sh --estricto   # además sale con 1 si queda algo sin administrar
#   ./scripts/inventario-activos.sh --guardar    # conserva los datos bajados y dice dónde
#
# De dónde saca el proyecto y el bucket de estado, en este orden:
#   1. Las variables de entorno PROJECT_ID y STATE_BUCKET.
#   2. stages/6-observability/terraform.tfvars (no se versiona).
#
# Requiere gcloud (con sesión iniciada), terraform y python3, y la API
# cloudasset.googleapis.com habilitada (la habilita 2-security).
#
# No imprime el ID ni el número del proyecto: los sustituye por <proyecto>.
# Los datos bajados SÍ los contienen; por eso van a una carpeta temporal que se
# borra al terminar, salvo con --guardar.
#
# Compara, además de los activos: los permisos del proyecto y los de cada
# recurso (search-all-iam-policies), las reglas de las políticas de firewall de
# red y los objetos de Kubernetes de cada clúster (con kubectl, si hay
# credenciales: gcloud container clusters get-credentials ... --dns-endpoint).
# De Kubernetes solo se guardan kind, apiVersion y metadata: nunca los datos de
# los Secret ni de los ConfigMap.
#
# Lo que administra Google y no una persona va a un grupo aparte, "de_google
# (administrado por Google)", y no cuenta en el total "Sin administrar": llaves
# de cuenta de servicio SYSTEM_MANAGED (por su keyType), funciones de fleet que
# Google activa en una membresía administrada y los objetos que instala GKE al
# activar Config Sync. Una llave USER_MANAGED sigue contando como sin administrar.
#
# Límites conocidos (detalle en docs/runbooks/inventario-activos-2026-11-23.md):
#   - El índice de Asset Inventory puede tardar horas en reflejar un borrado.
#   - No compara las condiciones de IAM, los peerings, Cloud NAT ni quién
#     habilitó cada API.

set -uo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ" || exit 1

ESTRICTO=""
GUARDAR=0
for arg in "$@"; do
  case "$arg" in
    --estricto) ESTRICTO="--estricto" ;;
    --guardar) GUARDAR=1 ;;
    *) echo "Uso: $0 [--estricto] [--guardar]" >&2; exit 2 ;;
  esac
done

ROJO=$'\033[31m'; FIN=$'\033[0m'
error() { printf "%sERROR%s %s\n" "$ROJO" "$FIN" "$1" >&2; }

for c in gcloud terraform python3; do
  command -v "$c" >/dev/null 2>&1 || { error "$c no está instalado"; exit 2; }
done

# Lee un valor entre comillas de un tfvars (awk, para que funcione igual en
# macOS y Linux).
de_tfvars() { awk -F'"' -v k="$1" '$0 ~ "^"k"[ =]" {print $2; exit}' "$2" 2>/dev/null; }

TFVARS="stages/6-observability/terraform.tfvars"
PROYECTO="${PROJECT_ID:-$(de_tfvars project_id "$TFVARS")}"
BUCKET="${STATE_BUCKET:-$(de_tfvars state_bucket "$TFVARS")}"
if [ -z "$PROYECTO" ] || [ -z "$BUCKET" ]; then
  error "faltan el proyecto o el bucket de estado: define PROJECT_ID y STATE_BUCKET, o crea $TFVARS"
  exit 2
fi

# Quita el ID del proyecto de cualquier mensaje de error antes de mostrarlo.
ocultar() { sed "s/$PROYECTO/<proyecto>/g"; }

DATOS="$(mktemp -d "${TMPDIR:-/tmp}/inventario-activos.XXXXXX")"
mkdir -p "$DATOS/estado"
# shellcheck disable=SC2329  # la llama el trap de abajo, no el código directamente
limpiar() { if [ "$GUARDAR" -eq 0 ]; then rm -rf "${DATOS:?}"; fi; }
trap limpiar EXIT

# Raíces con estado. Las de qa y prod se incluyen aunque estén vacías: si
# alguien las desplegó, sus recursos deben contar como administrados.
RAICES="
bootstrap:stages/0-bootstrap
security:stages/2-security
shared:stages/3-networks/envs/shared
dev:stages/3-networks/envs/dev
qa:stages/3-networks/envs/qa
prod:stages/3-networks/envs/prod
workloads-dev:stages/5-workloads/envs/dev
workloads-qa:stages/5-workloads/envs/qa
workloads-prod:stages/5-workloads/envs/prod
observability:stages/6-observability
"

echo "== Estado de Terraform"
for linea in $RAICES; do
  nombre="${linea%%:*}"; carpeta="${linea#*:}"
  [ -d "$carpeta" ] || continue
  if ! terraform -chdir="$carpeta" state pull > "$DATOS/estado/$nombre.json" 2> "$DATOS/err.txt"; then
    # Raíz sin inicializar: se inicializa contra el bucket y se reintenta una vez.
    terraform -chdir="$carpeta" init -input=false -backend-config="bucket=$BUCKET" >/dev/null 2>&1
    if ! terraform -chdir="$carpeta" state pull > "$DATOS/estado/$nombre.json" 2> "$DATOS/err.txt"; then
      error "no se pudo leer el estado de $nombre"; ocultar < "$DATOS/err.txt" >&2; exit 1
    fi
  fi
  # Una raíz que nunca se aplicó devuelve un estado vacío: no es un error.
  [ -s "$DATOS/estado/$nombre.json" ] || echo '{"resources": []}' > "$DATOS/estado/$nombre.json"
  echo "  $nombre"
done

echo "== Cloud Asset Inventory"
if ! gcloud asset search-all-resources --scope="projects/$PROYECTO" --format=json \
  > "$DATOS/activos.json" 2> "$DATOS/err.txt"; then
  error "falló la consulta a Asset Inventory (¿API cloudasset habilitada?)"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
# Tipo de cada llave de cuenta de servicio (keyType): search-all-resources no lo
# trae sin la máscara. Solo metadatos de la llave, nunca su material.
if ! gcloud asset search-all-resources --scope="projects/$PROYECTO" \
  --asset-types=iam.googleapis.com/ServiceAccountKey --read-mask=name,assetType,versionedResources \
  --format=json > "$DATOS/llaves.json" 2> "$DATOS/err.txt"; then
  error "falló la consulta del tipo de las llaves de cuenta de servicio"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
if ! gcloud projects get-iam-policy "$PROYECTO" --format=json > "$DATOS/iam.json" 2> "$DATOS/err.txt"; then
  error "no se pudo leer la política IAM del proyecto"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
if ! gcloud container clusters list --project "$PROYECTO" --format=json > "$DATOS/clusters.json" 2> "$DATOS/err.txt"; then
  error "no se pudieron listar los clústeres"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
if ! gcloud compute routes list --project "$PROYECTO" --format=json > "$DATOS/rutas.json" 2> "$DATOS/err.txt"; then
  error "no se pudieron listar las rutas"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
if ! gcloud asset search-all-iam-policies --scope="projects/$PROYECTO" --format=json \
  > "$DATOS/iam_recursos.json" 2> "$DATOS/err.txt"; then
  error "falló la búsqueda de permisos por recurso"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi
# Sin --global ni --region: lista las globales y las regionales.
if ! gcloud compute network-firewall-policies list --project "$PROYECTO" --format=json \
  > "$DATOS/firewall.json" 2> "$DATOS/err.txt"; then
  error "no se pudieron listar las políticas de firewall"; ocultar < "$DATOS/err.txt" >&2; exit 1
fi

echo "== Kubernetes"
# Un clúster sin contexto en el kubeconfig, o sin kubectl, se informa como no
# comparado; no es un error. El nombre del contexto lleva el ID del proyecto:
# nunca se imprime.
mkdir -p "$DATOS/k8s"
while IFS=$'\t' read -r cluster ubicacion; do
  [ -n "$cluster" ] || continue
  destino="$DATOS/k8s/$cluster"
  mkdir -p "$destino"
  contexto="gke_${PROYECTO}_${ubicacion}_${cluster}"
  if ! command -v kubectl >/dev/null 2>&1 \
    || ! kubectl config get-contexts -o name 2>/dev/null | grep -qxF "$contexto" \
    || ! kubectl --context "$contexto" get --raw /version >/dev/null 2>&1; then
    touch "$destino/SIN_CREDENCIALES"
    echo "  $cluster: sin credenciales, no se compara"
    continue
  fi
  # Los eventos (efímeros) y las métricas (copias de nodos y pods) no cuentan.
  tipos="$(kubectl --context "$contexto" api-resources --verbs=list -o name 2>/dev/null \
    | grep -vE '^(events|events\.events\.k8s\.io|componentstatuses|.*\.metrics\.k8s\.io)$')"
  for tipo in $tipos; do
    if kubectl --context "$contexto" get "$tipo" -A -o json --show-managed-fields 2>/dev/null \
      | python3 "$RAIZ/scripts/inventario_activos.py" recortar-k8s > "$destino/$tipo.json" 2>/dev/null; then
      :
    else
      rm -f "$destino/$tipo.json"
      echo "$tipo" >> "$destino/fallos.txt"
    fi
  done
  echo "  $cluster: $(echo "$tipos" | wc -w | tr -d ' ') tipos"
done < <(python3 -c 'import json,sys; [print(c["name"], c["location"], sep="\t") for c in json.load(open(sys.argv[1]))]' "$DATOS/clusters.json")

echo
python3 "$RAIZ/scripts/inventario_activos.py" "$DATOS" "$PROYECTO" $ESTRICTO
rc=$?

if [ "$GUARDAR" -eq 1 ]; then
  echo
  echo "Datos conservados en $DATOS (contienen el ID del proyecto: no los compartas)."
fi
exit "$rc"
