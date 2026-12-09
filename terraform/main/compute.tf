data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

data "aws_ecr_repository" "app" {
  name = var.ecr_repository_name
}

# Falla en el plan si la imagen con ese tag no existe en ECR
data "aws_ecr_image" "app" {
  repository_name = data.aws_ecr_repository.app.name
  image_tag       = var.image_tag
}

resource "random_password" "grafana" {
  length  = 20
  special = false
}

locals {
  image = "${data.aws_ecr_repository.app.repository_url}:${data.aws_ecr_image.app.image_tag}"

  monitoring_dir = "${path.module}/../monitoring"
}

resource "aws_instance" "app" {
  ami                         = nonsensitive(data.aws_ssm_parameter.ubuntu_ami.value)
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.instance.name
  associate_public_ip_address = true

  # Solo prepara el host (Docker). La app y el monitoreo se despliegan con el
  # documento SSM de deploy.tf, así que la instancia NO se reemplaza en cada deploy.
  user_data = file("${path.module}/templates/cloud-init.yaml.tftpl")

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  tags = { Name = "passfly-app" }

  lifecycle {
    # Una AMI nueva o un ajuste del cloud-init no deben recrear la instancia por sí solos
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip" "app" {
  domain = "vpc"

  tags = { Name = "passfly-app" }
}

resource "aws_eip_association" "app" {
  instance_id   = aws_instance.app.id
  allocation_id = aws_eip.app.id
}
