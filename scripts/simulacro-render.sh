#!/usr/bin/env bash
# Arma los manifiestos de la carga del simulacro de DR para un sitio y los
# imprime en la salida estándar. NO aplica nada ni habla con GCP.
#
# Uso:
#   PROJECT_ID=<proyecto> scripts/simulacro-render.sh <usc1|use4> [all|writer|traffic] > carga.yaml
#
#   usc1  escritor contra la primaria (us-central1) y tráfico al Service local
#   use4  escritor contra la réplica de DR (us-east4) y tráfico al Service local.
#         Antes de la promoción el escritor de DR falla (la réplica es de solo
#         lectura); su primer INSERT confirmado es el RTO de datos.
#
# Variables:
#   PROJECT_ID     obligatoria; no se guarda en ningún archivo del repo
#   ENVIRONMENT    entorno (por defecto prod; dev para el ensayo)
#   SQL_INSTANCE   instancia primaria (por defecto bnt-<entorno>-app-sql; con
#                  sql_name_suffix, p. ej. bnt-prod-app-sql-c). La de DR es <instancia>-dr
#   IMAGE_ORIGIN   registry (por defecto): las copias firmadas en bnt-common-images
#                  que deja el workflow drill-images.yml, con el digest de
#                  app/drill/images.env. upstream: las imágenes públicas sin
#                  firma (solo sirven en dev, Binary Authorization en DRYRUN)
#   IMAGE_REPOSITORY  repositorio de las copias (por defecto
#                  us-central1-docker.pkg.dev/$PROJECT_ID/bnt-common-images)
#   PROXY_IMAGE, WRITER_IMAGE, TRAFFIC_IMAGE: si se dan, mandan sobre lo anterior
#
# Requiere kubectl (solo para armar el ConfigMap en local, con --dry-run=client).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
drill="$root/app/drill"

usage() {
  sed -n '2,26p' "$0" >&2
  exit 1
}

site="${1:-}"
part="${2:-all}"
case "$site" in
  usc1) region=us-central1 ;;
  use4) region=us-east4 ;;
  *) usage ;;
esac
case "$part" in
  all | writer | traffic) ;;
  *) usage ;;
esac

: "${PROJECT_ID:?falta PROJECT_ID}"
if ! [[ "$PROJECT_ID" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]]; then
  echo "PROJECT_ID no parece un ID de proyecto de GCP" >&2
  exit 1
fi
ENVIRONMENT="${ENVIRONMENT:-prod}"
case "$ENVIRONMENT" in
  dev | qa | prod) ;;
  *) echo "ENVIRONMENT debe ser dev, qa o prod" >&2; exit 1 ;;
esac
SQL_INSTANCE="${SQL_INSTANCE:-bnt-$ENVIRONMENT-app-sql}"
if ! [[ "$SQL_INSTANCE" =~ ^[a-z][a-z0-9-]{1,90}$ ]]; then
  echo "SQL_INSTANCE inválida" >&2
  exit 1
fi

# Imágenes: las variables de entorno mandan sobre images.env. Por defecto se usa
# la copia firmada (mismo digest que la de origen) en nuestro repositorio.
IMAGE_ORIGIN="${IMAGE_ORIGIN:-registry}"
case "$IMAGE_ORIGIN" in
  registry | upstream) ;;
  *) echo "IMAGE_ORIGIN debe ser registry o upstream" >&2; exit 1 ;;
esac
IMAGE_REPOSITORY="${IMAGE_REPOSITORY:-us-central1-docker.pkg.dev/$PROJECT_ID/bnt-common-images}"

env_value() {
  grep -E "^$1=" "$drill/images.env" | cut -d= -f2-
}

for key in PROXY WRITER TRAFFIC; do
  var="${key}_IMAGE"
  if [ -z "${!var:-}" ]; then
    source_ref=$(env_value "${key}_SOURCE")
    if [ "$IMAGE_ORIGIN" = upstream ]; then
      value="$source_ref"
    else
      value="$IMAGE_REPOSITORY/$(env_value "${key}_NAME")@${source_ref##*@}"
    fi
    printf -v "$var" '%s' "$value"
  fi
  # Ruta completa y sin caracteres raros: el valor va dentro de un sed.
  if ! [[ "${!var}" =~ ^[a-z0-9][a-z0-9./_-]*@sha256:[0-9a-f]{64}$ ]]; then
    echo "$var debe ser <ruta>@sha256:<digest> (fijada por digest)" >&2
    exit 1
  fi
done

instance="$SQL_INSTANCE"
[ "$site" = use4 ] && instance="$SQL_INSTANCE-dr"
gsa="bnt-$ENVIRONMENT-app@$PROJECT_ID.iam.gserviceaccount.com"

rendered=$(sed \
  -e "s|GSA_EMAIL_PLACEHOLDER|$gsa|g" \
  -e "s|DB_USER_PLACEHOLDER|${gsa%.gserviceaccount.com}|g" \
  -e "s|CONNECTION_NAME_PLACEHOLDER|$PROJECT_ID:$region:$instance|g" \
  -e "s|WRITER_ID_PLACEHOLDER|$site|g" \
  -e "s|REGION_PLACEHOLDER|$region|g" \
  -e "s|PROXY_IMAGE_PLACEHOLDER|$PROXY_IMAGE|g" \
  -e "s|WRITER_IMAGE_PLACEHOLDER|$WRITER_IMAGE|g" \
  -e "s|TRAFFIC_IMAGE_PLACEHOLDER|$TRAFFIC_IMAGE|g" \
  "$drill/k8s/drill.yaml")

if grep -v '^ *#' <<<"$rendered" | grep -q PLACEHOLDER; then
  echo "quedó un PLACEHOLDER sin sustituir" >&2
  exit 1
fi

# Documentos que se imprimen: separados por "---"; se elige por nombre.
pick() {
  awk -v want="$1" '
    /^---$/ { if (keep) printf "%s", doc; doc = "---\n"; keep = 0; next }
    { doc = doc $0 "\n"; if ($0 ~ "^  name: " want "$") keep = 1 }
    END { if (keep) printf "%s", doc }
  ' <<<"$rendered"
}

kubectl create configmap drill-scripts --namespace app \
  --from-file=writer.sh="$drill/writer.sh" \
  --from-file=traffic.py="$drill/traffic.py" \
  --dry-run=client -o yaml
case "$part" in
  all) pick app; pick drill-writer; pick drill-traffic ;;
  writer) pick app; pick drill-writer ;;
  traffic) pick drill-traffic ;;
esac
