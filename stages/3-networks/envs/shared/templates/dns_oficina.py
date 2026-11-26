"""Servidor DNS autoritativo mínimo de la oficina simulada (solo biblioteca estándar).

La VPC simulada no tiene NAT ni internet: no hay apt ni pip, así que el
servidor usa solo Python 3. Responde UDP y TCP en el puerto 53 para una zona:

  - nombre con registro, tipo A o ANY  -> respuesta con la IP
  - nombre con registro, otro tipo     -> NOERROR sin respuestas (NODATA)
  - nombre de la zona sin registro     -> NXDOMAIN
  - nombre fuera de la zona            -> REFUSED

Cada consulta se escribe en la salida estándar con el marcador
"DNS-OFICINA consulta=<nombre> tipo=<tipo> origen=<ip>"; systemd la manda al
diario y a la consola serie (StandardOutput=journal+console).

Uso:
  dns_oficina.py --bind 192.168.0.53 --zona oficina.bnt.internal \
      --registro host=192.168.0.10 --registro dns=192.168.0.53
"""
import argparse
import socket
import socketserver
import struct
import threading
from typing import Callable, Optional

TIPOS = {1: "A", 2: "NS", 5: "CNAME", 6: "SOA", 15: "MX", 16: "TXT", 28: "AAAA", 255: "ANY"}
TIPO_A = 1
TIPO_ANY = 255
TIPO_OPT = 41
CLASE_IN = 1
TTL = 60

RCODE_OK = 0
RCODE_FORMERR = 1
RCODE_NXDOMAIN = 3
RCODE_NOTIMP = 4
RCODE_REFUSED = 5

OPT_VACIO = b"\x00" + struct.pack(">HHIH", TIPO_OPT, 4096, 0, 0)


def leer_nombre(datos: bytes, pos: int) -> tuple[str, int]:
    """Lee un nombre sin compresión (las preguntas no la usan). Devuelve (nombre, posición siguiente)."""
    etiquetas = []
    while True:
        largo = datos[pos]
        pos += 1
        if largo == 0:
            return ".".join(etiquetas), pos
        if largo & 0xC0 or pos + largo > len(datos):
            raise ValueError("etiqueta inválida")
        etiquetas.append(datos[pos:pos + largo].decode("ascii", "replace"))
        pos += largo


def respuesta(consulta: bytes, fin_pregunta: int, rcode: int, respuestas: bytes, n_resp: int, edns: bool) -> bytes:
    """Arma la respuesta: copia id, RD y la pregunta tal cual llegó; activa QR, AA y RA.

    RA: Cloud DNS reenvía a la oficina como a un resolvedor y descarta las
    respuestas sin "recursión disponible" (comprobado en la prueba del 27 nov).
    """
    ident, flags = struct.unpack(">HH", consulta[:4])
    flags_resp = 0x8000 | 0x0400 | (flags & 0x0100) | 0x0080 | rcode
    cabecera = struct.pack(">HHHHHH", ident, flags_resp, 1, n_resp, 0, 1 if edns else 0)
    return cabecera + consulta[12:fin_pregunta] + respuestas + (OPT_VACIO if edns else b"")


