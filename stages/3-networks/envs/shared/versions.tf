terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    # Solo para generar la clave IKE de la VPN simulada.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
