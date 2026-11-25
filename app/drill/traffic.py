"""Generador de tráfico del simulacro de DR con carga.

Hace RATE solicitudes por segundo contra TARGET_URL y escribe en la salida
estándar UNA línea CSV por solicitud:

    req,<ts>,<region>,<codigo>,<segundos>,<detalle>

    codigo = código HTTP, o 000 si no hubo respuesta (conexión rechazada,
             tiempo agotado, DNS). 2xx = correcta; lo demás = fallida.

Corre dentro de cada clúster contra el Service local de la aplicación: REGION
dice desde qué clúster se midió y, por construcción, qué región sirvió la
respuesta (no hay balanceador entre regiones; ver el runbook).

Solo biblioteca estándar: corre en la imagen oficial de python sin instalar nada.

Variables: TARGET_URL (obligatoria), REGION (obligatoria), RATE (por defecto 5),
TIMEOUT_S (por defecto 2), MAX_REQUESTS (0 = sin fin).
"""

import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from typing import Any, Callable, Tuple


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="microseconds")


def one_request(url: str, timeout_s: float) -> Tuple[int, str]:
    """Devuelve (codigo, detalle). Nunca lanza: todo error es un 000."""
    try:
        with urllib.request.urlopen(url, timeout=timeout_s) as resp:  # noqa: S310 (URL interna fija)
            resp.read(1024)
            return resp.status, ""
    except urllib.error.HTTPError as exc:
        return exc.code, ""
    except Exception as exc:  # conexión rechazada, tiempo agotado, DNS...
        return 0, type(exc).__name__


def env_number(name: str, default: float, cast: Callable[[str], Any]) -> Any:
    raw = os.environ.get(name, str(default))
    try:
        value = cast(raw)
    except ValueError:
        sys.exit(f"{name} debe ser numérico (vino {raw!r})")
    if value < 0:
        sys.exit(f"{name} no puede ser negativo")
    return value


def main() -> None:
    url = os.environ.get("TARGET_URL", "")
    region = os.environ.get("REGION", "")
    if not url.startswith(("http://", "https://")) or not region:
        sys.exit("faltan TARGET_URL (http:// o https://) o REGION")
    rate = env_number("RATE", 5, float)
    timeout_s = env_number("TIMEOUT_S", 2, float)
    max_requests = env_number("MAX_REQUESTS", 0, int)
    if rate == 0:
        sys.exit("RATE debe ser mayor que 0")

    period = 1.0 / rate
    print(f"# traffic region={region} url={url} rate={rate} inicio={now_iso()}", flush=True)

    sent = 0
    next_at = time.monotonic()
    while max_requests == 0 or sent < max_requests:
        ts = now_iso()
        start = time.monotonic()
        code, detail = one_request(url, timeout_s)
        elapsed = time.monotonic() - start
        print(f"req,{ts},{region},{code:03d},{elapsed:.3f},{detail}", flush=True)
        sent += 1
        # Ritmo constante: si una solicitud tarda, la siguiente no se atrasa
        # más de un periodo (no se acumulan ráfagas).
        next_at = max(next_at + period, time.monotonic())
        time.sleep(max(0.0, next_at - time.monotonic()))


if __name__ == "__main__":
    main()
