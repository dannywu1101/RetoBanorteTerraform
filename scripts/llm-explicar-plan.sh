#!/usr/bin/env bash
# Caso de uso del servidor LLM privado de dev (ADR 0015, "Caso de uso y
# deudas"): el modelo explica en español un fragmento de "terraform plan" o un
# hallazgo de checkov, y el texto nunca se manda a un servicio de IA externo.
#
# Recorrido del texto:
#   Mac del operador --(API de GKE por el endpoint DNS, TLS, IAM)--> pod
#   temporal en dev --(red privada de dev, HTTP)--> VM bnt-dev-app-llm (nginx
#   con token -> Ollama).
# El tramo Mac -> API de GKE pasa por Google (es el mismo canal de kubectl);
# la llamada al modelo va por IP privada, dentro de la red de dev. El token del
# LLM se lee DENTRO del pod (Workload Identity) y nunca llega a la Mac, a los
# argumentos de un proceso ni al historial.
#
# Uso:
#   scripts/llm-explicar-plan.sh                       # ejemplo de plan
#   scripts/llm-explicar-plan.sh --ejemplo checkov     # ejemplo de checkov
#   scripts/llm-explicar-plan.sh --archivo f.txt [--tipo plan|checkov]
#   scripts/llm-explicar-plan.sh --solo-prompt         # imprime el prompt y sale
#
# Opciones:
#   --ejemplo plan|checkov   ejemplo sintético de scripts/llm-ejemplos/ (por
#                            defecto plan)
#   --archivo RUTA           otro texto (máximo 8000 bytes). Se manda al pod por
#                            la entrada estándar. No pases secretos: el texto
#                            viaja por la API de GKE
#   --tipo plan|checkov      qué es el archivo (por defecto plan)
#   --max-tokens N           tope de la respuesta, 50 a 1024 (por defecto 300;
#                            a ~7 tokens por segundo son ~45 s)
#   --conservar-pod          no borra el pod al terminar (para revisarlo)
#   --solo-prompt            no habla con nada: imprime el prompt que mandaría
#
# Variables de entorno (opcionales):
#   PROJECT_ID     proyecto del sandbox; si falta, el de gcloud config. No se
#                  imprime
#   LLM_IP         IP privada de la VM; si falta, se lee con gcloud
#   LLM_MODEL      modelo (por defecto llama3.2:3b, el de var.llm_model)
#   KUBE_CONTEXT   contexto de kubectl; si falta, el actual (debe ser el del
#                  clúster bnt-dev-app-gke)
#   IMAGE_REPOSITORY  repositorio de la imagen del pod (por defecto
#                  us-central1-docker.pkg.dev/$PROJECT_ID/bnt-common-images)
#   POD_TIMEOUT    segundos de espera a que el pod esté listo (por defecto 600)
#
# Requisitos: el servidor encendido (llm_server_enabled = true), kubectl con
# credenciales del clúster de dev (gcloud container clusters get-credentials
# bnt-dev-app-gke --region us-central1 --dns-endpoint), y la copia firmada de
# python que deja el workflow drill-images.yml (app/drill/images.env).
#
# Qué crea en el clúster: el espacio "app" y la cuenta de Kubernetes app/app
# (Workload Identity -> bnt-dev-app, la cuenta de la app que puede leer el token), si no
# existen (no se borran al terminar); y un pod temporal que sí se borra. No toca Terraform.
#
# Qué imprime: la respuesta del modelo y sus tiempos. No imprime el ID del
# proyecto, el nombre del contexto, correos ni el token.
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
EJEMPLOS="$RAIZ/scripts/llm-ejemplos"
IMAGENES="$RAIZ/app/drill/images.env"

CLUSTER=bnt-dev-app-gke
VM=bnt-dev-app-llm
ZONA=us-central1-a
ESPACIO=app
KSA=app
PUERTO=11434
MAX_BYTES=8000

uso() {
  sed -n '2,54p' "$0" >&2
  exit 2
}

error() {
  echo "error: $*" >&2
  exit 1
}

# --- Opciones ---

ejemplo=plan
archivo=""
tipo=""
max_tokens=300
conservar=false
solo_prompt=false

while [ $# -gt 0 ]; do
  case "$1" in
    --ejemplo) ejemplo="${2:-}"; shift 2 || uso ;;
    --archivo) archivo="${2:-}"; shift 2 || uso ;;
    --tipo) tipo="${2:-}"; shift 2 || uso ;;
    --max-tokens) max_tokens="${2:-}"; shift 2 || uso ;;
    --conservar-pod) conservar=true; shift ;;
    --solo-prompt) solo_prompt=true; shift ;;
    -h | --help) uso ;;
    *) echo "opción desconocida: $1" >&2; uso ;;
  esac
