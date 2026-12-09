# Volumen EBS persistente: guarda las métricas de Prometheus y los datos de Grafana
# y sobrevive a los despliegues (y a un eventual reemplazo de la instancia).
resource "aws_ebs_volume" "data" {
  availability_zone = aws_subnet.public.availability_zone
  size              = var.data_volume_size
  type              = "gp3"
  encrypted         = true

  tags = { Name = "passfly-data" }
}

resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.app.id
}

# Documento SSM que despliega la app y el monitoreo sobre la instancia ya existente.
# El pipeline lo ejecuta tras cada `terraform apply` con el tag de imagen nuevo.
resource "aws_ssm_document" "deploy" {
  name            = "passfly-deploy"
  document_type   = "Command"
  document_format = "YAML"

  content = yamlencode({
    schemaVersion = "2.2"
    description   = "Despliega PassFly, Prometheus y Grafana con Docker Compose"
    parameters = {
      image = {
        type           = "String"
        description    = "Imagen completa de PassFly en ECR (repositorio:tag)"
        allowedPattern = "^[A-Za-z0-9./:_@-]{1,300}$"
      }
    }
    mainSteps = [{
      action = "aws:runShellScript"
      name   = "deploy"
      inputs = {
        timeoutSeconds = "900"
        runCommand = [templatefile("${path.module}/templates/deploy.sh.tftpl", {
          volume_id        = replace(aws_ebs_volume.data.id, "-", "")
          grafana_password = random_password.grafana.result
          retention        = var.metrics_retention
          prometheus_yml   = base64gzip(file("${local.monitoring_dir}/prometheus.yml"))
          datasource_yml   = base64gzip(file("${local.monitoring_dir}/grafana/provisioning/datasources/datasource.yml"))
          dashboards_yml   = base64gzip(file("${local.monitoring_dir}/grafana/provisioning/dashboards/dashboards.yml"))
          dashboard_json   = base64gzip(file("${local.monitoring_dir}/grafana/dashboards/passfly.json"))
        })]
      }
    }]
  })
}
