"""Pruebas del servidor DNS de la oficina simulada.

Correr desde la raíz del repositorio (con -I, igual que los demás scripts):
  python3 -I -m unittest discover -s stages/3-networks/envs/shared/templates -p 'test_dns_oficina.py'
"""
import struct
import unittest

import dns_oficina as d

ZONA = "oficina.bnt.internal"
REGISTROS = {"host": "192.168.0.10", "dns": "192.168.0.53"}
OPT_VACIO = b"\x00" + struct.pack(">HHIH", 41, 4096, 0, 0)


def consulta(nombre, tipo=1, ident=0x1234, edns=False, flags=0x0100):
    """Arma un paquete de consulta DNS (una pregunta, clase IN)."""
    etiquetas = b"".join(bytes([len(e)]) + e.encode() for e in nombre.rstrip(".").split("."))
    pregunta = etiquetas + b"\x00" + struct.pack(">HH", tipo, 1)
    adicional = OPT_VACIO if edns else b""
    cabecera = struct.pack(">HHHHHH", ident, flags, 1, 0, 0, 1 if edns else 0)
    return cabecera + pregunta + adicional


def cabecera(resp):
    return struct.unpack(">HHHHHH", resp[:12])


def rcode(resp):
    return cabecera(resp)[1] & 0xF


class PruebasResponder(unittest.TestCase):
    def setUp(self):
        self.lineas = []

    def responder(self, paquete, origen="10.30.0.5"):
        return d.responder(paquete, ZONA, REGISTROS, origen, self.lineas.append)

    def test_responde_a_con_la_ip_del_registro(self):
        resp = self.responder(consulta("host.oficina.bnt.internal"))
        ident, flags, qd, an, _, _ = cabecera(resp)
        self.assertEqual(ident, 0x1234)
        self.assertTrue(flags & 0x8000, "debe ser respuesta")
        self.assertTrue(flags & 0x0400, "debe ser autoritativa (AA)")
        self.assertEqual(rcode(resp), 0)
        self.assertEqual((qd, an), (1, 1))
        self.assertEqual(resp[-4:], bytes([192, 168, 0, 10]))

    def test_responde_la_ip_del_dns(self):
        resp = self.responder(consulta("dns.oficina.bnt.internal."))
        self.assertEqual(resp[-4:], bytes([192, 168, 0, 53]))

    def test_nombre_en_mayusculas_y_pregunta_igual_a_la_recibida(self):
        paquete = consulta("HOST.Oficina.BNT.internal")
        resp = self.responder(paquete)
        self.assertEqual(cabecera(resp)[3], 1)
        # La pregunta se devuelve tal cual llegó (misma capitalización).
        self.assertEqual(resp[12:len(paquete)], paquete[12:])

    def test_nombre_inexistente_en_la_zona_es_nxdomain(self):
        resp = self.responder(consulta("noexiste.oficina.bnt.internal"))
        self.assertEqual(rcode(resp), 3)
        self.assertEqual(cabecera(resp)[3], 0)
        self.assertTrue(cabecera(resp)[1] & 0x0400)

    def test_aaaa_de_nombre_existente_es_nodata_no_nxdomain(self):
        resp = self.responder(consulta("host.oficina.bnt.internal", tipo=28))
        self.assertEqual(rcode(resp), 0)
        self.assertEqual(cabecera(resp)[3], 0)

    def test_nombre_fuera_de_la_zona_es_refused(self):
        resp = self.responder(consulta("www.google.com"))
        self.assertEqual(rcode(resp), 5)

    def test_sufijo_parecido_no_cuenta_como_la_zona(self):
        resp = self.responder(consulta("host.otraoficina.bnt.internal"))
        self.assertEqual(rcode(resp), 5)

    def test_acepta_edns0_y_lo_devuelve(self):
        resp = self.responder(consulta("host.oficina.bnt.internal", edns=True))
        _, _, _, an, _, ar = cabecera(resp)
        self.assertEqual((rcode(resp), an, ar), (0, 1, 1))
        self.assertTrue(resp.endswith(OPT_VACIO))

    def test_anuncia_recursion_disponible_ra(self):
        # Cloud DNS reenvía a la oficina como a un resolvedor: descarta las
        # respuestas sin RA (visto el 27 nov: las consultas llegaban y la VM de
        # dev no resolvía). El servidor solo "resuelve" su zona, pero debe
        # contestar con RA como lo haría el DNS de la oficina.
        for nombre in ("host.oficina.bnt.internal", "noexiste.oficina.bnt.internal"):
            resp = self.responder(consulta(nombre, edns=True))
            self.assertTrue(cabecera(resp)[1] & 0x0080, f"{nombre}: debe llevar RA")

    def test_conserva_rd_de_la_consulta(self):
        resp = self.responder(consulta("host.oficina.bnt.internal", flags=0x0100))
        self.assertTrue(cabecera(resp)[1] & 0x0100)

    def test_paquete_corrupto_no_responde(self):
        self.assertIsNone(self.responder(b"\x00\x01"))
        self.assertIsNone(self.responder(consulta("host.oficina.bnt.internal")[:15]))

    def test_registra_cada_consulta_con_el_marcador(self):
        self.responder(consulta("host.oficina.bnt.internal"), origen="35.199.192.7")
        self.responder(consulta("www.google.com", tipo=28), origen="10.0.0.1")
        self.assertEqual(
            self.lineas,
            [
                "DNS-OFICINA consulta=host.oficina.bnt.internal tipo=A origen=35.199.192.7",
                "DNS-OFICINA consulta=www.google.com tipo=AAAA origen=10.0.0.1",
            ],
        )

    def test_tcp_enmarca_con_longitud(self):
        paquete = consulta("host.oficina.bnt.internal")
        marco = struct.pack(">H", len(paquete)) + paquete
        self.assertEqual(d.desenmarcar_tcp(marco), paquete)
        self.assertEqual(d.enmarcar_tcp(b"abc"), b"\x00\x03abc")


if __name__ == "__main__":
    unittest.main()
