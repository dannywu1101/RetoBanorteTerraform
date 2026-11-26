#!/usr/bin/env python3
"""Pruebas de inventario_activos.py con datos ficticios (no tocan GCP).

Uso: python3 -m unittest discover -s scripts -p 'test_*.py'
"""
from __future__ import annotations

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import inventario_activos as inv  # noqa: E402

PROYECTO = "proyecto-ficticio"
NUMERO = "111111111111"
CUENTA = f"bnt-dev-app@{PROYECTO}.iam.gserviceaccount.com"
LLAVE = f"projects/{PROYECTO}/locations/us-central1/keyRings/kr/cryptoKeys/gke"

MANIFIESTO = """# Comentario
apiVersion: v1
kind: Namespace
metadata:
  name: app
  labels:
    name: no-es-el-nombre
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo
  namespace: app
spec:
  template:
    metadata:
      name: tampoco
---
apiVersion: v1
kind: Service
metadata:
  name: demo
  namespace: app
"""


def recurso(tipo: str, **attrs: object) -> dict:
    return {"mode": "managed", "type": tipo, "instances": [{"attributes": attrs}]}


def objeto(kind: str, nombre: str, espacio: str = "", gestor: str | None = None, **meta: object) -> dict:
    metadata = {"name": nombre, **meta}
    if espacio:
        metadata["namespace"] = espacio
    if gestor:
        metadata["managedFields"] = [{"manager": gestor, "time": "2026-11-24T00:00:00Z"}]
    return {"kind": kind, "apiVersion": "v1", "metadata": metadata}


