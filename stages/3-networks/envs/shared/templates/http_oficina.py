"""Host de prueba de la oficina simulada: responde un cuerpo fijo por HTTP (solo biblioteca estándar).

Cada petición se escribe con el marcador "HOST-OFICINA origen=<ip> ruta=<ruta>"
(systemd la manda al diario y a la consola serie).

Uso: http_oficina.py --bind 192.168.0.10 --puerto 80 --cuerpo "hola desde la oficina simulada"
"""
import argparse
from http.server import BaseHTTPRequestHandler, HTTPServer


def crear_manejador(cuerpo: str) -> type:
    datos = (cuerpo + "\n").encode()

    class Manejador(BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(datos)))
            self.end_headers()
            self.wfile.write(datos)

        def log_message(self, formato: str, *args) -> None:
            print(f"HOST-OFICINA origen={self.client_address[0]} ruta={self.path}", flush=True)

    return Manejador


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", required=True)
    parser.add_argument("--puerto", type=int, default=80)
    parser.add_argument("--cuerpo", required=True)
    args = parser.parse_args()
    print(f"HOST-OFICINA escuchando en {args.bind}:{args.puerto}", flush=True)
    HTTPServer((args.bind, args.puerto), crear_manejador(args.cuerpo)).serve_forever()


if __name__ == "__main__":
    main()
