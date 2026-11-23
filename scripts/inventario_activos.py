#!/usr/bin/env python3
"""Compara Cloud Asset Inventory contra el estado de Terraform.

Lo llama scripts/inventario-activos.sh, que junta los datos. Lee de una carpeta:

  activos.json   gcloud asset search-all-resources --format=json
  iam.json       gcloud projects get-iam-policy --format=json
  rutas.json     gcloud compute routes list --format=json
  clusters.json  gcloud container clusters list --format=json
  estado/*.json  terraform state pull, un archivo por raíz

Clasifica cada activo en cinco grupos:

  administrado     coincide con un recurso del estado
  kubernetes       objeto dentro de un clúster (no lo administra Terraform)
  derivado         lo crea Google o el pipeline a partir de algo administrado
  indice_viejo     el inventario lo lista, pero su clúster ya no existe: el
                   índice de Asset Inventory tarda horas en reflejar un borrado
  no_administrado  ninguno de los anteriores: es lo que hay que revisar

Nunca imprime el ID ni el número del proyecto: los sustituye por <proyecto>.

Uso: inventario_activos.py <carpeta> <id de proyecto> [--estricto]
     --estricto  sale con código 1 si queda algún activo sin administrar
"""
from __future__ import annotations

import collections
import glob
import json
import os
import re
import sys
from typing import Any

K8S = (
    "k8s.io/", "rbac.authorization.k8s.io/", "apps.k8s.io/", "storage.k8s.io/",
    "gateway.networking.k8s.io/", "admissionregistration.k8s.io/", "policy.k8s.io/",
    "autoscaling.k8s.io/", "batch.k8s.io/", "networking.k8s.io/", "extensions.k8s.io/",
)

# Servicios que nombran sus activos distinto que Terraform: se comparan por el
# nombre visible. Tipo de activo -> tipos de recurso de Terraform.
POR_NOMBRE = {
    "dns.googleapis.com/ManagedZone": ["google_dns_managed_zone"],
    "dns.googleapis.com/Policy": ["google_dns_policy"],
    "monitoring.googleapis.com/AlertPolicy": ["google_monitoring_alert_policy"],
    "monitoring.googleapis.com/NotificationChannel": ["google_monitoring_notification_channel"],
    "logging.googleapis.com/LogSink": ["google_logging_project_sink"],
    "logging.googleapis.com/LogBucket": ["google_logging_project_bucket_config"],
    "binaryauthorization.googleapis.com/Attestor": ["google_binary_authorization_attestor"],
    "binaryauthorization.googleapis.com/Policy": ["google_binary_authorization_policy"],
    "serviceusage.googleapis.com/Service": ["google_project_service"],
    "gkehub.googleapis.com/Feature": ["google_gke_hub_feature"],
    "compute.googleapis.com/Firewall": ["google_compute_firewall"],
}

# Atributos del estado que sirven de identificador o de nombre visible.
ATRIBUTOS_ID = ("id", "self_link", "name", "policy_id", "network_firewall_policy_id")
ATRIBUTOS_NOMBRE = ("name", "display_name", "dns_name", "response_policy_name",
                    "attestor", "service", "account_id", "peering")


def leer(ruta: str) -> Any:
    with open(ruta, encoding="utf-8") as archivo:
        return json.load(archivo)


def numero_de_proyecto(activos: list[dict[str, Any]]) -> str | None:
    """El número del proyecto sale del campo project de cualquier activo."""
    for activo in activos:
        coincide = re.match(r"projects/([0-9]+)$", activo.get("project", ""))
        if coincide:
            return coincide.group(1)
    return None