class InventarioAmpliado(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.carpeta = self.tmp.name
        self.manifiestos = os.path.join(self.carpeta, "manifiestos")
        os.makedirs(os.path.join(self.carpeta, "estado"))
        os.makedirs(self.manifiestos)
        with open(os.path.join(self.manifiestos, "demo.yaml"), "w", encoding="utf-8") as archivo:
            archivo.write(MANIFIESTO)
        self.escribir("activos.json", [{
            "assetType": "iam.googleapis.com/ServiceAccount", "project": f"projects/{NUMERO}",
            "name": f"//iam.googleapis.com/projects/{PROYECTO}/serviceAccounts/{CUENTA}",
            "additionalAttributes": {"uniqueId": "999", "email": CUENTA}}])
        self.escribir("estado/dev.json", {"resources": [
            recurso("google_service_account", email=CUENTA, unique_id="999",
                    name=f"projects/{PROYECTO}/serviceAccounts/{CUENTA}"),
            recurso("google_kms_crypto_key_iam_member", crypto_key_id=LLAVE,
                    role="roles/cloudkms.cryptoKeyEncrypterDecrypter", member=f"serviceAccount:{CUENTA}"),
            recurso("google_storage_bucket_iam_binding", bucket="b/datos", role="roles/storage.objectViewer",
                    members=[f"serviceAccount:{CUENTA}"]),
            recurso("google_service_account_iam_member",
                    service_account_id=f"projects/{PROYECTO}/serviceAccounts/{CUENTA}",
                    role="roles/iam.workloadIdentityUser", member=f"serviceAccount:{PROYECTO}.svc.id.goog[app/app]"),
            recurso("google_container_analysis_note_iam_member", note=f"projects/{PROYECTO}/notes/nota",
                    role="roles/containeranalysis.notes.attacher", member=f"serviceAccount:{CUENTA}"),
            recurso("google_compute_network_firewall_policy_rule", firewall_policy="pol", priority=1000,
                    action="allow", direction="INGRESS", disabled=False),
            recurso("google_compute_network_firewall_policy_rule", firewall_policy="pol", priority=2000,
                    action="deny", direction="INGRESS", disabled=False),
            recurso("google_compute_network_firewall_policy_association", firewall_policy="pol", name="asoc"),
        ]})
        self.escribir("iam_recursos.json", [
            {"assetType": "cloudkms.googleapis.com/CryptoKey", "resource": f"//cloudkms.googleapis.com/{LLAVE}",
             "policy": {"bindings": [{"role": "roles/cloudkms.cryptoKeyEncrypterDecrypter",
                                      "members": [f"serviceAccount:{CUENTA}",
                                                  f"serviceAccount:service-{NUMERO}@gcp-sa-x.iam.gserviceaccount.com"]}]}},
            {"assetType": "storage.googleapis.com/Bucket", "resource": "//storage.googleapis.com/datos",
             "policy": {"bindings": [{"role": "roles/storage.objectViewer", "members": [f"serviceAccount:{CUENTA}"]},
                                     {"role": "roles/storage.legacyBucketOwner",
                                      "members": [f"projectOwner:{PROYECTO}"]},
                                     {"role": "roles/storage.admin", "members": ["user:alguien@example.com"]}]}},
            # El índice nombra la cuenta por su identificador único.
            {"assetType": "iam.googleapis.com/ServiceAccount",
             "resource": f"//iam.googleapis.com/projects/{NUMERO}/serviceAccounts/999",
             "policy": {"bindings": [{"role": "roles/iam.workloadIdentityUser",
                                      "members": [f"serviceAccount:{PROYECTO}.svc.id.goog[app/app]"]}]}},
            {"assetType": "cloudresourcemanager.googleapis.com/Project",
             "resource": f"//cloudresourcemanager.googleapis.com/projects/{PROYECTO}",
             "policy": {"bindings": [{"role": "roles/owner", "members": ["user:alguien@example.com"]}]}},
        ])
        self.escribir("firewall.json", [{"name": "pol", "associations": [{"name": "asoc"}, {"name": "otra"}],
                                         "rules": [
                                             {"priority": 1000, "action": "allow", "direction": "INGRESS"},
                                             {"priority": 2000, "action": "allow", "direction": "INGRESS"},
                                             {"priority": 3000, "action": "allow", "direction": "EGRESS"},
                                             {"priority": 2147483647, "action": "goto_next",
                                              "direction": "INGRESS"}]}])
        os.makedirs(os.path.join(self.carpeta, "k8s", "cl"))
        self.escribir("k8s/cl/varios.json", {"items": [
            objeto("Namespace", "app", gestor="kubectl-client-side-apply"),
            objeto("Deployment", "demo", "app", gestor="kubectl-client-side-apply"),
            objeto("ReplicaSet", "demo-abc", "app", ownerReferences=[{"kind": "Deployment", "name": "demo"}]),
            objeto("ServiceAccount", "default", "app"),
            objeto("Pod", "coredns", "kube-system", gestor="kubectl"),
            objeto("ClusterRole", "system:algo", gestor="kube-apiserver"),
            objeto("ConfigMap", "a-mano", "app", gestor="kubectl-create"),
            objeto("Widget", "misterioso"),
        ]})
        os.makedirs(os.path.join(self.carpeta, "k8s", "sin-cred"))
        open(os.path.join(self.carpeta, "k8s", "sin-cred", "SIN_CREDENCIALES"), "w").close()

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def escribir(self, ruta: str, datos: object) -> None:
        with open(os.path.join(self.carpeta, ruta), "w", encoding="utf-8") as archivo:
            json.dump(datos, archivo)

    def test_permisos_por_recurso_clasifica_las_cuatro_clases(self) -> None:
        comp = inv.Comparador(self.carpeta, PROYECTO)
        resultado = inv.comparar_permisos_por_recurso(self.carpeta, comp)
        grupos = resultado["grupos"]
        self.assertEqual(sum(grupos["administrado"].values()), 3)  # llave, bucket y cuenta por id único
        self.assertEqual(sum(grupos["de_google"].values()), 2)     # agente y miembro de conveniencia
        self.assertEqual(sum(grupos["no_administrado"].values()), 1)
        self.assertEqual(resultado["sin_administrar"], [("buckets/datos", "roles/storage.admin", "persona")])
        self.assertEqual(dict(resultado["no_indexados"]), {"notes": 1})
        self.assertEqual(resultado["faltan"], [])
        self.assertEqual(resultado["recursos"], 3)  # el proyecto no cuenta aquí

    def test_firewall_por_politica_y_prioridad(self) -> None:
        comp = inv.Comparador(self.carpeta, PROYECTO)
        resultado = inv.comparar_firewall(self.carpeta, comp)
        grupos = resultado["grupos"]
        self.assertEqual(grupos["administrado"]["regla"], 1)
        self.assertEqual(grupos["administrado"]["asociación"], 1)
        self.assertEqual(grupos["de_google"]["regla por defecto de la política"], 1)
        self.assertEqual(grupos["no_administrado"]["regla distinta del estado"], 1)
        self.assertEqual(grupos["no_administrado"]["regla fuera del estado"], 1)
        self.assertEqual(grupos["no_administrado"]["asociación fuera del estado"], 1)
        self.assertIn(("pol", 2000, "difiere en action"), resultado["sin_administrar"])

    def test_manifiestos_lee_solo_metadata_de_primer_nivel(self) -> None:
        self.assertEqual(inv.objetos_de_manifiestos(self.manifiestos),
                         {("Namespace", "", "app"), ("Deployment", "app", "demo"), ("Service", "app", "demo")})

    def test_kubernetes_separa_repo_sistema_derivado_y_sin_origen(self) -> None:
        resultado = inv.comparar_kubernetes(self.carpeta, inv.objetos_de_manifiestos(self.manifiestos))
        self.assertTrue(resultado["sin-cred"]["sin_credenciales"])
        cl = resultado["cl"]
        self.assertEqual(sum(cl["grupos"]["administrado"].values()), 2)
        self.assertEqual(sum(cl["grupos"]["de_google"].values()), 2)
        self.assertEqual(sum(cl["grupos"]["derivado"].values()), 2)
        self.assertEqual([(t, n) for t, _, n, _ in cl["sin_origen"]], [("ConfigMap", "a-mano"), ("Widget", "misterioso")])
        self.assertEqual(cl["espacios_de_aplicacion"], ["app"])
        self.assertEqual(cl["manifiestos_ausentes"], [("Service", "app", "demo")])

    def test_recortar_k8s_no_guarda_datos_ni_anotaciones(self) -> None:
        secreto = {"items": [{"kind": "Secret", "apiVersion": "v1", "data": {"clave": "c2VjcmV0bw=="},
                              "stringData": {"x": "y"},
                              "metadata": {"name": "s", "annotations": {"last-applied": "{\"data\":1}"}}}]}
        recortado = inv.recortar_k8s(secreto)
        self.assertEqual(recortado, {"items": [{"kind": "Secret", "apiVersion": "v1", "metadata": {"name": "s"}}]})

    def test_main_estricto_cuenta_las_categorias_nuevas_y_no_imprime_el_proyecto(self) -> None:
        salida = io.StringIO()
        with contextlib.redirect_stdout(salida):
            codigo = inv.main([self.carpeta, PROYECTO, "--estricto", f"--manifiestos={self.manifiestos}"])
        texto = salida.getvalue()
        self.assertEqual(codigo, 1)
        self.assertIn("permisos por recurso 1, firewall 3, Kubernetes 2", texto)
        self.assertNotIn(PROYECTO, texto)
        self.assertNotIn(NUMERO, texto)
        self.assertNotIn("alguien@example.com", texto)


def activo(tipo: str, nombre: str, mostrado: str = "") -> dict:
    return {"assetType": tipo, "project": f"projects/{NUMERO}", "name": nombre,
            **({"displayName": mostrado} if mostrado else {})}


LLAVE_SISTEMA = f"//iam.googleapis.com/projects/{PROYECTO}/serviceAccounts/999/keys/aaa"
LLAVE_USUARIO = f"//iam.googleapis.com/projects/{PROYECTO}/serviceAccounts/999/keys/bbb"
LLAVE_SIN_DATO = f"//iam.googleapis.com/projects/{PROYECTO}/serviceAccounts/999/keys/ccc"
MEMBRESIA = f"projects/{PROYECTO}/locations/global/memberships/bnt-prod-app-gke"


def llave(nombre: str, tipo_llave: str) -> dict:
    """Como la devuelve search-all-resources --read-mask=name,assetType,versionedResources."""
    return {"assetType": "iam.googleapis.com/ServiceAccountKey", "name": nombre,
            "versionedResources": [{"version": "v1", "resource": {
                "keyType": tipo_llave, "keyOrigin": "GOOGLE_PROVIDED", "keyAlgorithm": "KEY_ALG_RSA_2048"}}]}


class AdministradoPorGoogle(unittest.TestCase):
    """Casos del inventario del 26 nov con prod: 45 "sin administrar" y ninguno hecho a mano."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.carpeta = self.tmp.name
        os.makedirs(os.path.join(self.carpeta, "estado"))
        self.escribir("activos.json", [
            # El índice nombra el proyecto por número; el estado guarda solo el nombre de la métrica.
            activo("logging.googleapis.com/LogMetric",
                   f"//logging.googleapis.com/projects/{NUMERO}/metrics/bnt-audit-firewall", "bnt-audit-firewall"),
            activo("logging.googleapis.com/LogMetric",
                   f"//logging.googleapis.com/projects/{PROYECTO}/metrics/bnt-audit-rutas", "bnt-audit-rutas"),
            activo("logging.googleapis.com/LogMetric",
                   f"//logging.googleapis.com/projects/{PROYECTO}/metrics/metrica-a-mano", "metrica-a-mano"),
            activo("iam.googleapis.com/ServiceAccountKey", LLAVE_SISTEMA),
            activo("iam.googleapis.com/ServiceAccountKey", LLAVE_USUARIO),
            activo("iam.googleapis.com/ServiceAccountKey", LLAVE_SIN_DATO),
            activo("gkehub.googleapis.com/Membership", f"//gkehub.googleapis.com/{MEMBRESIA}"),
            activo("gkehub.googleapis.com/MembershipFeature",
                   f"//gkehub.googleapis.com/{MEMBRESIA}/features/configmanagement"),
            activo("gkehub.googleapis.com/MembershipFeature", f"//gkehub.googleapis.com/{MEMBRESIA}/features/authorizer"),
            activo("gkehub.googleapis.com/MembershipFeature",
                   f"//gkehub.googleapis.com/{MEMBRESIA}/features/fleetobservability"),
            activo("gkehub.googleapis.com/MembershipFeature", f"//gkehub.googleapis.com/{MEMBRESIA}/features/metering"),
            activo("gkehub.googleapis.com/MembershipFeature", f"//gkehub.googleapis.com/{MEMBRESIA}/features/otra"),
            activo("gkehub.googleapis.com/MembershipFeature",
                   f"//gkehub.googleapis.com/projects/{PROYECTO}/locations/global/memberships/ajena/features/metering"),
        ])
        self.escribir("llaves.json", [llave(LLAVE_SISTEMA, "SYSTEM_MANAGED"), llave(LLAVE_USUARIO, "USER_MANAGED")])
        self.escribir("estado/observability.json", {"resources": [
            recurso("google_logging_metric", id="bnt-audit-firewall", name="bnt-audit-firewall", project=PROYECTO),
            recurso("google_logging_metric", id="bnt-audit-rutas", name="bnt-audit-rutas", project=PROYECTO),
        ]})
        self.escribir("estado/workloads-prod.json", {"resources": [
            recurso("google_gke_hub_membership", id=MEMBRESIA, name=MEMBRESIA, membership_id="bnt-prod-app-gke"),
            recurso("google_gke_hub_feature_membership", project=PROYECTO, location="global", feature="configmanagement",
                    membership="bnt-prod-app-gke", membership_location="",
                    id=f"projects/{PROYECTO}/locations/global/features/configmanagement/membershipId/bnt-prod-app-gke"),
        ]})

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def escribir(self, ruta: str, datos: object) -> None:
        with open(os.path.join(self.carpeta, ruta), "w", encoding="utf-8") as archivo:
            json.dump(datos, archivo)

    def sin_administrar(self) -> str:
        _, sin, _ = inv.Comparador(self.carpeta, PROYECTO).clasificar()
        return " ".join(ident for _, _, ident in sin)

    def test_metricas_de_logs_del_estado_coinciden_con_el_indice(self) -> None:
        grupos, _, _ = inv.Comparador(self.carpeta, PROYECTO).clasificar()
        self.assertEqual(grupos["administrado"]["logging.googleapis.com/LogMetric"], 2)
        self.assertEqual(grupos["no_administrado"]["logging.googleapis.com/LogMetric"], 1)
        self.assertIn("metrics/metrica-a-mano", self.sin_administrar())

    def test_llave_system_managed_es_de_google(self) -> None:
        grupos, _, _ = inv.Comparador(self.carpeta, PROYECTO).clasificar()
        self.assertEqual(sum(grupos["de_google"].values()), 4)  # 1 llave + 3 funciones de fleet
        self.assertEqual(grupos["de_google"]["llave de cuenta de servicio que administra Google (SYSTEM_MANAGED)"], 1)
        self.assertNotIn("keys/aaa", self.sin_administrar())

    def test_llave_user_managed_sigue_sin_administrar(self) -> None:
        # Regla 2 de CLAUDE.md: ninguna llave de cuenta de servicio.
        self.assertIn("keys/bbb", self.sin_administrar())

    def test_llave_sin_tipo_conocido_sigue_sin_administrar(self) -> None:
        self.assertIn("keys/ccc", self.sin_administrar())

    def test_sin_llaves_json_ninguna_llave_es_de_google(self) -> None:
        os.remove(os.path.join(self.carpeta, "llaves.json"))
        sin = self.sin_administrar()
        for nombre in ("keys/aaa", "keys/bbb", "keys/ccc"):
            self.assertIn(nombre, sin)

    def test_funciones_de_fleet(self) -> None:
        grupos, _, _ = inv.Comparador(self.carpeta, PROYECTO).clasificar()
        sin = self.sin_administrar()
        # configmanagement viene de google_gke_hub_feature_membership.
        self.assertEqual(grupos["administrado"]["gkehub.googleapis.com/MembershipFeature"], 1)
        self.assertEqual(grupos["de_google"]["función de fleet que Google activa en una membresía administrada"], 3)
        self.assertIn("bnt-prod-app-gke/features/otra", sin)
        self.assertIn("ajena/features/metering", sin)
        self.assertEqual(grupos["no_administrado"]["gkehub.googleapis.com/MembershipFeature"], 2)

    def test_main_separa_lo_de_google_y_no_lo_cuenta(self) -> None:
        salida = io.StringIO()
        with contextlib.redirect_stdout(salida):
            codigo = inv.main([self.carpeta, PROYECTO, "--estricto", f"--manifiestos={self.carpeta}"])
        texto = salida.getvalue()
        self.assertEqual(codigo, 1)
        self.assertIn("== de_google (administrado por Google): 4", texto)
        # metrica-a-mano, llaves bbb y ccc, funciones otra y la de la membresía ajena.
        self.assertIn("Sin administrar: 5  (activos 5,", texto)
        self.assertIn("Administrado por Google (no cuenta como sin administrar): activos 4", texto)
        self.assertNotIn(PROYECTO, texto)
        self.assertNotIn(NUMERO, texto)


def de_config_sync(kind: str, nombre: str, gestor: str = "ConfigSync-applyset") -> dict:
    return objeto(kind, nombre, gestor=gestor)


class KubernetesDeGoogle(unittest.TestCase):
    """Los 26 objetos de Kubernetes del 26 nov (instalación de Config Sync y funciones de fleet)."""

    INSTALACION = [
        ("ClusterRole", "configsync.gke.io:ns-reconciler"),
        ("ClusterRole", "configsync.gke.io:ns-reconciler:cluster-scope"),
        ("ClusterRole", "configsync.gke.io:root-reconciler"),
        ("ClusterRole", "resource-group-manager-role"),
        ("ClusterRoleBinding", "configsync.gke.io:admission-webhook"),
        ("ClusterRoleBinding", "configsync.gke.io:reconciler-manager"),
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
    ]

    def clase(self, obj: dict) -> str:
        return inv.origen_k8s(obj, set(), set())[0]

    def test_instalacion_de_config_sync_es_de_google(self) -> None:
        objetos = [de_config_sync(k, n) for k, n in self.INSTALACION]
        objetos.append(de_config_sync("ClusterRoleBinding", "configsync.gke.io:root-reconciler",
                                      "configsync.gke.io/reconciler-manager"))
        self.assertEqual(len(objetos), 19)
        for obj in objetos:
            self.assertEqual(self.clase(obj), "de_google", obj["metadata"]["name"])

    def test_objetos_de_fleet_y_de_gke_sin_gestor_reconocido(self) -> None:
        for kind, nombre, gestor in [("ConfigSync", "config-sync", None), ("ClusterRole", "metering", None),
                                     ("ClusterRoleBinding", "metering", None),
                                     ("ClusterRoleBinding", "configmanagement", None),
                                     ("APIService", "v1beta1.metrics.k8s.io", "api-service-nanny")]:
            self.assertEqual(self.clase(objeto(kind, nombre, gestor=gestor)), "de_google", nombre)

    def test_solicitud_de_certificado_de_nodo_es_derivada(self) -> None:
        self.assertEqual(self.clase(objeto("CertificateSigningRequest", "node-csr-ACU0abc")), "derivado")

    def test_mismos_nombres_creados_a_mano_siguen_sin_administrar(self) -> None:
        for kind, nombre in [("ClusterRole", "configsync.gke.io:root-reconciler"), ("ClusterRole", "metering"),
                             ("Namespace", "config-management-system"), ("CertificateSigningRequest", "node-csr-x")]:
            self.assertEqual(self.clase(objeto(kind, nombre, gestor="kubectl-create")), "no_administrado", nombre)

    def test_objeto_del_paquete_fuera_del_repo_sigue_sin_administrar(self) -> None:
        self.assertEqual(self.clase(objeto("ConfigMap", "extra", "app", gestor="configsync.gke.io")),
                         "no_administrado")
        self.assertEqual(self.clase(de_config_sync("ClusterRole", "rol-cualquiera")), "no_administrado")


if __name__ == "__main__":
    unittest.main()
