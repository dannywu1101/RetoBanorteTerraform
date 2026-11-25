# Imagen de demostración: solo sirve para probar la cadena construir -> subir
# -> firmar -> desplegar (ADR 0012). No es una aplicación de Banorte.
#
# Base: nginx de Chainguard (Wolfi), sin root (UID 65532), escucha en el 8080,
# fijada por digest del índice multiplataforma. Se cambió el 25 nov 2026: la
# imagen nginx-unprivileged 1.30.6-alpine traía 4 críticas en nginx que
# `apk upgrade` no corrige (su nginx no viene de los repositorios de la imagen)
# y Trivy cortó tres Builds seguidos. Esta base, escaneada en local con Trivy
# 0.70.0, dio 0 críticas y 0 altas con arreglo.
FROM cgr.dev/chainguard/nginx@sha256:9debcc9767ac653c2b302d74d1ce157a445da8bbcc1f2d48993d02f68fb2e964

COPY index.html /usr/share/nginx/html/index.html

EXPOSE 8080