class Comparador:
    def __init__(self, carpeta: str, proyecto: str) -> None:
        self.proyecto = proyecto
        self.activos = leer(os.path.join(carpeta, "activos.json"))
        self.numero = numero_de_proyecto(self.activos)
        self.identificadores = set()
        self.nombres = set()          # (tipo de Terraform, nombre visible)
        self.redes_con_psa = set()
        self.redes_administradas = set()
        self.permisos_estado = set()  # (rol, miembro) a nivel de proyecto
        self.recursos_estado = 0
        self.raices = []
        for ruta in sorted(glob.glob(os.path.join(carpeta, "estado", "*.json"))):
            self.raices.append(os.path.basename(ruta)[:-5])
            self._cargar_estado(leer(ruta))
        clusters = os.path.join(carpeta, "clusters.json")
        self.clusters_vivos = None  # None = no se sabe; no se da nada por viejo
        if os.path.exists(clusters):
            self.clusters_vivos = {self.normalizar(c.get("selfLink", "")).replace("/zones/", "/locations/")
                                   for c in leer(clusters)}
        rutas = os.path.join(carpeta, "rutas.json")
        self.red_de_ruta = {}
        if os.path.exists(rutas):
            self.red_de_ruta = {self.normalizar(r.get("selfLink", "")): self.normalizar(r.get("network", ""))
                                for r in leer(rutas)}

    def normalizar(self, texto: str) -> str:
        """Deja un identificador comparable: sin prefijo de API y con el ID del proyecto."""
        texto = re.sub(r"^https://www\.googleapis\.com/compute/(v1|beta)/", "", texto)
        texto = re.sub(r"^//[^/]+/", "", texto)
        texto = re.sub(r"^v1/", "", texto)
        if self.numero:
            texto = texto.replace("projects/" + self.numero, "projects/" + self.proyecto)
        return texto

    def ocultar(self, texto: str) -> str:
        """Quita el ID y el número del proyecto de cualquier texto que se vaya a imprimir."""
        texto = texto.replace(self.proyecto, "<proyecto>")
        if self.numero:
            texto = texto.replace(self.numero, "<proyecto>")
        return re.sub(r"[A-Za-z0-9._-]+@[A-Za-z0-9.-]+\.[a-z]{2,}", "<cuenta>", texto)

    def _cargar_estado(self, estado: dict[str, Any]) -> None:
        p = self.proyecto
        for recurso in estado.get("resources", []):
            if recurso.get("mode") != "managed":
                continue
            tipo = recurso["type"]
            for instancia in recurso.get("instances", []):
                self.recursos_estado += 1
                attrs = instancia.get("attributes") or {}
                for clave in ATRIBUTOS_ID:
                    valor = attrs.get(clave)
                    if isinstance(valor, str) and valor:
                        self.identificadores.add(self.normalizar(valor))
                for clave in ATRIBUTOS_NOMBRE:
                    valor = attrs.get(clave)
                    if isinstance(valor, str) and valor:
                        self.nombres.add((tipo, valor))
                extra = []
                if tipo == "google_service_account":
                    extra = [f"projects/{p}/serviceAccounts/{attrs.get('unique_id')}",
                             f"projects/{p}/serviceAccounts/{attrs.get('email')}"]
                elif tipo == "google_storage_bucket":
                    extra = [attrs.get("name", "")]
                elif tipo == "google_sql_database_instance":
                    extra = [f"projects/{p}/instances/{attrs.get('name')}"]
                elif tipo == "google_project_service":
                    extra = [f"projects/{p}/services/{attrs.get('service')}"]
                elif tipo == "google_secret_manager_secret":
                    extra = [f"projects/{p}/secrets/{attrs.get('secret_id')}"]
                elif tipo == "google_project_iam_custom_role":
                    extra = [f"projects/{p}/roles/{attrs.get('role_id')}"]
                elif tipo == "google_binary_authorization_policy":
                    extra = [f"projects/{p}/policy"]
                elif tipo == "google_project_default_service_accounts":
                    # Cuentas por defecto que Terraform mantiene deshabilitadas:
                    # el estado guarda {identificador: correo} de cada una.
                    for unico, correo in (attrs.get("service_accounts") or {}).items():
                        extra += [f"projects/{p}/serviceAccounts/{unico}",
                                  f"projects/{p}/serviceAccounts/{correo}"]
                elif tipo == "google_compute_network":
                    self.redes_administradas.add(self.normalizar(attrs.get("self_link", "")))
                elif tipo == "google_service_networking_connection":
                    self.redes_con_psa.add(self.normalizar(attrs.get("network", "")))
                elif tipo == "google_project_iam_member":
                    self.permisos_estado.add((attrs.get("role"), attrs.get("member")))
                self.identificadores.update(e for e in extra if e)

    def motivo_derivado(self, tipo: str, nombre: str, ident: str) -> str | None:
        """Por qué un activo no administrado es consecuencia de algo administrado; None si no lo es."""
        if tipo == "compute.googleapis.com/Route":
            red = self.red_de_ruta.get(ident)
            if red is None:
                return None  # sin dato de su red no se da por buena
            return "ruta automática de una VPC administrada" if red in self.redes_administradas else None
        if tipo == "cloudkms.googleapis.com/CryptoKeyVersion":
            llave = ident.split("/cryptoKeyVersions/")[0]
            return "versión de una llave administrada" if llave in self.identificadores else None
        if tipo == "container.googleapis.com/NodePool":
            cluster = ident.split("/nodePools/")[0]
            return "grupo de nodos que crea Autopilot" if cluster in self.identificadores else None
        if tipo == "compute.googleapis.com/Firewall" and nombre.startswith("gke-"):
            return "regla que crea GKE para su clúster"
        if tipo.startswith("dns.googleapis.com/"):
            if "gke-" in nombre or "cluster.local" in nombre or "gke-" in ident or "cluster.local" in ident:
                return "DNS interno que crea GKE"
            if tipo in ("dns.googleapis.com/ResourceRecordSet", "dns.googleapis.com/ResponsePolicyRule",
                        "dns.googleapis.com/ResponsePolicy"):
                return "registro o regla dentro de una zona DNS"
            return None
        if tipo.startswith("servicedirectory.googleapis.com/"):
            return "Service Directory que crea GKE (Private Service Connect)"
        if tipo == "compute.googleapis.com/Address" and nombre.startswith(("nat-auto-ip", "dns-forwarding")):
            return "dirección que crea Cloud NAT o Cloud DNS"
        if tipo == "compute.googleapis.com/InstanceSettings":
            return "ajuste por zona que crea Compute Engine"
        if tipo == "dataplex.googleapis.com/EntryGroup" and nombre.startswith("@"):
            return "catálogo interno de Google"
        if tipo == "pubsub.googleapis.com/Topic" and "container-analysis" in ident:
            return "tema que crea Container Analysis"
        if tipo in ("logging.googleapis.com/LogSink", "logging.googleapis.com/LogBucket") and nombre.startswith("_"):
            return "sink o bucket de logs por defecto de Google"
        if tipo.startswith("observability.googleapis.com/"):
            return "almacén de trazas por defecto de Google"
        if tipo in ("gkehub.googleapis.com/Fleet", "gkehub.googleapis.com/Feature"):
            return "fleet por defecto o función que Google activa sola"
        if tipo == "cloudbilling.googleapis.com/ProjectBillingInfo":
            return "facturación del proyecto"
        if tipo in ("sqladmin.googleapis.com/Backup", "sqladmin.googleapis.com/BackupRun"):
            return "respaldo de Cloud SQL"
        if tipo == "artifactregistry.googleapis.com/DockerImage":
            return "imagen o paquete que publica el workflow Build"
        if tipo == "serviceusage.googleapis.com/Service":
            return "API habilitada fuera de Terraform"
        return None

    def es_indice_viejo(self, tipo: str, ident: str) -> bool:
        """Grupo de nodos de un clúster que ya no existe en vivo."""
        if tipo != "container.googleapis.com/NodePool" or self.clusters_vivos is None:
            return False
        return ident.split("/nodePools/")[0] not in self.clusters_vivos

    def clasificar(self) -> tuple[dict[str, collections.Counter], list[tuple[str, str, str]], list[str]]:
        grupos = collections.defaultdict(collections.Counter)
        sin_administrar = []
        apis = []
        for activo in self.activos:
            tipo = activo["assetType"]
            ident = self.normalizar(activo["name"])
            nombre = activo.get("displayName") or ident.rsplit("/", 1)[-1]
            if tipo.startswith(K8S):
                grupos["kubernetes"][tipo] += 1
            elif ident in self.identificadores:
                grupos["administrado"][tipo] += 1
            elif tipo == "servicenetworking.googleapis.com/Connection" and ident in self.redes_con_psa:
                grupos["administrado"][tipo] += 1
            elif any((t, nombre) in self.nombres for t in POR_NOMBRE.get(tipo, [])):
                grupos["administrado"][tipo] += 1
            else:
                motivo = self.motivo_derivado(tipo, nombre, ident)
                if motivo:
                    grupos["derivado"][motivo] += 1
                    if tipo == "serviceusage.googleapis.com/Service":
                        apis.append(nombre.replace(".googleapis.com", ""))
                elif self.es_indice_viejo(tipo, ident):
                    grupos["indice_viejo"][tipo] += 1
                else:
                    grupos["no_administrado"][tipo] += 1
                    sin_administrar.append((tipo, self.ocultar(nombre), self.ocultar(ident)))
        return grupos, sin_administrar, sorted(apis)


