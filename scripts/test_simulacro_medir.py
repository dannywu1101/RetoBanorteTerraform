"""Pruebas de scripts/simulacro_medir.py con datos ficticios.

Correr:  python3 -m unittest scripts/test_simulacro_medir.py -v
(solo biblioteca estándar; no toca GCP)
"""

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from typing import List, Optional

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import simulacro_medir as medir  # noqa: E402

T0 = datetime(2026, 12, 1, 18, 0, 0, tzinfo=timezone.utc)
CUT = T0 + timedelta(seconds=60)
STEP = 0.2  # una fila cada 200 ms, como el escritor


def at(offset_s: float) -> str:
    return (T0 + timedelta(seconds=offset_s)).isoformat()


class Scenario:
    """Arma en una carpeta temporal los archivos que juntaría el simulacro."""

    def __init__(self, folder: str) -> None:
        self.folder = folder

    def path(self, name: str) -> str:
        return os.path.join(self.folder, name)

    def writes(self, name: str, writer: str, offsets: List[float], results: Optional[List[str]] = None,
               log_delay: float = 0.01) -> str:
        results = results or ["ok"] * len(offsets)
        lines = [f"# writer={writer}"]
        seq = 1
        for offset, result in zip(offsets, results):
            lines.append(f"write,{at(offset + log_delay)},{writer},region,{seq},{at(offset)},{result},")
            if result != "err":
                seq += 1
        with open(self.path(name), "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
        return self.path(name)

    def promoted(self, writer: str, offsets: List[float], keep_seq: List[int]) -> str:
        lines = ["writer,seq,client_ts,region"]
        for seq, offset in enumerate(offsets, start=1):
            if seq in keep_seq:
                lines.append(f"{writer},{seq},{at(offset)},us-central1")
        with open(self.path("promoted.csv"), "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
        return self.path("promoted.csv")

    def requests(self, name: str, region: str, rows: List[tuple]) -> str:
        lines = [f"# traffic region={region}"]
        lines += [f"req,{at(offset)},{region},{code:03d},0.010," for offset, code in rows]
        with open(self.path(name), "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
        return self.path(name)


def offsets_until(end_s: float) -> List[float]:
    count = int(round(end_s / STEP))
    return [round(i * STEP, 3) for i in range(1, count + 1)]


def run(args: List[str]) -> tuple:
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = medir.run(args)
    return code, out.getvalue(), err.getvalue()


class SimulacroMedirTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.s = Scenario(self._tmp.name)
        # Escritor de us-central1: filas hasta 2 s después del corte (el corte
        # no detiene al escritor al instante).
        self.write_offsets = offsets_until(62.0)
        self.central_requests = self.s.requests(
            "traffic-usc1.log", "us-central1",
            [(t, 200) for t in offsets_until(60.0)] + [(t, 0) for t in [60.2, 60.4]],
        )

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def base_args(self, promoted: str, dr_requests: str) -> List[str]:
        return [
            "--cut", CUT.isoformat(),
            "--writes", self.s.writes("writes-usc1.log", "usc1", self.write_offsets),
            "--promoted", promoted,
            "--requests", self.central_requests, dr_requests,
            "--window-s", "300",
            "--json", self.s.path("resultado.json"),
        ]

    def dr_requests(self, first_ok_s: Optional[float]) -> str:
        rows = []
        for t in [60 + i for i in range(0, 300)]:
            code = 200 if first_ok_s is not None and t >= 60 + first_ok_s else 503
            rows.append((t, code))
        return self.s.requests("traffic-use4.log", "us-east4", rows)

    def result(self) -> dict:
        with open(self.s.path("resultado.json"), encoding="utf-8") as handle:
            return json.load(handle)

    def test_sin_perdida_y_recuperacion(self) -> None:
        # Arrange: la réplica tiene todo lo confirmado hasta el corte (300 filas).
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 301)))
        # Act
        code, out, _ = run(self.base_args(promoted, self.dr_requests(first_ok_s=120)))
        # Assert
        self.assertEqual(code, medir.EXIT_OK)
        r = self.result()
        self.assertEqual(r["rpo"]["confirmadas_antes_del_corte"], 300)
        self.assertEqual(r["rpo"]["perdidas"], 0)
        self.assertEqual(r["rpo"]["rpo_segundos"], 0.0)
        self.assertEqual(r["rpo"]["confirmadas_despues_del_corte"], 10)
        self.assertEqual(r["app"]["rto_app_segundos"], 120.0)
        # 120 de 300 solicitudes de DR fallaron (las de los 2 primeros minutos).
        self.assertEqual(r["app"]["fallidas_pct"], 40.0)
        self.assertEqual(r["app"]["antes_del_corte_fallidas"], 0)
        self.assertIn("RPO                         : SIN VALIDAR", out)

    def test_con_perdida(self) -> None:
        # Arrange: la réplica se quedó 3 s atrás: llegó hasta el seq 285
        # (57.0 s); se pierden 286..300 (57.2 s a 60.0 s).
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 286)))
        # Act
        code, out, _ = run(self.base_args(promoted, self.dr_requests(first_ok_s=45)))
        # Assert
        self.assertEqual(code, medir.EXIT_OK)
        r = self.result()["rpo"]
        self.assertEqual(r["perdidas"], 15)
        self.assertEqual(r["perdidas_seq"], ["286-300"])
        self.assertEqual(r["rpo_segundos"], 3.0)  # de 57.0 s a 60.0 s
        self.assertEqual(r["huecos_fuera_del_final"], 0)
        self.assertIn("perdidas en la promovida    : 15 ['286-300']", out)

    def test_sin_recuperacion(self) -> None:
        # Arrange: la app de DR nunca contestó 2xx.
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 301)))
        # Act
        code, out, err = run(self.base_args(promoted, self.dr_requests(first_ok_s=None)))
        # Assert
        self.assertEqual(code, medir.EXIT_NOT_RECOVERED)
        r = self.result()["app"]
        self.assertIsNone(r["rto_app_segundos"])
        self.assertEqual(r["fallidas_pct"], 100.0)
        self.assertIn("SIN RECUPERACIÓN", out)
        self.assertIn("SIN RECUPERACIÓN", err)

    def test_congelamiento_filtrado_invalida_el_rpo(self) -> None:
        # Arrange: la réplica tiene filas hasta 62 s, pero la operación que la
        # congela terminó a los 61 s: siguió replicando.
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 311)))
        args = self.base_args(promoted, self.dr_requests(first_ok_s=30))
        args += ["--freeze-end", (T0 + timedelta(seconds=61)).isoformat()]
        # Act
        code, out, _ = run(args)
        # Assert
        self.assertEqual(code, medir.EXIT_OK)
        r = self.result()["rpo"]
        self.assertEqual(r["filtradas_tras_congelar"], 5)  # 61.2 .. 62.0 s
        self.assertFalse(r["rpo_valido"])
        self.assertIn("RPO                         : NO VÁLIDO", out)
        self.assertNotIn("RPO                         : 0.0 s (cumple", out)

    def test_congelamiento_correcto(self) -> None:
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 301)))
        args = self.base_args(promoted, self.dr_requests(first_ok_s=30))
        args += ["--freeze-end", (T0 + timedelta(seconds=61)).isoformat()]
        _, out, _ = run(args)
        self.assertTrue(self.result()["rpo"]["rpo_valido"])
        self.assertIn("RPO                         : 0.0 s (cumple", out)

    def test_hueco_en_medio_se_reporta(self) -> None:
        # Arrange: falta el seq 100 pero están los siguientes (no debería pasar).
        keep = [n for n in range(1, 301) if n != 100]
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=keep)
        # Act
        run(self.base_args(promoted, self.dr_requests(first_ok_s=30)))
        # Assert
        r = self.result()["rpo"]
        self.assertEqual(r["perdidas"], 1)
        self.assertEqual(r["huecos_fuera_del_final"], 1)

    def test_reintentos_y_dup_cuentan_una_vez(self) -> None:
        # Arrange: el seq 1 falla, se reintenta y vuelve como dup (sí se había guardado).
        writes = self.s.writes("writes-usc1.log", "usc1", [1.0, 1.2, 1.4], results=["err", "dup", "ok"])
        promoted = self.s.promoted("usc1", [1.0, 1.4], keep_seq=[1, 2])
        args = ["--cut", CUT.isoformat(), "--writes", writes, "--promoted", promoted,
                "--requests", self.central_requests, self.dr_requests(first_ok_s=5),
                "--json", self.s.path("resultado.json")]
        # Act
        code, _, _ = run(args)
        # Assert
        self.assertEqual(code, medir.EXIT_OK)
        r = self.result()["rpo"]
        self.assertEqual(r["confirmadas_antes_del_corte"], 2)
        self.assertEqual(r["perdidas"], 0)

    def test_rto_de_datos_sin_escritura_en_dr(self) -> None:
        # Arrange: la app volvió pero el escritor de DR nunca confirmó nada.
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 301)))
        dr_writes = self.s.writes("writes-use4.log", "use4", [70.0, 71.0], results=["err", "err"])
        args = self.base_args(promoted, self.dr_requests(first_ok_s=30)) + ["--dr-writes", dr_writes]
        # Act
        code, out, _ = run(args)
        # Assert
        self.assertEqual(code, medir.EXIT_NOT_RECOVERED)
        self.assertIsNone(self.result()["datos_dr"]["rto_datos_segundos"])
        self.assertIn("datos (primer INSERT en DR) : None s (SIN RECUPERACIÓN)", out)

    def test_rto_de_datos(self) -> None:
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=list(range(1, 301)))
        dr_writes = self.s.writes("writes-use4.log", "use4", [70.0, 95.0], results=["err", "ok"], log_delay=0.0)
        args = self.base_args(promoted, self.dr_requests(first_ok_s=30)) + ["--dr-writes", dr_writes]
        code, _, _ = run(args)
        self.assertEqual(code, medir.EXIT_OK)
        self.assertEqual(self.result()["datos_dr"]["rto_datos_segundos"], 35.0)

    def test_hora_sin_zona_es_error(self) -> None:
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=[1])
        args = self.base_args(promoted, self.dr_requests(first_ok_s=1))
        args[1] = "2026-12-01T18:01:00"
        code, _, err = run(args)
        self.assertEqual(code, medir.EXIT_BAD_INPUT)
        self.assertIn("zona horaria", err)

    def test_acepta_z(self) -> None:
        self.assertEqual(medir.parse_ts("2026-12-01T18:00:00Z", "x"), T0)

    def test_acepta_formato_de_postgres(self) -> None:
        self.assertEqual(medir.parse_ts("2026-12-01 18:00:00.000000+00", "x"), T0)
        self.assertEqual(medir.parse_ts("2026-12-01 18:00:00.5+00", "x"), T0 + timedelta(seconds=0.5))

    def test_corte_antes_de_toda_escritura_es_error(self) -> None:
        promoted = self.s.promoted("usc1", self.write_offsets, keep_seq=[1])
        args = self.base_args(promoted, self.dr_requests(first_ok_s=1))
        args[1] = T0.isoformat()
        code, _, err = run(args)
        self.assertEqual(code, medir.EXIT_BAD_INPUT)
        self.assertIn("ninguna fila confirmada", err)


if __name__ == "__main__":
    unittest.main()