def responder(
    paquete: bytes,
    zona: str,
    registros: dict[str, str],
    origen: str = "-",
    log: Callable[[str], None] = print,
) -> Optional[bytes]:
    """Devuelve la respuesta a una consulta, o None si el paquete no es una consulta válida."""
    if len(paquete) < 12:
        return None
    try:
        _, flags, qd, _, _, _ = struct.unpack(">HHHHHH", paquete[:12])
        if flags & 0x8000:
            return None  # es una respuesta, no una consulta
        nombre, pos = leer_nombre(paquete, 12)
        tipo, clase = struct.unpack(">HH", paquete[pos:pos + 4])
        fin = pos + 4
    except (ValueError, IndexError, struct.error):
        return None

    # EDNS0: Cloud DNS manda un OPT; se acepta y se devuelve vacío.
    edns = len(paquete) >= fin + 11 and paquete[fin] == 0 and struct.unpack(">H", paquete[fin + 1:fin + 3])[0] == TIPO_OPT

    log(f"DNS-OFICINA consulta={nombre} tipo={TIPOS.get(tipo, tipo)} origen={origen}")

    if qd != 1:
        return respuesta(paquete, fin, RCODE_FORMERR, b"", 0, edns)
    if (flags >> 11) & 0xF != 0:
        return respuesta(paquete, fin, RCODE_NOTIMP, b"", 0, edns)

    nombre_min = nombre.lower()
    zona_min = zona.lower().rstrip(".")
    if clase != CLASE_IN or not (nombre_min == zona_min or nombre_min.endswith("." + zona_min)):
        return respuesta(paquete, fin, RCODE_REFUSED, b"", 0, edns)

    etiqueta = nombre_min[: -len(zona_min) - 1] if nombre_min != zona_min else ""
    ip = registros.get(etiqueta)
    if ip is None and nombre_min != zona_min:
        return respuesta(paquete, fin, RCODE_NXDOMAIN, b"", 0, edns)
    if ip is not None and tipo in (TIPO_A, TIPO_ANY):
        rr = b"\xc0\x0c" + struct.pack(">HHIH", TIPO_A, CLASE_IN, TTL, 4) + socket.inet_aton(ip)
        return respuesta(paquete, fin, RCODE_OK, rr, 1, edns)
    # El nombre existe pero no con ese tipo (p. ej. AAAA): NODATA, nunca NXDOMAIN,
    # porque un NXDOMAIN se guarda en caché para todo el nombre y rompería el A.
    return respuesta(paquete, fin, RCODE_OK, b"", 0, edns)


def enmarcar_tcp(mensaje: bytes) -> bytes:
    return struct.pack(">H", len(mensaje)) + mensaje


def desenmarcar_tcp(marco: bytes) -> bytes:
    largo = struct.unpack(">H", marco[:2])[0]
    return marco[2:2 + largo]


def servir(ip: str, zona: str, registros: dict[str, str]) -> None:
    """Atiende UDP y TCP en ip:53 (la IP propia, no 0.0.0.0, para no chocar con otro resolvedor local)."""

    def log(linea: str) -> None:
        print(linea, flush=True)

    class Udp(socketserver.BaseRequestHandler):
        def handle(self) -> None:
            datos, sock = self.request
            resp = responder(datos, zona, registros, self.client_address[0], log)
            if resp is not None:
                sock.sendto(resp, self.client_address)  # siempre < 100 bytes

    class Tcp(socketserver.BaseRequestHandler):
        def handle(self) -> None:
            self.request.settimeout(5)
            try:
                cab = self.request.recv(2)
                if len(cab) < 2:
                    return
                largo = struct.unpack(">H", cab)[0]
                cuerpo = b""
                while len(cuerpo) < largo:
                    trozo = self.request.recv(largo - len(cuerpo))
                    if not trozo:
                        return
                    cuerpo += trozo
                resp = responder(cuerpo, zona, registros, self.client_address[0], log)
                if resp is not None:
                    self.request.sendall(enmarcar_tcp(resp))
            except OSError:
                return

    class ServidorUdp(socketserver.ThreadingUDPServer):
        allow_reuse_address = True

    class ServidorTcp(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    udp = ServidorUdp((ip, 53), Udp)
    tcp = ServidorTcp((ip, 53), Tcp)
    threading.Thread(target=tcp.serve_forever, daemon=True).start()
    log(f"DNS-OFICINA escuchando en {ip}:53 zona={zona} registros={registros}")
    udp.serve_forever()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("--bind", required=True, help="IP propia donde escuchar")
    parser.add_argument("--zona", required=True, help="zona sin punto final, p. ej. oficina.bnt.internal")
    parser.add_argument("--registro", action="append", default=[], help="etiqueta=IPv4 (se repite)")
    args = parser.parse_args()
    registros = dict(r.split("=", 1) for r in args.registro)
    servir(args.bind, args.zona, registros)


if __name__ == "__main__":
    main()
