terraform {
  required_version = ">= 1.11" # secret_data_wo (argumento de solo escritura)

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}