def clase_de_miembro(miembro: str) -> str:
    if miembro.startswith("user:"):
        return "persona"
    if miembro.startswith("group:"):
        return "grupo"
    if miembro.startswith("deleted:"):
        return "cuenta borrada (residuo)"
    if re.search(r"service-[0-9]+@|@cloudservices\.|@container-engine-robot|@compute-system|@gcp-sa-", miembro):
        return "agente de servicio de Google"
    if re.search(r"[0-9]+-compute@developer|@appspot\.|[0-9]+@cloudbuild", miembro):
        return "cuenta por defecto de Google"
    return "otra cuenta"


def comparar_permisos(carpeta: str, permisos_estado: set[tuple[str, str]]) -> dict[str, Any] | None:
    ruta = os.path.join(carpeta, "iam.json")
    if not os.path.exists(ruta):
        return None
    vivos = {(b["role"], m) for b in leer(ruta).get("bindings", []) for m in b.get("members", [])}
    fuera = collections.defaultdict(set)
    for rol, miembro in vivos - permisos_estado:
        fuera[clase_de_miembro(miembro)].add((rol, miembro))
    return {"vivos": len(vivos), "estado": len(permisos_estado), "coinciden": len(vivos & permisos_estado),
            "solo_estado": len(permisos_estado - vivos), "fuera": fuera}


