# Pruebas del módulo filestore. Proveedor simulado: no tocan GCP.
# No se afirma nada sobre atributos calculados (IP de la instancia, etc.).

mock_provider "google" {}

variables {
  project_id     = "bnt-sandbox-test"
  name           = "bnt-dev-app-files"
  network_id     = "projects/bnt-sandbox-test/global/networks/bnt-dev-spoke"
  psa_connection = "servicenetworking-googleapis-com"
  kms_key        = "projects/bnt-sandbox-test/locations/us-central1/keyRings/bnt-dev-sec-usc1-kr/cryptoKeys/filestore"
  nfs_ip_ranges  = ["10.10.0.0/20"]
  labels = {
    env         = "dev"
    app         = "workloads"
    owner       = "gcp-desarrolladores"
    cost_center = "test"
    managed_by  = "terraform"
  }
}

run "instancia_privada_y_cifrada" {
  command = plan

  assert {
    condition     = google_filestore_instance.this.kms_key_name == var.kms_key
    error_message = "La instancia debe cifrarse con la llave propia (regla 4)."
  }

  assert {
    condition     = google_filestore_instance.this.networks[0].connect_mode == "PRIVATE_SERVICE_ACCESS"
    error_message = "La instancia solo debe conectarse por Private Service Access (IP privada)."
  }

  assert {
    condition     = google_filestore_instance.this.networks[0].network == "bnt-dev-spoke" && google_filestore_instance.this.networks[0].modes == tolist(["MODE_IPV4"])
    error_message = "El proveedor pide el nombre de la red, no el ID completo."
  }
}

run "valores_por_defecto" {
  command = plan

  assert {
    condition     = google_filestore_instance.this.tier == "ZONAL" && google_filestore_instance.this.location == "us-central1-a"
    error_message = "Por defecto: nivel ZONAL en us-central1-a."
  }

  assert {
    condition     = google_filestore_instance.this.file_shares[0].capacity_gb == 1024 && google_filestore_instance.this.file_shares[0].name == "share"
    error_message = "Por defecto: 1024 GB y el recurso compartido 'share'."
  }

  assert {
    condition     = google_filestore_instance.this.deletion_protection_enabled == true
    error_message = "La protección contra borrado debe estar activa por defecto."
  }
}

run "exportacion_nfs_restringida" {
  command = plan

  assert {
    condition     = google_filestore_instance.this.file_shares[0].nfs_export_options[0].ip_ranges == tolist(["10.10.0.0/20"])
    error_message = "Solo los rangos indicados pueden montar el NFS."
  }

  assert {
    condition     = google_filestore_instance.this.file_shares[0].nfs_export_options[0].access_mode == "READ_WRITE" && google_filestore_instance.this.file_shares[0].nfs_export_options[0].squash_mode == "ROOT_SQUASH"
    error_message = "Por defecto: lectura y escritura, sin root en el cliente (ROOT_SQUASH)."
  }
}

run "etiquetas_aplicadas" {
  command = plan

  assert {
    condition     = google_filestore_instance.this.labels == var.labels
    error_message = "La instancia debe llevar las etiquetas obligatorias."
  }
}

run "regional_en_us_east4" {
  command = plan

  variables {
    tier     = "REGIONAL"
    location = "us-east4"
    kms_key  = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/filestore"
  }

  assert {
    condition     = google_filestore_instance.this.tier == "REGIONAL" && google_filestore_instance.this.location == "us-east4"
    error_message = "REGIONAL admite una región permitida."
  }
}

run "capacidad_valida_con_paso_de_256" {
  command = plan

  variables {
    capacity_gb = 1280
  }

  assert {
    condition     = google_filestore_instance.this.file_shares[0].capacity_gb == 1280
    error_message = "1280 GB (1024 + 256) es una capacidad válida."
  }
}