done

if [ -n "$archivo" ]; then
  tipo="${tipo:-plan}"
else
  case "$ejemplo" in
    plan | checkov) ;;
    *) error "--ejemplo debe ser plan o checkov" ;;
  esac
  archivo="$EJEMPLOS/$ejemplo.txt"
  tipo="${tipo:-$ejemplo}"
fi
case "$tipo" in
  plan | checkov) ;;
  *) error "--tipo debe ser plan o checkov" ;;
esac
if ! [[ "$max_tokens" =~ ^[0-9]+$ ]] || [ "$max_tokens" -lt 50 ] || [ "$max_tokens" -gt 1024 ]; then
  error "--max-tokens debe ser un número entre 50 y 1024"
fi

[ -f "$archivo" ] && [ -r "$archivo" ] || error "no se puede leer el archivo"
bytes=$(wc -c <"$archivo" | tr -d ' ')
[ "$bytes" -gt 0 ] || error "el archivo está vacío"
[ "$bytes" -le "$MAX_BYTES" ] || error "el archivo pasa de $MAX_BYTES bytes; recorta el fragmento"
# Un byte NUL delata un binario.
if [ "$(LC_ALL=C tr -d '\000' <"$archivo" | wc -c | tr -d ' ')" -ne "$bytes" ]; then
  error "el archivo no parece texto"
fi

# El prompt: una línea que dice qué es el texto y el texto sin las líneas que
# empiezan con "#" en la columna 0 (los encabezados de los ejemplos). Las
# instrucciones de formato van en el prompt de sistema, dentro del pod.
construir_prompt() {
  case "$tipo" in
    plan) echo "Fragmento de la salida de terraform plan:" ;;
    checkov) echo "Hallazgo de checkov (análisis estático de Terraform):" ;;
  esac
  echo
  grep -v '^#' "$archivo" || true
}

if [ "$solo_prompt" = true ]; then
  construir_prompt
  exit 0
fi

# --- Datos del entorno (no se imprimen) ---

command -v kubectl >/dev/null || error "falta kubectl"

if [ -z "${PROJECT_ID:-}" ]; then
  command -v gcloud >/dev/null || error "falta PROJECT_ID y no hay gcloud"
  PROJECT_ID="$(gcloud config get-value project 2>/dev/null || true)"
