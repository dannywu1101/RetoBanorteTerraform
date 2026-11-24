# Credenciales: Application Default Credentials en local y Workload Identity
# en el pipeline. Nunca llaves JSON.
#
# Sin proyecto por defecto: esta etapa crea los proyectos y cada recurso dice
# a cuál pertenece. SIN CONFIRMAR contra GCP: la API de Access Context Manager
# puede pedir un proyecto de cuota (user_project_override + billing_project).
provider "google" {}
