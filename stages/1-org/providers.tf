# Credenciales: Application Default Credentials en local y Workload Identity
# en el pipeline. Nunca llaves JSON.
#
# No lleva proyecto por defecto: casi todo lo que crea esta raíz vive en la
# organización, no en un proyecto. Cada recurso de proyecto lo recibe explícito.
provider "google" {}
