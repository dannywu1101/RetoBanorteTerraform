#!/usr/bin/env python3
"""Mide RPO, RTO y solicitudes fallidas del simulacro de DR con carga.

Lo usa docs/runbooks/simulacro-dr-con-carga.md al terminar el simulacro, con los
archivos que junta scripts/simulacro-exportar.sh. Solo lee archivos locales: no
toca GCP ni ningún clúster.

Entradas
  --cut          hora del corte (ISO 8601 con zona, p. ej. 2026-12-01T18:00:00+00:00)
  --writes       registro del escritor de us-central1 (salida de app/drill/writer.sh)
  --promoted     CSV de la base promovida: writer,seq,client_ts,region
  --requests     registros del generador de tráfico (uno o más; app/drill/traffic.py)
  --dr-writes    (opcional) registro del escritor de us-east4, para el RTO de datos
  --dr-region    región de DR (por defecto us-east4)
  --window-s     segundos de la ventana desde el corte (por defecto: hasta la
                 última solicitud registrada)
  --freeze-end   (opcional) endTime de la operación que deshabilitó la
                 replicación. Si la promovida tiene filas de us-central1 posteriores,
                 la réplica NO se congeló y el RPO medido no vale (rpo_valido=false)
  --json         (opcional) escribe el resultado también en JSON

Definiciones
  RPO (filas)    filas que el escritor vio confirmadas (ok o dup) con hora de
                 fila <= corte y que NO están en la base promovida.
  RPO (s)        de la última fila conservada antes del primer hueco a la última
                 fila perdida. 0 si no se perdió nada.
  RTO app        del corte a la primera solicitud 2xx medida en la región de DR.
  RTO datos      del corte al primer INSERT confirmado por el escritor de DR.
  Fallidas (%)   en la ventana [corte, corte + window-s], vista de un cliente
                 que cambia de región justo en el corte (lo más favorable): antes
                 del corte cuentan las solicitudes de us-central1; desde el
                 corte, las de DR. Fallida = código distinto de 2xx.

Salida: 0 si hubo recuperación; 2 si la app (o los datos, si se dio
--dr-writes) no volvió dentro de lo registrado; 1 si los archivos no sirven.
"""

import argparse
import csv
import json
import re
import sys
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Dict, Iterable, List, Optional, Tuple

EXIT_OK = 0
EXIT_BAD_INPUT = 1
EXIT_NOT_RECOVERED = 2

RPO_GOAL_S = 15 * 60  # CLAUDE.md, objetivo 3
RTO_GOAL_S = 4 * 60 * 60

CONFIRMED = ("ok", "dup")


class InputError(Exception):
    """Un archivo de entrada no tiene el formato esperado."""


@dataclass(frozen=True)
class Write:
    log_ts: datetime
    writer: str
    seq: int
    row_ts: Optional[datetime]
    result: str


@dataclass(frozen=True)
class Request:
    ts: datetime
    region: str
    code: int


def parse_ts(raw: str, where: str) -> datetime:
    text = raw.strip()
    if text.endswith("Z"):  # Python 3.9 no acepta la Z en fromisoformat
        text = text[:-1] + "+00:00"
    elif re.search(r"[+-]\d{2}$", text):  # así imprime PostgreSQL la zona: +00
        text += ":00"
    # PostgreSQL quita los ceros finales de los microsegundos (.38188) y
    # Python 3.9 solo acepta 3 o 6 dígitos: se completa a 6.
    text = re.sub(r"\.(\d{1,6})(?=[+-]\d{2}:\d{2}$)", lambda m: "." + m.group(1).ljust(6, "0"), text)
    try:
        value = datetime.fromisoformat(text)
    except ValueError as exc:
        raise InputError(f"{where}: hora inválida {raw!r}") from exc
    if value.tzinfo is None:
        raise InputError(f"{where}: la hora {raw!r} no trae zona horaria")
    return value


def data_lines(path: str) -> Iterable[Tuple[int, List[str]]]:
    """Filas CSV sin comentarios (#) ni líneas vacías; ignora otras salidas."""
    with open(path, newline="", encoding="utf-8") as handle:
        for number, row in enumerate(csv.reader(handle), start=1):
            if not row or row[0].startswith("#"):
                continue
            yield number, row


def read_writes(path: str) -> List[Write]:
    writes = []
    for number, row in data_lines(path):
        if row[0] != "write":
            continue  # líneas de otros contenedores si el registro viene mezclado
        if len(row) < 7:
            raise InputError(f"{path}:{number}: línea de escritura incompleta")
        where = f"{path}:{number}"
        try:
            seq = int(row[4])
        except ValueError as exc:
            raise InputError(f"{where}: seq inválido {row[4]!r}") from exc
        row_ts = parse_ts(row[5], where) if row[5] else None
        writes.append(Write(parse_ts(row[1], where), row[2], seq, row_ts, row[6]))
    if not writes:
        raise InputError(f"{path}: no tiene líneas 'write'")
    return writes


