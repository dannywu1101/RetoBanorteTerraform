# Imagen de demostración: solo sirve para probar la cadena construir -> subir
# -> firmar -> desplegar (ADR 0012). No es una aplicación de Banorte.
#
# nginx-unprivileged corre sin root y escucha en el 8080.
FROM nginxinc/nginx-unprivileged:1.27-alpine

COPY index.html /usr/share/nginx/html/index.html

EXPOSE 8080
