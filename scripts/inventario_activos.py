#!/usr/bin/env python3
"""Compara Cloud Asset Inventory contra el estado de Terraform.

Lo llama scripts/inventario-activos.sh, que junta los datos. Lee de una carpeta:

  activos.json        gcloud asset search-all-resources --format=json
  iam.json            gcloud projects get-iam-policy --format=json
  iam_recursos.json   gcloud asset search-all-iam-policies --format=json
  firewall.json       gcloud compute network-firewall-policies list --format=json
  rutas.json          gcloud compute routes list --format=json
  clusters.json       gcloud container clusters list --format=json
  llaves.json         gcloud asset search-all-resources --asset-types=iam.googleapis.com/ServiceAccountKey
                      --read-mask=name,assetType,versionedResources --format=json (trae keyType)
  k8s/<clúster>/*.json  kubectl get <tipo> -A -o json, ya recortado (ver abajo)
  estado/*.json       terraform state pull, un archivo por raíz

Los archivos opcionales que falten se informan como "no comparado".

Clasifica cada activo en seis grupos:

  administrado     coincide con un recurso del estado
  kubernetes       objeto dentro de un clúster (no lo administra Terraform)
  de_google        administrado por Google, no por una persona: llaves de cuenta
                   de servicio SYSTEM_MANAGED (según el keyType de llaves.json) y
                   las funciones de fleet que Google activa en una membresía
                   administrada (authorizer, fleetobservability, metering)
  derivado         lo crea Google o el pipeline a partir de algo administrado
  indice_viejo     el inventario lo lista, pero su clúster ya no existe: el
                   índice de Asset Inventory tarda horas en reflejar un borrado
  no_administrado  ninguno de los anteriores: es lo que hay que revisar. Una
                   llave USER_MANAGED, o sin tipo conocido, siempre cae aquí
                   (regla 2 de CLAUDE.md: ninguna llave de cuenta de servicio)

Aparte compara, con las mismas cuatro clases (administrado, de Google,
derivado, sin administrar):

  - los permisos de cada recurso (llaves, buckets, cuentas, repositorios...)
    contra los *_iam_member, *_iam_binding y *_iam_policy del estado;
  - las reglas y asociaciones de las políticas de firewall de red contra el
    estado, por política y prioridad;
  - los objetos de Kubernetes contra los manifiestos del repo (app/demo/k8s,
    que también es el paquete de GitOps). Lo que instala GKE al activar
    Config Sync y las funciones de fleet se reconoce por tipo y nombre exactos
    (OBJETOS_DE_CONFIG_SYNC, OBJETOS_DE_FLEET_Y_GKE), y solo si no lo creó una
    herramienta de usuario (kubectl, helm...).

El total "Sin administrar" solo suma lo no_administrado; lo de Google se
imprime aparte, en su propia línea.

Nunca imprime el ID ni el número del proyecto: los sustituye por <proyecto>.
Tampoco imprime los miembros de los permisos, solo su rol y su clase.

Uso: inventario_activos.py <carpeta> <id de proyecto> [--estricto] [--manifiestos=<carpeta>]
     --estricto     sale con código 1 si queda algo sin administrar en cualquier
                    categoría (activos, permisos por recurso, firewall o Kubernetes)
     --manifiestos  carpeta con los YAML del repo (por omisión, app/demo/k8s)
     inventario_activos.py recortar-k8s < kubectl.json > recortado.json
                    deja solo kind, apiVersion y metadata de cada objeto: los
                    datos de los Secret y ConfigMap nunca llegan al disco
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

# Atributo de cada *_iam_* del estado que dice a qué recurso se da el permiso,
# en orden de preferencia (no se parte el id: con roles propios fallaría).
ATRIBUTOS_RECURSO_IAM = ("crypto_key_id", "key_ring_id", "bucket", "service_account_id", "repository",
                         "attestor", "note", "secret_id", "subscription", "topic", "instance", "name")

# Tipos de recurso que search-all-iam-policies no indexa: sus permisos del estado
# se informan como "no cubiertos por el índice", no como faltantes.
NO_INDEXADOS_IAM = ("notes/",)

# Miembros de conveniencia que Google pone en todo bucket (dueños, editores y
# lectores del proyecto).
MIEMBROS_DE_CONVENIENCIA = ("projectOwner:", "projectEditor:", "projectViewer:")

# Las políticas de firewall de red traen 4 reglas por defecto (goto_next) en las
# prioridades más bajas; las crea Google con la política.
PRIORIDAD_REGLAS_POR_DEFECTO = 2147483644

# Kubernetes: espacios que crean GKE y sus complementos.
ESPACIOS_DEL_SISTEMA = re.compile(
    r"^(kube-system|kube-public|kube-node-lease|gke-.*|gmp-.*|config-management-.*|"
    r"resource-group-system|gatekeeper-system|istio-system|asm-system)$")
# Herramientas con las que una persona o el pipeline crea objetos a mano. Un
# objeto creado con ellas que no está en el repo queda "sin origen conocido".
GESTORES_DE_USUARIO = re.compile(r"^(kubectl|helm|argocd|kustomize|terraform|k9s|lens|configsync)",
                                 re.IGNORECASE)
# Componentes del plano de control y de GKE (primer gestor en managedFields).
GESTORES_DEL_SISTEMA = re.compile(
    r"^(kube-|kubelet|api-priority-and-fairness|glbc|cilium|anetd|netd|gke|gcp-|gmp|cluster-autoscaler|addon|autopilot|konnectivity|"
    r"metrics-server|vpa|warden|node-|event-exporter|fluent|pdcsi|gcsfuse|filestore|csi|ip-masq|managed|"
    r"rbac-|ca-|operator|.*controller|.*operator|.*\.gke\.io|.*google)", re.IGNORECASE)
# Sin managedFields: señales de que el objeto es del sistema.
ETIQUETAS_DEL_SISTEMA = ("addonmanager.kubernetes.io/mode", "kubernetes.io/bootstrapping")
PREFIJOS_DEL_SISTEMA = ("system:", "gke-", "gce:", "kubelet", "cloud-provider", "autopilot", "gmp", "warden",
                        "cluster-autoscaler")
GRUPOS_DEL_SISTEMA = re.compile(r"(\.gke\.io|\.googleapis\.com|cloud\.google\.com|cilium\.io|k8s\.io)$")
# Objetos que Kubernetes crea solo, como consecuencia de otros.
TIPOS_DERIVADOS_K8S = ("IPAddress", "ServiceCIDR", "CiliumIdentity", "CiliumEndpoint", "CiliumNode", "Node",
                       "CSINode", "Lease")
AUTOMATICOS_POR_ESPACIO = {("ServiceAccount", "default"), ("ConfigMap", "kube-root-ca.crt")}
# Objetos de clúster que instala GKE al activar Config Sync en una membresía
# (vistos en el clúster de prod el 26 nov, gestor ConfigSync-applyset o
# configsync.gke.io/reconciler-manager). Lista exacta: uno nuevo sale como sin
# administrar hasta que alguien lo revise y lo agregue.
OBJETOS_DE_CONFIG_SYNC = frozenset({
    ("ClusterRole", "configsync.gke.io:ns-reconciler"),
    ("ClusterRole", "configsync.gke.io:ns-reconciler:cluster-scope"),
    ("ClusterRole", "configsync.gke.io:root-reconciler"),
    ("ClusterRole", "resource-group-manager-role"),
    ("ClusterRoleBinding", "configsync.gke.io:admission-webhook"),
    ("ClusterRoleBinding", "configsync.gke.io:reconciler-manager"),
    ("ClusterRoleBinding", "configsync.gke.io:root-reconciler"),
    ("ClusterRoleBinding", "resource-group-manager-rolebinding"),
    ("CustomResourceDefinition", "clusters.clusterregistry.k8s.io"),
    ("CustomResourceDefinition", "clusterselectors.configmanagement.gke.io"),
    ("CustomResourceDefinition", "hierarchyconfigs.configmanagement.gke.io"),
    ("CustomResourceDefinition", "namespaceselectors.configmanagement.gke.io"),
    ("CustomResourceDefinition", "reposyncs.configsync.gke.io"),
    ("CustomResourceDefinition", "resourcegroups.kpt.dev"),
    ("CustomResourceDefinition", "rootsyncs.configsync.gke.io"),
    ("Namespace", "config-management-monitoring"),
    ("Namespace", "config-management-system"),
    ("Namespace", "resource-group-system"),
    ("ValidatingWebhookConfiguration", "admission-webhook.configsync.gke.io"),
})
# Objetos de clúster de las funciones de fleet (configmanagement, metering) y
# el APIService del metrics-server de GKE.
OBJETOS_DE_FLEET_Y_GKE = frozenset({
    ("ConfigSync", "config-sync"),
    ("ClusterRole", "metering"),
    ("ClusterRoleBinding", "metering"),
    ("ClusterRoleBinding", "configmanagement"),
    ("APIService", "v1beta1.metrics.k8s.io"),
})
# Gestores con los que GKE instala Config Sync. Empiezan por "configsync", que
# también cuenta como gestor de usuario (el paquete de GitOps): solo valen para
# los objetos de OBJETOS_DE_CONFIG_SYNC y OBJETOS_DE_FLEET_Y_GKE.
GESTORES_DE_INSTALACION_CONFIG_SYNC = ("ConfigSync-applyset", "configsync.gke.io/reconciler-manager")

# Funciones de fleet que Google activa sola en cada membresía (inventario del
# 26 nov). configmanagement no está: la crea google_gke_hub_feature_membership.
FUNCIONES_DE_FLEET_DE_GOOGLE = ("authorizer", "fleetobservability", "metering")


def nombre_corto(texto: str) -> str:
    """Último segmento de una ruta: la política de firewall se nombra así en los dos lados."""
    return texto.rstrip("/").rsplit("/", 1)[-1]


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
        self.permisos_recurso_estado = set()  # (clave del recurso, rol, miembro)
        self.reglas_estado = {}       # (política, prioridad) -> {action, direction, disabled}
        self.asociaciones_estado = set()  # (política, nombre de la asociación)
        self.correo_de_cuenta = {}    # identificador único -> correo de la cuenta
        self.tipo_de_llave = {}       # llave de cuenta de servicio -> keyType (SYSTEM_MANAGED, USER_MANAGED)
        self._permisos_crudos = []    # (recurso sin normalizar, rol, miembro)
        self.recursos_estado = 0
        self.raices = []
        for ruta in sorted(glob.glob(os.path.join(carpeta, "estado", "*.json"))):
            self.raices.append(os.path.basename(ruta)[:-5])
            self._cargar_estado(leer(ruta))
        for activo in self.activos:
            extra = activo.get("additionalAttributes") or {}
            if activo.get("assetType") == "iam.googleapis.com/ServiceAccount" and extra.get("uniqueId"):
                self.correo_de_cuenta[extra["uniqueId"]] = extra.get("email", "")
        # Las claves se calculan al final: necesitan el mapa de cuentas completo.
        self.permisos_recurso_estado = {(self.clave_recurso(r), rol, m) for r, rol, m in self._permisos_crudos}
        llaves = os.path.join(carpeta, "llaves.json")
        if os.path.exists(llaves):
            for llave in leer(llaves):
                tipos = {(v.get("resource") or {}).get("keyType") for v in llave.get("versionedResources") or []}
                tipos.discard(None)
                if len(tipos) == 1:  # sin dato o con datos contradictorios no se da por buena
                    self.tipo_de_llave[self.normalizar(llave.get("name", ""))] = tipos.pop()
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

    def clave_recurso(self, texto: str) -> str:
        """Identificador comparable de un recurso con permisos, igual en el estado y en el índice.

        Quita el prefijo del servicio y el proyecto, y deja las cuentas por correo:
        locations/us-central1/keyRings/k/cryptoKeys/c, buckets/b, serviceAccounts/correo...
        """
        texto = self.normalizar(texto)
        texto = re.sub(r"^b/", "buckets/", texto)       # así guarda Terraform el bucket
        texto = re.sub(r"^projects/[^/]+/", "", texto)  # incluye projects/_/buckets/...
        if "/" not in texto:
            texto = "buckets/" + texto                   # el índice nombra el bucket a secas
        unico = re.fullmatch(r"serviceAccounts/([0-9]+)", texto)
        if unico and unico.group(1) in self.correo_de_cuenta:
            texto = "serviceAccounts/" + self.correo_de_cuenta[unico.group(1)]
        return texto

    def _cargar_permiso_de_recurso(self, tipo: str, attrs: dict[str, Any]) -> None:
        """Guarda los permisos de un *_iam_member, *_iam_binding o *_iam_policy de un recurso."""
        if tipo.startswith(("google_project_iam", "google_folder_iam", "google_organization_iam")):
            return
        recurso = next((attrs[a] for a in ATRIBUTOS_RECURSO_IAM if isinstance(attrs.get(a), str) and attrs[a]), "")
        if tipo.startswith("google_cloud_run") and "/" not in recurso:
            recurso = f"projects/{self.proyecto}/locations/{attrs.get('location')}/services/{recurso}"
        if not recurso:
            return
        if tipo.endswith("_iam_member"):
            self._permisos_crudos.append((recurso, attrs.get("role"), attrs.get("member")))
        elif tipo.endswith("_iam_binding"):
            for miembro in attrs.get("members") or []:
                self._permisos_crudos.append((recurso, attrs.get("role"), miembro))
        elif tipo.endswith("_iam_policy"):
            for vinculo in json.loads(attrs.get("policy_data") or "{}").get("bindings", []):
                for miembro in vinculo.get("members", []):
                    self._permisos_crudos.append((recurso, vinculo.get("role"), miembro))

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
                elif tipo == "google_logging_metric":
                    # El id del estado es solo el nombre; el índice usa projects/<p>/metrics/<nombre>.
                    extra = [f"projects/{p}/metrics/{attrs.get('name')}"]
                elif tipo == "google_gke_hub_feature_membership":
                    # El id del estado (.../features/<f>/membershipId/<m>) no es el del índice.
                    ubicacion = attrs.get("membership_location") or "global"
                    membresia = nombre_corto(attrs.get("membership") or "")
                    extra = [f"projects/{p}/locations/{ubicacion}/memberships/{membresia}"
                             f"/features/{attrs.get('feature')}"]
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
                elif re.search(r"_iam_(member|binding|policy)$", tipo):
                    self._cargar_permiso_de_recurso(tipo, attrs)
                elif tipo in ("google_compute_network_firewall_policy_rule",
                              "google_compute_region_network_firewall_policy_rule"):
                    self.reglas_estado[(nombre_corto(attrs.get("firewall_policy", "")),
                                        int(attrs.get("priority", -1)))] = {
                        "action": attrs.get("action"), "direction": attrs.get("direction"),
                        "disabled": bool(attrs.get("disabled"))}
                elif tipo in ("google_compute_network_firewall_policy_association",
                              "google_compute_region_network_firewall_policy_association"):
                    self.asociaciones_estado.add((nombre_corto(attrs.get("firewall_policy", "")),
                                                  attrs.get("name")))
                self.identificadores.update(e for e in extra if e)

    def motivo_de_google(self, tipo: str, ident: str) -> str | None:
        """Por qué un activo no administrado lo administra Google y no una persona; None si no."""
        if tipo == "iam.googleapis.com/ServiceAccountKey" and self.tipo_de_llave.get(ident) == "SYSTEM_MANAGED":
            return "llave de cuenta de servicio que administra Google (SYSTEM_MANAGED)"
        if tipo == "gkehub.googleapis.com/MembershipFeature":
            membresia, _, funcion = ident.partition("/features/")
            if funcion in FUNCIONES_DE_FLEET_DE_GOOGLE and membresia in self.identificadores:
                return "función de fleet que Google activa en una membresía administrada"
        return None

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
            elif self.motivo_de_google(tipo, ident):
                grupos["de_google"][self.motivo_de_google(tipo, ident)] += 1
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


def tipo_de_clave(clave: str) -> str:
    """Tipo legible de un recurso a partir de su clave: cryptoKeys, buckets, serviceAccounts..."""
    partes = clave.split("/")
    return partes[-2] if len(partes) >= 2 else clave


def comparar_permisos_por_recurso(carpeta: str, comp: Comparador) -> dict[str, Any] | None:
    """Permisos sobre recursos concretos: índice de Asset Inventory contra el estado.

    Compara la terna (recurso, rol, miembro). Las condiciones de IAM no se
    comparan: un permiso con condición cuenta igual que sin ella.
    """
    ruta = os.path.join(carpeta, "iam_recursos.json")
    if not os.path.exists(ruta):
        return None
    vivos = set()
    recursos = set()
    for politica in leer(ruta):
        if politica.get("assetType", "").startswith("cloudresourcemanager.googleapis.com/"):
            continue  # el proyecto (y carpetas u organización) se comparan aparte
        clave = comp.clave_recurso(politica.get("resource", ""))
        recursos.add(clave)
        for vinculo in (politica.get("policy") or {}).get("bindings", []):
            for miembro in vinculo.get("members", []):
                vivos.add((clave, vinculo.get("role"), miembro))
    grupos = collections.defaultdict(collections.Counter)
    sin_administrar = []
    for clave, rol, miembro in vivos:
        if (clave, rol, miembro) in comp.permisos_recurso_estado:
            grupos["administrado"][tipo_de_clave(clave)] += 1
        elif miembro.startswith(MIEMBROS_DE_CONVENIENCIA):
            grupos["de_google"]["miembro de conveniencia del bucket (dueños, editores y lectores del proyecto)"] += 1
        elif clase_de_miembro(miembro) in ("agente de servicio de Google", "cuenta por defecto de Google"):
            grupos["de_google"][f"{clase_de_miembro(miembro)} en {tipo_de_clave(clave)}"] += 1
        else:
            grupos["no_administrado"][tipo_de_clave(clave)] += 1
            sin_administrar.append((comp.ocultar(clave), rol, clase_de_miembro(miembro)))
    solo_estado = comp.permisos_recurso_estado - vivos
    no_indexados = collections.Counter(tipo_de_clave(c) for c, _, _ in solo_estado if c.startswith(NO_INDEXADOS_IAM))
    faltan = sorted((comp.ocultar(c), rol) for c, rol, _ in solo_estado if not c.startswith(NO_INDEXADOS_IAM))
    return {"vivos": len(vivos), "recursos": len(recursos), "estado": len(comp.permisos_recurso_estado),
            "grupos": grupos, "sin_administrar": sorted(sin_administrar), "no_indexados": no_indexados,
            "faltan": faltan}


def comparar_firewall(carpeta: str, comp: Comparador) -> dict[str, Any] | None:
    """Reglas y asociaciones de las políticas de firewall de red, por política y prioridad."""
    ruta = os.path.join(carpeta, "firewall.json")
    if not os.path.exists(ruta):
        return None
    grupos = collections.defaultdict(collections.Counter)
    sin_administrar = []
    vistas = set()
    asociaciones_vivas = set()
    politicas = leer(ruta)
    for politica in politicas:
        nombre = politica.get("name", "")
        for asociacion in politica.get("associations") or []:
            asociaciones_vivas.add((nombre, asociacion.get("name")))
        for regla in politica.get("rules") or []:
            prioridad = int(regla.get("priority", -1))
            vistas.add((nombre, prioridad))
            esperada = comp.reglas_estado.get((nombre, prioridad))
            if esperada is not None:
                diferencias = [campo for campo, vivo in (("action", regla.get("action")),
                                                         ("direction", regla.get("direction")),
                                                         ("disabled", bool(regla.get("disabled"))))
                               if esperada[campo] != vivo]
                if diferencias:
                    grupos["no_administrado"]["regla distinta del estado"] += 1
                    sin_administrar.append((comp.ocultar(nombre), prioridad, "difiere en " + ", ".join(diferencias)))
                else:
                    grupos["administrado"]["regla"] += 1
            elif prioridad >= PRIORIDAD_REGLAS_POR_DEFECTO:
                grupos["de_google"]["regla por defecto de la política"] += 1
            else:
                grupos["no_administrado"]["regla fuera del estado"] += 1
                sin_administrar.append((comp.ocultar(nombre), prioridad, "no está en el estado"))
    for asociacion in asociaciones_vivas:
        if asociacion in comp.asociaciones_estado:
            grupos["administrado"]["asociación"] += 1
        else:
            grupos["no_administrado"]["asociación fuera del estado"] += 1
            sin_administrar.append((comp.ocultar(asociacion[0]), -1, f"asociación {comp.ocultar(str(asociacion[1]))}"))
    solo_estado = sorted(set(comp.reglas_estado) - vistas)
    solo_estado_asoc = sorted(comp.asociaciones_estado - asociaciones_vivas)
    return {"politicas": len(politicas), "grupos": grupos, "sin_administrar": sorted(sin_administrar),
            "solo_estado": [(comp.ocultar(p), n) for p, n in solo_estado],
            "solo_estado_asoc": [(comp.ocultar(p), comp.ocultar(str(a))) for p, a in solo_estado_asoc]}


def objetos_de_manifiestos(carpeta: str) -> set[tuple[str, str, str]]:
    """(kind, espacio, nombre) de cada documento de los YAML de una carpeta.

    Lector mínimo (sin PyYAML): basta con kind y metadata.name/namespace en
    bloque, que es como están escritos los manifiestos del repo.
    """
    objetos = set()
    for ruta in sorted(glob.glob(os.path.join(carpeta, "*.y*ml"))):
        with open(ruta, encoding="utf-8") as archivo:
            texto = archivo.read()
        for documento in re.split(r"^---\s*$", texto, flags=re.MULTILINE):
            tipo, meta, sangria_meta = None, {}, None
            en_meta = False
            for linea in documento.splitlines():
                if not linea.strip() or linea.lstrip().startswith("#"):
                    continue
                sangria = len(linea) - len(linea.lstrip())
                if sangria == 0:
                    en_meta = linea.startswith("metadata:")
                    coincide = re.match(r"kind:\s*([A-Za-z0-9]+)", linea)
                    if coincide:
                        tipo = coincide.group(1)
                    continue
                if en_meta:
                    sangria_meta = sangria if sangria_meta is None else sangria_meta
                    coincide = re.match(r"\s*(name|namespace):\s*['\"]?([^'\"\s#]+)", linea)
                    if sangria == sangria_meta and coincide:
                        meta[coincide.group(1)] = coincide.group(2)
            if tipo and meta.get("name"):
                objetos.add((tipo, meta.get("namespace", ""), meta["name"]))
    return objetos


def primer_gestor(meta: dict[str, Any]) -> str | None:
    """Quién creó el objeto según managedFields (la entrada más antigua)."""
    campos = [c for c in meta.get("managedFields") or [] if c.get("manager")]
    if not campos:
        return None
    return min(campos, key=lambda c: c.get("time") or "")["manager"]


def origen_k8s(objeto: dict[str, Any], manifiestos: set[tuple[str, str, str]],
               servicios: set[tuple[str, str]]) -> tuple[str, str]:
    """(clase, motivo) de un objeto de Kubernetes. Las clases son las del resto del inventario."""
    meta = objeto.get("metadata") or {}
    tipo, espacio, nombre = objeto.get("kind", ""), meta.get("namespace", ""), meta.get("name", "")
    if (tipo, espacio, nombre) in manifiestos:
        return "administrado", "manifiesto del repositorio (app/demo/k8s, paquete de GitOps)"
    if meta.get("ownerReferences"):
        return "derivado", "lo crea un controlador a partir de otro objeto"
    if (tipo, nombre) in AUTOMATICOS_POR_ESPACIO and espacio:
        return "derivado", "lo crea Kubernetes en cada espacio"
    if tipo == "Endpoints" and (espacio, nombre) in servicios:
        return "derivado", "extremos de un Service"
    if tipo in TIPOS_DERIVADOS_K8S:
        return "derivado", f"{tipo} que asigna Kubernetes"
    # Los espacios del sistema van antes que el gestor: GKE crea con kubectl
    # algunos objetos de kube-system, y Autopilot no deja escribir en ellos.
    if espacio and ESPACIOS_DEL_SISTEMA.match(espacio):
        return "de_google", "espacio del sistema (kube-*, gke-*, gmp-*...)"
    gestor = primer_gestor(meta)
    hecho_por_usuario = bool(gestor and GESTORES_DE_USUARIO.match(gestor)
                             and gestor not in GESTORES_DE_INSTALACION_CONFIG_SYNC)
    if not espacio and not hecho_por_usuario:
        if (tipo, nombre) in OBJETOS_DE_CONFIG_SYNC:
            return "de_google", "lo instala GKE al activar Config Sync en la membresía"
        if (tipo, nombre) in OBJETOS_DE_FLEET_Y_GKE:
            return "de_google", "función de fleet o complemento de GKE"
        if tipo == "CertificateSigningRequest" and nombre.startswith("node-csr-"):
            return "derivado", "solicitud de certificado de un nodo (kubelet)"
    if gestor and GESTORES_DE_USUARIO.match(gestor):
        return "no_administrado", f"creado con {gestor} y no está en el repositorio"
    if gestor and GESTORES_DEL_SISTEMA.match(gestor):
        return "de_google", "lo creó un componente de Kubernetes o de GKE"
    if tipo == "Namespace" and (ESPACIOS_DEL_SISTEMA.match(nombre) or nombre == "default"):
        return "de_google", "espacio del sistema (kube-*, gke-*, gmp-*...)"
    if espacio == "default" and nombre == "kubernetes":
        return "de_google", "servicio del plano de control"
    etiquetas = meta.get("labels") or {}
    if any(e in etiquetas for e in ETIQUETAS_DEL_SISTEMA) or any(e.startswith("components.gke.io/") for e in etiquetas):
        return "de_google", "etiqueta de complemento de GKE"
    if not espacio and nombre.startswith(PREFIJOS_DEL_SISTEMA):
        return "de_google", "objeto de clúster con nombre del sistema"
    if tipo == "CustomResourceDefinition" and GRUPOS_DEL_SISTEMA.search(nombre):
        return "de_google", "definición de un grupo de Google o de Kubernetes"
    return "no_administrado", "sin origen conocido"


def comparar_kubernetes(carpeta: str, manifiestos: set[tuple[str, str, str]]) -> dict[str, Any] | None:
    """Clasifica los objetos de cada clúster bajado en k8s/<clúster>/."""
    base = os.path.join(carpeta, "k8s")
    if not os.path.isdir(base):
        return None
    resultado = {}
    for cluster in sorted(os.listdir(base)):
        ruta = os.path.join(base, cluster)
        if not os.path.isdir(ruta):
            continue
        if os.path.exists(os.path.join(ruta, "SIN_CREDENCIALES")):
            resultado[cluster] = {"sin_credenciales": True}
            continue
        objetos = []
        for archivo in sorted(glob.glob(os.path.join(ruta, "*.json"))):
            objetos.extend(leer(archivo).get("items", []))
        servicios = {((o.get("metadata") or {}).get("namespace", ""), (o.get("metadata") or {}).get("name", ""))
                     for o in objetos if o.get("kind") == "Service"}
        grupos = collections.defaultdict(collections.Counter)
        sin_origen = []
        espacios = set()
        for objeto in objetos:
            meta = objeto.get("metadata") or {}
            clase, motivo = origen_k8s(objeto, manifiestos, servicios)
            grupos[clase][motivo] += 1
            if meta.get("namespace"):
                espacios.add(meta["namespace"])
            if clase == "no_administrado":
                sin_origen.append((objeto.get("kind", ""), meta.get("namespace", ""), meta.get("name", ""), motivo))
        fallos_ruta = os.path.join(ruta, "fallos.txt")
        fallos = []
        if os.path.exists(fallos_ruta):
            with open(fallos_ruta, encoding="utf-8") as archivo:
                fallos = [linea.strip() for linea in archivo if linea.strip()]
        de_app = sorted(e for e in espacios if not ESPACIOS_DEL_SISTEMA.match(e) and e != "default")
        esperados = {m for m in manifiestos}
        presentes = {(o.get("kind"), (o.get("metadata") or {}).get("namespace", ""),
                      (o.get("metadata") or {}).get("name")) for o in objetos}
        resultado[cluster] = {"total": len(objetos), "grupos": grupos, "sin_origen": sorted(sin_origen),
                              "espacios_de_aplicacion": de_app, "fallos": fallos,
                              "manifiestos_ausentes": sorted(esperados - presentes)}
    return resultado


def recortar_k8s(entrada: Any) -> dict[str, Any]:
    """Deja solo kind, apiVersion y metadata: los datos de Secret y ConfigMap no se guardan."""
    items = []
    for objeto in entrada.get("items", []):
        meta = dict(objeto.get("metadata") or {})
        meta.pop("annotations", None)  # kubectl guarda aquí la última configuración aplicada, con datos
        items.append({"kind": objeto.get("kind"), "apiVersion": objeto.get("apiVersion"), "metadata": meta})
    return {"items": items}


def imprimir_grupos(grupos: dict[str, collections.Counter]) -> None:
    for grupo in ("administrado", "de_google", "derivado", "no_administrado"):
        print(f"  {grupo}: {sum(grupos[grupo].values())}")
        for clave, cuenta in grupos[grupo].most_common():
            print(f"    {cuenta:4d}  {clave}")


def informe_permisos_por_recurso(resultado: dict[str, Any] | None) -> int:
    print("\n== permisos por recurso (search-all-iam-policies)")
    if resultado is None:
        print("  no comparado: falta iam_recursos.json")
        return 0
    print(f"  {resultado['vivos']} vivos en {resultado['recursos']} recursos, {resultado['estado']} en el estado")
    imprimir_grupos(resultado["grupos"])
    for clave, rol, clase in resultado["sin_administrar"]:
        print(f"  sin administrar: {clave}  {rol}  ({clase})")
    for tipo, cuenta in sorted(resultado["no_indexados"].items()):
        print(f"  en el estado, no cubiertos por el índice: {cuenta} en {tipo}")
    for clave, rol in resultado["faltan"]:
        print(f"  solo en el estado (el índice puede ir atrasado): {clave}  {rol}")
    return sum(resultado["grupos"]["no_administrado"].values())


def informe_firewall(resultado: dict[str, Any] | None) -> int:
    print("\n== reglas de las políticas de firewall de red")
    if resultado is None:
        print("  no comparado: falta firewall.json")
        return 0
    print(f"  políticas: {resultado['politicas']}")
    imprimir_grupos(resultado["grupos"])
    for politica, prioridad, motivo in resultado["sin_administrar"]:
        print(f"  sin administrar: {politica}  prioridad {prioridad}  {motivo}")
    for politica, prioridad in resultado["solo_estado"]:
        print(f"  solo en el estado: {politica}  prioridad {prioridad}")
    for politica, asociacion in resultado["solo_estado_asoc"]:
        print(f"  asociación solo en el estado: {politica}  {asociacion}")
    return sum(resultado["grupos"]["no_administrado"].values())


def informe_kubernetes(resultado: dict[str, Any] | None, comp: Comparador) -> int:
    print("\n== objetos de Kubernetes (API del clúster, sin eventos)")
    if resultado is None:
        print("  no comparado: no se bajó ningún clúster")
        return 0
    total = 0
    for cluster, datos in resultado.items():
        nombre = comp.ocultar(cluster)
        if datos.get("sin_credenciales"):
            print(f"  {nombre}: no comparado, no hay credenciales de kubectl para este clúster")
            continue
        print(f"  {nombre}: {datos['total']} objetos")
        imprimir_grupos(datos["grupos"])
        if datos["espacios_de_aplicacion"]:
            print(f"  espacios de aplicación: {', '.join(datos['espacios_de_aplicacion'])}")
        else:
            print("  el clúster no tiene objetos de aplicación (ningún espacio fuera de los del sistema y default)")
        for tipo, espacio, objeto, motivo in datos["sin_origen"]:
            print(f"  sin administrar: {tipo}  {espacio or '<clúster>'}/{comp.ocultar(objeto)}  ({motivo})")
        if datos["manifiestos_ausentes"]:
            ausentes = ", ".join(f"{t} {e or '<clúster>'}/{n}" for t, e, n in datos["manifiestos_ausentes"])
            print(f"  del repositorio y ausentes en el clúster: {ausentes}")
        if datos["fallos"]:
            print(f"  tipos que no se pudieron listar ({len(datos['fallos'])}): {', '.join(datos['fallos'])}")
        total += sum(datos["grupos"]["no_administrado"].values())
    return total


def contar(resultado: dict[str, Any] | None, grupo: str) -> int:
    """Cuántos hay en un grupo de un resultado de comparación (0 si no se comparó)."""
    if not resultado or "grupos" not in resultado:
        return 0
    return sum(resultado["grupos"][grupo].values())


def main(argumentos: list[str]) -> int:
    if argumentos[:1] == ["recortar-k8s"]:
        json.dump(recortar_k8s(json.load(sys.stdin)), sys.stdout)
        return 0
    estricto = "--estricto" in argumentos
    manifiestos = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app", "demo", "k8s")
    for argumento in argumentos:
        if argumento.startswith("--manifiestos="):
            manifiestos = argumento.split("=", 1)[1]
    posicionales = [a for a in argumentos if not a.startswith("--")]
    if len(posicionales) != 2:
        print(__doc__.strip().split("Uso:")[-1].strip(), file=sys.stderr)
        return 2
    carpeta, proyecto = posicionales
    comparador = Comparador(carpeta, proyecto)
    grupos, sin_administrar, apis = comparador.clasificar()

    print(f"Activos en el inventario: {len(comparador.activos)}")
    print(f"Recursos en el estado:    {comparador.recursos_estado}  (raíces: {', '.join(comparador.raices)})")
    for grupo in ("administrado", "kubernetes", "de_google", "derivado", "indice_viejo", "no_administrado"):
        titulo = "de_google (administrado por Google)" if grupo == "de_google" else grupo
        print(f"\n== {titulo}: {sum(grupos[grupo].values())}")
        if grupo == "kubernetes":
            print("  (copia del índice; los objetos se clasifican abajo con la API de cada clúster)")
        else:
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

    activos_sin = sum(grupos["no_administrado"].values())
    por_recurso = comparar_permisos_por_recurso(carpeta, comparador)
    firewall = comparar_firewall(carpeta, comparador)
    kubernetes = comparar_kubernetes(carpeta, objetos_de_manifiestos(manifiestos))
    permisos_sin = informe_permisos_por_recurso(por_recurso)
    firewall_sin = informe_firewall(firewall)
    k8s_sin = informe_kubernetes(kubernetes, comparador)

    total = activos_sin + permisos_sin + firewall_sin + k8s_sin
    print(f"\nSin administrar: {total}  (activos {activos_sin}, permisos por recurso {permisos_sin}, "
          f"firewall {firewall_sin}, Kubernetes {k8s_sin})")
    k8s_google = sum(contar(datos, "de_google") for datos in (kubernetes or {}).values())
    print(f"Administrado por Google (no cuenta como sin administrar): activos {sum(grupos['de_google'].values())}, "
          f"permisos por recurso {contar(por_recurso, 'de_google')}, firewall {contar(firewall, 'de_google')}, "
          f"Kubernetes {k8s_google}")
    return 1 if estricto and total else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