def read_promoted(path: str) -> Dict[Tuple[str, int], datetime]:
    rows = {}
    for number, row in data_lines(path):
        if row[0] == "writer":
            continue  # encabezado
        if len(row) < 3:
            raise InputError(f"{path}:{number}: se esperaba writer,seq,client_ts")
        try:
            key = (row[0], int(row[1]))
        except ValueError as exc:
            raise InputError(f"{path}:{number}: seq inválido {row[1]!r}") from exc
        rows[key] = parse_ts(row[2], f"{path}:{number}")
    return rows


def read_requests(paths: List[str]) -> List[Request]:
    requests = []
    for path in paths:
        for number, row in data_lines(path):
            if row[0] != "req":
                continue
            if len(row) < 4:
                raise InputError(f"{path}:{number}: línea de solicitud incompleta")
            try:
                code = int(row[3])
            except ValueError as exc:
                raise InputError(f"{path}:{number}: código inválido {row[3]!r}") from exc
            requests.append(Request(parse_ts(row[1], f"{path}:{number}"), row[2], code))
    if not requests:
        raise InputError("los registros de tráfico no tienen líneas 'req'")
    return sorted(requests, key=lambda r: r.ts)


def is_ok(code: int) -> bool:
    return 200 <= code < 300


def seconds(later: datetime, earlier: datetime) -> float:
    return round((later - earlier).total_seconds(), 3)


def ranges(numbers: List[int]) -> List[str]:
    """[3,4,5,9] -> ['3-5', '9']: lista corta de los seq perdidos."""
    out: List[str] = []
    for n in sorted(numbers):
        if out and int(out[-1].split("-")[-1]) == n - 1:
            out[-1] = f"{out[-1].split('-')[0]}-{n}"
        else:
            out.append(str(n))
    return out


def measure_rpo(writes: List[Write], promoted: Dict[Tuple[str, int], datetime], cut: datetime,
                freeze_end: Optional[datetime] = None) -> dict:
    confirmed: Dict[Tuple[str, int], datetime] = {}
    for w in writes:
        if w.result in CONFIRMED and w.row_ts is not None:
            confirmed.setdefault((w.writer, w.seq), w.row_ts)

    before = {k: ts for k, ts in confirmed.items() if ts <= cut}
    after = {k: ts for k, ts in confirmed.items() if ts > cut}
    if not before:
        raise InputError("ninguna fila confirmada antes del corte: ¿el corte o el registro están mal?")

    lost = sorted((k for k in before if k not in promoted), key=lambda k: before[k])
    kept = [k for k in before if k in promoted]

    rpo_s = 0.0
    if lost:
        first_lost_ts = before[lost[0]]
        prefix = [before[k] for k in kept if before[k] < first_lost_ts]
        start = max(prefix) if prefix else first_lost_ts
        rpo_s = seconds(before[lost[-1]], start)

    # Filas perdidas que NO están al final (huecos): la replicación es en orden,
    # así que un hueco seguido de filas conservadas es una anomalía a revisar.
    last_kept_ts = max((before[k] for k in kept), default=None)
    holes = [k for k in lost if last_kept_ts is not None and before[k] < last_kept_ts]

    primary_writers = {k[0] for k in confirmed}
    unconfirmed = sorted(k for k in promoted if k[0] in primary_writers and k not in confirmed)

    # Si la réplica tiene filas de us-central1 escritas DESPUÉS de que terminó
    # la operación que la congela, la replicación no se detuvo: el RPO medido
    # sale optimista y no vale (ver la sección 2 del runbook).
    leaked = None
    if freeze_end is not None:
        leaked = sum(1 for k, ts in promoted.items() if k[0] in primary_writers and ts > freeze_end)

    return {
        "confirmadas_antes_del_corte": len(before),
        "conservadas": len(kept),
        "perdidas": len(lost),
        "perdidas_seq": ranges([k[1] for k in lost]),
        "rpo_segundos": rpo_s,
        "huecos_fuera_del_final": len(holes),
        "confirmadas_despues_del_corte": len(after),
        "despues_del_corte_presentes": sum(1 for k in after if k in promoted),
        "en_promovida_sin_confirmacion": len(unconfirmed),
        "filtradas_tras_congelar": leaked,
        "rpo_valido": None if leaked is None else leaked == 0,
    }


def measure_app(requests: List[Request], cut: datetime, dr_region: str, window_s: Optional[float]) -> dict:
    after_cut = [r for r in requests if r.ts >= cut]
    end = after_cut[-1].ts if after_cut else cut
    if window_s is not None:
        end = cut + timedelta(seconds=window_s)

    first_ok = next((r for r in after_cut if r.region == dr_region and is_ok(r.code)), None)
    rto_s = seconds(first_ok.ts, cut) if first_ok and first_ok.ts <= end else None

    window = [r for r in after_cut if r.region == dr_region and r.ts <= end]
    failed = sum(1 for r in window if not is_ok(r.code))
    baseline = [r for r in requests if r.ts < cut and r.region != dr_region]
    baseline_failed = sum(1 for r in baseline if not is_ok(r.code))

    return {
        "rto_app_segundos": rto_s,
        "ventana_segundos": seconds(end, cut),
        "solicitudes_en_ventana": len(window),
        "fallidas_en_ventana": failed,
        "fallidas_pct": round(100.0 * failed / len(window), 2) if window else None,
        "antes_del_corte": len(baseline),
        "antes_del_corte_fallidas": baseline_failed,
    }


