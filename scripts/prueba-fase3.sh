#!/usr/bin/env bash
# Prueba de la Fase 3 en dev (Memorystore, Cloud Run y balanceador interno),
# desde un pod temporal app/app con Workload Identity. Solo lee de la nube y
# crea un pod que se borra al terminar. No imprime contraseñas ni tokens.
#
# Uso (desde gcp-datacenter, con las credenciales de kubectl de dev):
#   PROJECT_ID=<proyecto> ./scripts/prueba-fase3.sh
# Requisitos: redis_enabled = true, run_image_digest y, para el balanceador,
# ilb_enabled = true en stages/5-workloads/envs/dev.
set -euo pipefail

: "${PROJECT_ID:?Falta PROJECT_ID}"
REGION="${REGION:-us-central1}"
ESPACIO="app"
KSA="app"
IMAGEN="${IMAGEN:-docker.io/library/redis:7.4-alpine}"
pod="prueba-fase3-$(date +%s)"
kc=(kubectl)

limpiar() { "${kc[@]}" -n "$ESPACIO" delete pod "$pod" --wait=false >/dev/null 2>&1 || true; }
trap limpiar EXIT

echo "== Datos de la nube (sin secretos)"
redis_host="$(gcloud redis instances describe bnt-dev-app-redis --region "$REGION" --project "$PROJECT_ID" --format='value(host)')"
redis_port="$(gcloud redis instances describe bnt-dev-app-redis --region "$REGION" --project "$PROJECT_ID" --format='value(port)')"
redis_tls="$(gcloud redis instances describe bnt-dev-app-redis --region "$REGION" --project "$PROJECT_ID" --format='value(transitEncryptionMode)')"
ca="$(gcloud redis instances describe bnt-dev-app-redis --region "$REGION" --project "$PROJECT_ID" --format='value(serverCaCerts[0].cert)')"
secreto="$(gcloud secrets list --project "$PROJECT_ID" --filter='name~redis.*auth' --format='value(name.basename())' | head -1)"
run_url="$(gcloud run services describe bnt-dev-run-demo --region "$REGION" --project "$PROJECT_ID" --format='value(status.url)' 2>/dev/null || true)"
ilb_ip="$(gcloud compute forwarding-rules list --project "$PROJECT_ID" --filter='name~ilb' --format='value(IPAddress)' | head -1)"
echo "Redis: puerto $redis_port, cifrado en tránsito $redis_tls, secreto $secreto"
echo "Cloud Run: ${run_url:-no existe}"
echo "Balanceador interno: ${ilb_ip:+IP privada $ilb_ip}${ilb_ip:-no existe}"

"${kc[@]}" apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: $pod
  namespace: $ESPACIO
  labels:
    app: prueba-fase3
spec:
  serviceAccountName: $KSA
  automountServiceAccountToken: false
  restartPolicy: Never
  activeDeadlineSeconds: 900
  securityContext:
    runAsNonRoot: true
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: cliente
      image: $IMAGEN
      command: ["sleep", "900"]
      resources:
        requests: {cpu: 250m, memory: 256Mi, ephemeral-storage: 100Mi}
        limits: {cpu: 250m, memory: 256Mi, ephemeral-storage: 100Mi}
      securityContext:
        runAsUser: 999
        runAsGroup: 999
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: ["ALL"]
      volumeMounts:
        - {name: tmp, mountPath: /tmp}
  volumes:
    - name: tmp
      emptyDir: {}
YAML
"${kc[@]}" -n "$ESPACIO" wait --for=condition=Ready "pod/$pod" --timeout=300s >/dev/null
ex() { "${kc[@]}" -n "$ESPACIO" exec -i "$pod" -- sh -c "$1"; }

printf '%s\n' "$ca" | "${kc[@]}" -n "$ESPACIO" exec -i "$pod" -- sh -c 'cat > /tmp/ca.pem'

# Contraseña: el pod la lee de Secret Manager con su identidad (Workload
# Identity de app/app -> bnt-dev-app). Nunca sale del pod.
ex "
set -e
md=http://metadata.google.internal/computeMetadata/v1
tok=\$(wget -qO- --header 'Metadata-Flavor: Google' \$md/instance/service-accounts/default/token | tr -d '\\n' | sed 's/.*\"access_token\":\"\\([^\"]*\\)\".*/\\1/')
wget -qO- --header \"Authorization: Bearer \$tok\" https://secretmanager.googleapis.com/v1/projects/$PROJECT_ID/secrets/$secreto/versions/latest:access \
  | tr -d '\\n' | sed 's/.*\"data\": *\"\\([^\"]*\\)\".*/\\1/' | base64 -d > /tmp/redis.pass
echo \"contraseña leída de Secret Manager: \$(wc -c < /tmp/redis.pass) bytes\"
"

echo "== Redis"
echo "-- 1. TLS + contraseña (debe responder PONG, OK, hola)"
ex "REDISCLI_AUTH=\$(cat /tmp/redis.pass) redis-cli --tls --cacert /tmp/ca.pem -h $redis_host -p $redis_port PING; REDISCLI_AUTH=\$(cat /tmp/redis.pass) redis-cli --tls --cacert /tmp/ca.pem -h $redis_host -p $redis_port SET ensayo hola; REDISCLI_AUTH=\$(cat /tmp/redis.pass) redis-cli --tls --cacert /tmp/ca.pem -h $redis_host -p $redis_port GET ensayo"
echo "-- 2. TLS sin contraseña (debe rechazar: NOAUTH)"
ex "redis-cli --tls --cacert /tmp/ca.pem -h $redis_host -p $redis_port PING 2>&1 || true"
echo "-- 3. TLS con contraseña falsa (debe rechazar)"
ex "REDISCLI_AUTH=falsa redis-cli --tls --cacert /tmp/ca.pem -h $redis_host -p $redis_port PING 2>&1 || true"
echo "-- 4. Sin TLS (debe fallar la conexión)"
ex "timeout 5 redis-cli -h $redis_host -p $redis_port PING 2>&1 || echo 'sin respuesta / rechazada'"

if [ -n "$run_url" ]; then
  echo "== Cloud Run (privado: solo con token de la cuenta de la app)"
  ex "
  md=http://metadata.google.internal/computeMetadata/v1
  idt=\$(wget -qO- --header 'Metadata-Flavor: Google' \"\$md/instance/service-accounts/default/identity?audience=$run_url\")
  echo -n 'con token: '; wget -S -qO /dev/null --header \"Authorization: Bearer \$idt\" $run_url/ 2>&1 | grep -m1 'HTTP/' || true
  echo -n 'sin token: '; wget -S -qO /dev/null $run_url/ 2>&1 | grep -m1 'HTTP/\|error' || true
  "
fi
if [ -n "$ilb_ip" ] && [ -n "$run_url" ]; then
  echo "== Balanceador interno (IP privada, HTTP)"
  ex "
  md=http://metadata.google.internal/computeMetadata/v1
  idt=\$(wget -qO- --header 'Metadata-Flavor: Google' \"\$md/instance/service-accounts/default/identity?audience=$run_url\")
  echo -n 'con token: '; wget -S -qO /dev/null --header \"Authorization: Bearer \$idt\" http://$ilb_ip/ 2>&1 | grep -m1 'HTTP/' || true
  echo -n 'sin token: '; wget -S -qO /dev/null http://$ilb_ip/ 2>&1 | grep -m1 'HTTP/\|error' || true
  "
fi
echo "== Fin $(date -u +%FT%TZ)"
