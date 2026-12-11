terraform {
  required_providers {
    proxmox = { source = "bpg/proxmox" }
  }
}
# API token is read from the PROXMOX_VE_API_TOKEN environment variable
provider "proxmox" {
  endpoint = "https://127.0.0.1:8006/"
  insecure = true
}
variable "name" {}
variable "machine_type" {}
variable "framework" {}
variable "repo" {}
variable "branch" {}
variable "ip" {}
variable "gateway" {}
variable "cores" { type = number }
variable "memory" { type = number }
variable "disk" { type = number }
variable "lxc_template" {}
variable "vm_template_id" { type = number }
variable "ssh_public_key" {}
variable "ssh_private_key_file" {}
variable "scripts_dir" {}

resource "proxmox_virtual_environment_container" "app" {
  count        = var.machine_type == "lxc" ? 1 : 0
  node_name    = "pve1"
  unprivileged = true
  features {
    nesting = true
  }
  initialization {
    hostname = var.name
    ip_config {
      ipv4 {
        address = "${var.ip}/24"
        gateway = var.gateway
      }
    }
    dns {
      servers = ["8.8.8.8"]
    }
    user_account {
      keys = [var.ssh_public_key]
    }
  }
  cpu {
    cores = var.cores
  }
  memory {
    dedicated = var.memory
  }
  disk {
    datastore_id = "local-lvm"
    size         = var.disk
  }
  network_interface {
    name = "eth0"
  }
  operating_system {
    template_file_id = var.lxc_template
    type             = "ubuntu"
  }
}

resource "proxmox_virtual_environment_vm" "app" {
  count     = var.machine_type == "vm" ? 1 : 0
  name      = var.name
  node_name = "pve1"
  clone {
    vm_id = var.vm_template_id
  }
  cpu {
    cores = var.cores
  }
  memory {
    dedicated = var.memory
  }
  initialization {
    datastore_id = "local-lvm"
    ip_config {
      ipv4 {
        address = "${var.ip}/24"
        gateway = var.gateway
      }
    }
    user_account {
      username = "root"
      keys     = [var.ssh_public_key]
    }
  }
}

resource "terraform_data" "provision" {
  depends_on = [proxmox_virtual_environment_container.app, proxmox_virtual_environment_vm.app]
  connection {
    type        = "ssh"
    host        = var.ip
    user        = "root"
    private_key = file(var.ssh_private_key_file)
    timeout     = "5m"
  }
  provisioner "file" {
    source      = "${var.scripts_dir}/"
    destination = "/root"
  }
  provisioner "remote-exec" {
    inline = [
      "bash /root/install_framework.sh '${var.framework}'",
      "bash /root/deploy_app.sh '${var.framework}' '${var.repo}' '${var.branch}'",
    ]
  }
}