def main(argumentos: list[str]) -> int:
    estricto = "--estricto" in argumentos
    posicionales = [a for a in argumentos if not a.startswith("--")]
    if len(posicionales) != 2:
        print(__doc__.strip().split("Uso:")[-1].strip(), file=sys.stderr)
        return 2
    carpeta, proyecto = posicionales
    comparador = Comparador(carpeta, proyecto)
    grupos, sin_administrar, apis = comparador.clasificar()

    print(f"Activos en el inventario: {len(comparador.activos)}")
    print(f"Recursos en el estado:    {comparador.recursos_estado}  (raíces: {', '.join(comparador.raices)})")
    for grupo in ("administrado", "kubernetes", "derivado", "indice_viejo", "no_administrado"):
        print(f"\n== {grupo}: {sum(grupos[grupo].values())}")
        if grupo != "kubernetes":
            for clave, cuenta in grupos[grupo].most_common():
                print(f"  {cuenta:4d}  {clave}")
    if apis:
        print(f"\nAPIs habilitadas fuera de Terraform ({len(apis)}): {', '.join(apis)}")
    if sin_administrar:
        print("\nActivos sin administrar:")
        for tipo, nombre, ident in sorted(sin_administrar):
            print(f"  {tipo}  {nombre}  [{ident}]")

    permisos = comparar_permisos(carpeta, comparador.permisos_estado)
    if permisos:
        print(f"\n== permisos a nivel de proyecto: {permisos['vivos']} vivos, {permisos['estado']} en el estado, "
              f"{permisos['coinciden']} coinciden, {permisos['solo_estado']} solo en el estado")
        for clase, pares in sorted(permisos["fuera"].items()):
            roles = ", ".join(sorted({rol for rol, _ in pares}))
            print(f"  fuera del estado, {clase}: {len(pares)}  ({roles})")

    total = sum(grupos["no_administrado"].values())
    print(f"\nSin administrar: {total}")
    return 1 if estricto and total else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
