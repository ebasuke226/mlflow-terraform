terraform {
  required_version = ">= 1.6.0"
  required_providers {
    docker = { source = "kreuzwerker/docker", version = "~> 3.0" }
  }
}
provider "docker" {}

# -------- ネットワーク & ボリューム --------
resource "docker_network" "mlops" { name = "mlops_net" }

resource "docker_volume" "mlruns" { name = "mlruns_vol" }       # アーティファクト
resource "docker_volume" "mlflow_db" { name = "mlflow_db_vol" } # SQLite(レジストリ用)

# -------- MLflow (Tracking + Registry/SQLite) --------
resource "docker_image" "mlflow" {
  name = "mlops-mlflow:local"
  build {
    context    = "${path.module}/.."
    dockerfile = "Dockerfile.mlflow"
  }
  keep_locally = true
}

resource "docker_container" "mlflow" {
  name  = "mlflow"
  image = docker_image.mlflow.name

  command = [
    "mlflow", "server",
    "--host", "0.0.0.0",
    "--port", "5010",
    "--backend-store-uri", "sqlite:////data/mlflow.db",
    "--default-artifact-root", "/mlruns"
  ]

  networks_advanced { name = docker_network.mlops.name }
  restart = "unless-stopped"

  # volumes ブロックでマウント
  volumes {
    volume_name    = docker_volume.mlruns.name
    container_path = "/mlruns"
    read_only      = false
  }
  volumes {
    volume_name    = docker_volume.mlflow_db.name
    container_path = "/data"
    read_only      = false
  }

  ports {
    internal = 5010
    external = var.port_mlflow
  }
}

# -------- FastAPI (推論API) --------
resource "docker_image" "fastapi" {
  name = "mlops-fastapi:local"
  build {
    context    = "${path.module}/../fastapi"
    dockerfile = "Dockerfile"
  }
  keep_locally = true
}

resource "docker_container" "fastapi" {
  name       = "fastapi"
  image      = docker_image.fastapi.name
  depends_on = [docker_container.mlflow]

  env = [
    "MLFLOW_TRACKING_URI=http://mlflow:5010",
    "MODEL_URI=models:/CaliforniaHousingModel/Production"
  ]

  networks_advanced {
    name    = docker_network.mlops.name
    aliases = ["fastapi"]
  }
  restart = "unless-stopped"

  ports {
    internal = 8000
    external = var.port_fastapi
  }
}

# -------- Jupyter (学習・登録) --------
resource "docker_image" "jupyter" {
  name = "mlops-jupyter:local"
  build {
    context    = "${path.module}/.."
    dockerfile = "Dockerfile.jupyter"
  }
  keep_locally = true
}

resource "docker_container" "jupyter" {
  name       = "jupyter"
  image      = docker_image.jupyter.name
  depends_on = [docker_container.mlflow]

  env = [
    "MLFLOW_TRACKING_URI=http://mlflow:5010"
  ]

  networks_advanced { name = docker_network.mlops.name }
  restart = "unless-stopped"

  # ノートブックをホストと共有
  volumes {
    host_path      = abspath("${path.module}/../notebooks")
    container_path = "/home/jovyan/work"
    read_only      = false
  }

  ports {
    internal = 8888
    external = var.port_jupyter
  }

  command = [
    "jupyter", "lab", "--ip=0.0.0.0", "--no-browser", "--ServerApp.token="
  ]
}