def measure_dr_writes(dr_writes: List[Write], cut: datetime) -> dict:
    first = next((w for w in dr_writes if w.log_ts >= cut and w.result in CONFIRMED), None)
    return {"rto_datos_segundos": seconds(first.log_ts, cut) if first else None}


def verdict(value: Optional[float], goal: float) -> str:
    if value is None:
        return "SIN RECUPERACIÓN"
    return "cumple" if value <= goal else "NO cumple"


def render(result: dict) -> str:
    rpo, app = result["rpo"], result["app"]
    if rpo["rpo_valido"] is True:
        rpo_status = f"{rpo['rpo_segundos']} s ({verdict(rpo['rpo_segundos'], RPO_GOAL_S)}; meta 900 s)"
    elif rpo["rpo_valido"] is False:
        rpo_status = "NO VÁLIDO (la réplica recibió escrituras posteriores al congelamiento)"
    else:
        rpo_status = "SIN VALIDAR (falta evidencia del congelamiento)"
    lines = [
        f"Corte: {result['corte']}",
        "",
        "RPO (datos)",
        f"  confirmadas antes del corte : {rpo['confirmadas_antes_del_corte']}",
        f"  perdidas en la promovida    : {rpo['perdidas']} {rpo['perdidas_seq'] or ''}".rstrip(),
        f"  RPO                         : {rpo_status}",
        f"  huecos fuera del final      : {rpo['huecos_fuera_del_final']}",
        f"  confirmadas después del corte (no cuentan): {rpo['confirmadas_despues_del_corte']}"
        f", presentes {rpo['despues_del_corte_presentes']}",
        f"  en la promovida sin confirmación: {rpo['en_promovida_sin_confirmacion']}",
        f"  filas posteriores al congelamiento en la promovida: {rpo['filtradas_tras_congelar']}"
        + {None: " (sin --freeze-end: no se comprobó)", True: "", False: "  -> RPO NO VÁLIDO"}[rpo["rpo_valido"]],
        "",
        "RTO",
        f"  app (primera 2xx en DR)     : {app['rto_app_segundos']} s ({verdict(app['rto_app_segundos'], RTO_GOAL_S)}; meta 14400 s)",
    ]
    if "rto_datos_segundos" in result.get("datos_dr", {}):
        value = result["datos_dr"]["rto_datos_segundos"]
        lines.append(f"  datos (primer INSERT en DR) : {value} s ({verdict(value, RTO_GOAL_S)})")
    lines += [
        "",
        f"Solicitudes en la ventana ({app['ventana_segundos']} s): {app['solicitudes_en_ventana']}, "
        f"fallidas {app['fallidas_en_ventana']} ({app['fallidas_pct']} %)",
        f"Antes del corte (us-central1): {app['antes_del_corte']}, fallidas {app['antes_del_corte_fallidas']}",
    ]
    return "\n".join(lines)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cut", required=True)
    parser.add_argument("--writes", required=True)
    parser.add_argument("--promoted", required=True)
    parser.add_argument("--requests", required=True, nargs="+")
    parser.add_argument("--dr-writes")
    parser.add_argument("--dr-region", default="us-east4")
    parser.add_argument("--window-s", type=float)
    parser.add_argument("--freeze-end")
    parser.add_argument("--json")
    return parser


def run(argv: List[str]) -> int:
    args = build_parser().parse_args(argv)
    try:
        cut = parse_ts(args.cut, "--cut")
        result = {
            "corte": cut.isoformat(),
            "rpo": measure_rpo(read_writes(args.writes), read_promoted(args.promoted), cut,
                               parse_ts(args.freeze_end, "--freeze-end") if args.freeze_end else None),
            "app": measure_app(read_requests(args.requests), cut, args.dr_region, args.window_s),
            "datos_dr": measure_dr_writes(read_writes(args.dr_writes), cut) if args.dr_writes else {},
        }
    except (InputError, OSError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return EXIT_BAD_INPUT

    print(render(result))
    if args.json:
        with open(args.json, "w", encoding="utf-8") as handle:
            json.dump(result, handle, ensure_ascii=False, indent=2)

    not_recovered = result["app"]["rto_app_segundos"] is None or (
        args.dr_writes and result["datos_dr"]["rto_datos_segundos"] is None
    )
    if not_recovered:
        print("\nSIN RECUPERACIÓN: no hubo respuesta correcta en DR dentro de lo registrado.", file=sys.stderr)
        return EXIT_NOT_RECOVERED
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
