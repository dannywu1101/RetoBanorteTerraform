# Imagen de demostración: solo sirve para probar la cadena construir -> subir
# -> firmar -> desplegar (ADR 0012). No es una aplicación de Banorte.
#
# nginx-unprivileged corre sin root y escucha en el 8080.
# Línea estable 1.30 sobre Alpine 3.24, fijada por digest (índice multiplataforma)
# para que la base no cambie sin un PR. La 1.27-alpine (Alpine 3.21.3) traía 3
# vulnerabilidades críticas con arreglo (brotli-libs y OpenSSL) y Trivy cortó el
# Build del 25 nov 2026.
FROM nginxinc/nginx-unprivileged:1.30.6-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03

# La imagen publicada va atrás de los paquetes corregidos (25 nov 2026: Trivy
# encontró 5 críticas en nginx 1.30.6 y brotli-libs 1.2.0, ya corregidas en los
# repositorios de nginx.org y de Alpine). Se actualizan los paquetes como root y
# se vuelve al usuario sin privilegios de la imagen (UID 101).
# Contra: la imagen puede cambiar entre Builds sin cambiar este archivo; Trivy
# y la firma por digest siguen controlando qué llega al clúster.
USER root
RUN apk upgrade --no-cache
USER 101

COPY index.html /usr/share/nginx/html/index.html

EXPOSE 8080
