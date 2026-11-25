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


if __name__ == "__main__":
    unittest.main()