fi
[[ "${PROJECT_ID:-}" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || error "PROJECT_ID vacío o con formato inválido"

if [ -z "${LLM_IP:-}" ]; then
  command -v gcloud >/dev/null || error "falta LLM_IP y no hay gcloud"
  LLM_IP="$(gcloud compute instances describe "$VM" --zone "$ZONA" --project "$PROJECT_ID" \
    --format='value(networkInterfaces[0].networkIP)' 2>/dev/null || true)"
  [ -n "$LLM_IP" ] || error "no encontré la VM $VM: ¿está encendido el servidor (llm_server_enabled = true)?"
fi
[[ "$LLM_IP" =~ ^10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || error "LLM_IP debe ser una IP privada 10.x.x.x"

LLM_MODEL="${LLM_MODEL:-llama3.2:3b}"
[[ "$LLM_MODEL" =~ ^[a-z0-9][a-z0-9._:-]{0,63}$ ]] || error "LLM_MODEL con formato inválido"

POD_TIMEOUT="${POD_TIMEOUT:-600}"
[[ "$POD_TIMEOUT" =~ ^[0-9]+$ ]] || error "POD_TIMEOUT debe ser un número de segundos"

kc=(kubectl)
if [ -n "${KUBE_CONTEXT:-}" ]; then
  kc+=(--context "$KUBE_CONTEXT")
else
  contexto="$(kubectl config current-context 2>/dev/null || true)"
  case "$contexto" in
    *"$CLUSTER"*) ;;
    *) error "el contexto actual de kubectl no es el del clúster $CLUSTER (usa KUBE_CONTEXT o get-credentials)" ;;
  esac
fi

# Imagen: la copia firmada de python del simulacro, por digest (mismo armado
# que scripts/simulacro-render.sh). Binary Authorization en dev está en DRYRUN,
# pero se usa una imagen nuestra igual.
valor_imagen() {
  grep -E "^$1=" "$IMAGENES" | cut -d= -f2-
}
IMAGE_REPOSITORY="${IMAGE_REPOSITORY:-us-central1-docker.pkg.dev/$PROJECT_ID/bnt-common-images}"
origen="$(valor_imagen TRAFFIC_SOURCE)"
imagen="$IMAGE_REPOSITORY/$(valor_imagen TRAFFIC_NAME)@${origen##*@}"
[[ "$imagen" =~ ^[a-z0-9][a-z0-9./_-]*@sha256:[0-9a-f]{64}$ ]] || error "no pude armar la imagen desde app/drill/images.env"

cuenta_app="bnt-dev-app@$PROJECT_ID.iam.gserviceaccount.com"

# --- Pod temporal ---

pod="llm-explicar-$(date +%s)"
pod_creado=false

limpiar() {
  if [ "$pod_creado" = true ] && [ "$conservar" = false ]; then
    "${kc[@]}" -n "$ESPACIO" delete pod "$pod" --wait=false >/dev/null 2>&1 || true
  fi
}
trap limpiar EXIT

echo "== Preparando el pod temporal $pod en dev"

# Espacio y cuenta app/app con Workload Identity (el permiso
# iam.workloadIdentityUser ya lo da Terraform, stages/5-workloads/envs/dev/main.tf).
# Solo se crean si faltan: el espacio lo crea también el Build (app/demo) y la
# cuenta el simulacro, cada uno con sus etiquetas; un apply aquí se las quitaría.
# Si la cuenta ya existe, se comprueba que apunte a bnt-dev-app (sin imprimirla).
if ! "${kc[@]}" get namespace "$ESPACIO" >/dev/null 2>&1; then
  "${kc[@]}" create namespace "$ESPACIO" >/dev/null
fi
if "${kc[@]}" -n "$ESPACIO" get serviceaccount "$KSA" >/dev/null 2>&1; then
  anotada="$("${kc[@]}" -n "$ESPACIO" get serviceaccount "$KSA" \
    -o jsonpath='{.metadata.annotations.iam\.gke\.io/gcp-service-account}')"
  [ "$anotada" = "$cuenta_app" ] || error "la cuenta $ESPACIO/$KSA existe pero no apunta a la cuenta de la app de dev"
else
  "${kc[@]}" apply -f - >/dev/null <<YAML
apiVersion: v1
kind: ServiceAccount
metadata:
  name: $KSA
  namespace: $ESPACIO
  annotations:
    iam.gke.io/gcp-service-account: $cuenta_app
automountServiceAccountToken: false
YAML
fi

# Mismos controles que drill-traffic (app/drill/k8s/drill.yaml): usuario sin
# privilegios, raíz de solo lectura, sin capacidades. Duerme hasta que el
# script lo use y se borra al terminar; activeDeadlineSeconds lo mata si el
# script se interrumpe sin limpiar.
pod_creado=true
"${kc[@]}" apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $pod
  namespace: $ESPACIO
  labels:
    app: llm-explicar
spec:
  serviceAccountName: $KSA
  automountServiceAccountToken: false
  restartPolicy: Never
  activeDeadlineSeconds: 1800
  securityContext:
    runAsNonRoot: true
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: cliente
      image: $imagen
      command: ["sleep", "1800"]
      env:
        - name: PYTHONDONTWRITEBYTECODE
          value: "1"
        - name: HOME
          value: /tmp
      resources:
        requests:
          cpu: 250m
          memory: 256Mi
          ephemeral-storage: 100Mi
        limits:
          cpu: 250m
          memory: 256Mi
          ephemeral-storage: 100Mi
      securityContext:
        runAsUser: 65534
        runAsGroup: 65534
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: ["ALL"]
YAML

# Con el clúster sin nodos, Autopilot tarda unos minutos en dar uno. Con la VM
# del LLM encendida la cuota de SSD casi no deja margen: si no cabe un nodo
# nuevo, el pod se queda Pending.
if ! "${kc[@]}" -n "$ESPACIO" wait --for=condition=Ready "pod/$pod" --timeout="${POD_TIMEOUT}s" >/dev/null; then
  echo "El pod no quedó listo en ${POD_TIMEOUT} s. Revisa: kubectl -n $ESPACIO describe pod $pod" >&2
  echo "(si dice Pending por cuota, apaga algo o espera a que haya un nodo con lugar)" >&2
  exit 1
fi

# --- Dentro del pod ---
# Lee el token del LLM de Secret Manager con la identidad del pod y llama al
# modelo por la IP privada. El ID del proyecto lo toma del servidor de
# metadatos del pod. Argumentos: IP, modelo, tope de tokens (nada secreto).
# El prompt llega por la entrada estándar.
PY=$(
  cat <<'PYTHON'
import base64
import json
import sys
import time
import urllib.error
import urllib.request

ip, modelo, max_tokens = sys.argv[1], sys.argv[2], int(sys.argv[3])
prompt = sys.stdin.read()
METADATOS = "http://metadata.google.internal/computeMetadata/v1/"
SISTEMA = (
    "Eres un asistente de seguridad en la nube de un banco. Explica en español "
    "claro, para alguien que no es experto, el texto que te dan. Responde en "
    "tres partes: 1) Qué cambia o qué se detectó. 2) Riesgo (alto, medio o "
    "bajo) y por qué. 3) Qué revisar antes de aprobarlo. Máximo 12 líneas. No "
    "inventes recursos que no estén en el texto."
)


def salir(mensaje):
    print(f"error: {mensaje}", file=sys.stderr)
    sys.exit(1)


def metadato(ruta):
    req = urllib.request.Request(METADATOS + ruta, headers={"Metadata-Flavor": "Google"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return r.read().decode()


def con_reintentos(funcion, que):
    # Workload Identity puede tardar unos segundos en un pod recién creado.
    ultimo = None
    for _ in range(6):
        try:
            return funcion()
        except urllib.error.HTTPError as e:
            ultimo = f"HTTP {e.code}"
        except (urllib.error.URLError, OSError, KeyError, ValueError) as e:
            ultimo = type(e).__name__
        time.sleep(5)
    salir(f"{que}: {ultimo}")


def token_google():
    return json.loads(metadato("instance/service-accounts/default/token"))["access_token"]


def token_llm(proyecto, acceso):
    url = (
        "https://secretmanager.googleapis.com/v1/projects/"
        f"{proyecto}/secrets/bnt-dev-llm-token/versions/latest:access"
    )
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {acceso}"})
    with urllib.request.urlopen(req, timeout=20) as r:
        return base64.b64decode(json.load(r)["payload"]["data"]).decode().strip()


proyecto = con_reintentos(lambda: metadato("project/project-id"), "ID del proyecto")
acceso = con_reintentos(token_google, "token de Workload Identity")
llm_token = con_reintentos(lambda: token_llm(proyecto, acceso), "leer el token del LLM")
del acceso

cuerpo = json.dumps({
    "model": modelo,
    "system": SISTEMA,
    "prompt": prompt,
    "stream": True,
    "options": {"num_predict": max_tokens, "num_ctx": 4096, "temperature": 0.2},
}).encode()
req = urllib.request.Request(
    f"http://{ip}:11434/api/generate",
    data=cuerpo,
    headers={"Authorization": f"Bearer {llm_token}", "Content-Type": "application/json"},
)
del llm_token

inicio = time.monotonic()
final = None
try:
    # nginx corta a los 600 s (proxy_read_timeout).
    with urllib.request.urlopen(req, timeout=600) as r:
        for linea in r:
            if not linea.strip():
                continue
            parte = json.loads(linea)
            if "error" in parte:
                salir(f"Ollama: {parte['error']}")
            print(parte.get("response", ""), end="", flush=True)
            if parte.get("done"):
                final = parte
except urllib.error.HTTPError as e:
    if e.code == 401:
        salir("401: nginx rechazó el token del LLM")
    salir(f"el LLM respondió HTTP {e.code}")
except (urllib.error.URLError, OSError) as e:
    salir(f"no se pudo hablar con el LLM en {ip}:11434 ({type(e).__name__})")
reloj = time.monotonic() - inicio
print()

if not final:
    salir("la respuesta terminó sin el resumen final de Ollama")


def por_segundo(cuenta, duracion_ns):
    return cuenta / (duracion_ns / 1e9) if cuenta and duracion_ns else 0.0


print("\n== Métricas (las da Ollama; duraciones en segundos)")
print(f"modelo:              {final.get('model', modelo)}")
print(f"tokens de entrada:   {final.get('prompt_eval_count', 0)}"
      f" ({por_segundo(final.get('prompt_eval_count', 0), final.get('prompt_eval_duration', 0)):.1f} por segundo)")
print(f"tokens de respuesta: {final.get('eval_count', 0)}"
      f" ({por_segundo(final.get('eval_count', 0), final.get('eval_duration', 0)):.1f} por segundo)")
print(f"carga del modelo:    {final.get('load_duration', 0) / 1e9:.1f}")
print(f"total en Ollama:     {final.get('total_duration', 0) / 1e9:.1f}")
print(f"reloj desde el pod:  {reloj:.1f}")
PYTHON
)

echo "== Pidiendo la explicación al modelo $LLM_MODEL (IP privada de dev, puerto $PUERTO)"
echo
construir_prompt | "${kc[@]}" -n "$ESPACIO" exec -i "$pod" -c cliente -- \
  python3 -c "$PY" "$LLM_IP" "$LLM_MODEL" "$max_tokens"

if [ "$conservar" = true ]; then
  echo
  echo "Pod conservado: $pod (bórralo con kubectl -n $ESPACIO delete pod $pod)"
fi