run "falla_con_region_no_permitida" {
  command = plan

  variables {
    location = "us-west1-a"
    kms_key  = "projects/bnt-sandbox-test/locations/us-west1/keyRings/kr/cryptoKeys/filestore"
  }

  expect_failures = [var.location]
}

run "falla_con_region_de_otro_continente" {
  command = plan

  variables {
    location = "europe-west1-b"
    kms_key  = "projects/bnt-sandbox-test/locations/europe-west1/keyRings/kr/cryptoKeys/filestore"
  }

  expect_failures = [var.location]
}

run "falla_con_region_en_nivel_zonal" {
  command = plan

  variables {
    tier     = "ZONAL"
    location = "us-central1"
  }

  expect_failures = [var.location]
}

run "falla_con_zona_en_nivel_regional" {
  command = plan

  variables {
    tier     = "REGIONAL"
    location = "us-central1-a"
  }

  expect_failures = [var.location]
}

run "falla_con_nivel_basic" {
  command = plan

  variables {
    tier = "BASIC_SSD"
  }

  expect_failures = [var.tier]
}

run "falla_con_capacidad_menor_al_minimo" {
  command = plan

  variables {
    capacity_gb = 512
  }

  expect_failures = [var.capacity_gb]
}

run "falla_con_capacidad_fuera_de_paso" {
  command = plan

  variables {
    capacity_gb = 1100
  }

  expect_failures = [var.capacity_gb]
}

run "falla_con_nombre_fuera_de_convencion" {
  command = plan

  variables {
    name = "mi-filestore"
  }

  expect_failures = [var.name]
}

run "falla_con_llave_mal_formada" {
  command = plan

  variables {
    kms_key = "filestore"
  }

  expect_failures = [var.kms_key]
}

run "falla_con_llave_de_otra_region" {
  command = plan

  variables {
    kms_key = "projects/bnt-sandbox-test/locations/us-east4/keyRings/bnt-prod-sec-use4-kr/cryptoKeys/filestore"
  }

  expect_failures = [var.kms_key]
}

run "falla_con_red_sin_id_completo" {
  command = plan

  variables {
    network_id = "bnt-dev-spoke"
  }

  expect_failures = [var.network_id]
}

run "falla_sin_conexion_psa" {
  command = plan

  variables {
    psa_connection = ""
  }

  expect_failures = [var.psa_connection]
}

run "falla_sin_rangos_nfs" {
  command = plan

  variables {
    nfs_ip_ranges = []
  }

  expect_failures = [var.nfs_ip_ranges]
}

run "falla_con_rango_nfs_publico" {
  command = plan

  variables {
    nfs_ip_ranges = ["0.0.0.0/0"]
  }

  expect_failures = [var.nfs_ip_ranges]
}

run "falla_con_rango_nfs_no_privado" {
  command = plan

  variables {
    nfs_ip_ranges = ["8.8.8.0/24"]
  }

  expect_failures = [var.nfs_ip_ranges]
}

run "falla_con_modo_de_acceso_invalido" {
  command = plan

  variables {
    access_mode = "ADMIN"
  }

  expect_failures = [var.access_mode]
}

run "falla_con_squash_invalido" {
  command = plan

  variables {
    squash_mode = "TODO"
  }

  expect_failures = [var.squash_mode]
}

run "falla_con_nombre_de_recurso_compartido_largo" {
  command = plan

  variables {
    file_share_name = "un_nombre_demasiado_largo"
  }

  expect_failures = [var.file_share_name]
}

run "falla_sin_etiqueta_obligatoria" {
  command = plan

  variables {
    labels = {
      env        = "dev"
      managed_by = "terraform"
    }
  }

  expect_failures = [var.labels]
}

run "falla_si_managed_by_no_es_terraform" {
  command = plan

  variables {
    labels = {
      env         = "dev"
      app         = "workloads"
      owner       = "gcp-desarrolladores"
      cost_center = "test"
      managed_by  = "manual"
    }
  }

  expect_failures = [var.labels]
}
