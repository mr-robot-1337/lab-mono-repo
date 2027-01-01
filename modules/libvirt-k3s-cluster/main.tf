locals {
  gateway_ip      = "${var.network_subnet_prefix}.1"
  server_ip       = "${var.network_subnet_prefix}.11"
  kubeconfig_path = "${var.state_dir}/kubeconfig-kvm.yaml"
  ssh_key_path    = "${var.state_dir}/id_ed25519_kvm"

  nodes = {
    for idx in range(var.node_count) :
    format("node-%d", idx + 1) => {
      index = idx + 1
      name  = format("%s-node-%d", var.cluster_name, idx + 1)
      role  = idx == 0 ? "server" : "agent"
      ip    = format("%s.%d", var.network_subnet_prefix, 11 + idx)
      mac   = format("52:54:00:ab:cd:%02x", 11 + idx)
    }
  }

  k3s_server_flags = join(" ", compact([
    "--node-ip ${local.server_ip}",
    "--tls-san ${local.server_ip}",
    var.disable_traefik ? "--disable traefik" : "",
    "--write-kubeconfig-mode 644",
  ]))
}

resource "tls_private_key" "kvm_ssh" {
  algorithm = "ED25519"
}

resource "random_password" "k3s_token" {
  length  = 32
  special = false
}

resource "local_sensitive_file" "ssh_private_key" {
  filename        = local.ssh_key_path
  content         = tls_private_key.kvm_ssh.private_key_openssh
  file_permission = "0600"
}

resource "libvirt_pool" "kvm" {
  name = var.cluster_name
  type = "dir"

  target = {
    path = var.pool_path
  }

  create = {
    build     = true
    start     = true
    autostart = true
  }

  destroy = {
    delete = true
  }
}

resource "libvirt_network" "kvm" {
  name      = var.cluster_name
  autostart = true

  forward = {
    mode = "nat"
  }

  ips = [
    {
      address = local.gateway_ip
      netmask = "255.255.255.0"
      dhcp = {
        ranges = [
          {
            start = "${var.network_subnet_prefix}.100"
            end   = "${var.network_subnet_prefix}.200"
          }
        ]
        hosts = [
          for node in values(local.nodes) : {
            mac  = node.mac
            name = node.name
            ip   = node.ip
          }
        ]
      }
    }
  ]
}

resource "libvirt_volume" "base_image" {
  name = "${var.cluster_name}-base.qcow2"
  pool = libvirt_pool.kvm.name

  target = {
    format = {
      type = "qcow2"
    }
  }

  create = {
    content = {
      url = var.base_image_url
    }
  }
}

resource "libvirt_volume" "node_disk" {
  for_each = local.nodes

  name     = "${each.value.name}.qcow2"
  pool     = libvirt_pool.kvm.name
  capacity = var.disk_size_gb * 1024 * 1024 * 1024

  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path = libvirt_volume.base_image.path
    format = {
      type = "qcow2"
    }
  }
}

resource "libvirt_cloudinit_disk" "node" {
  for_each = local.nodes

  name = "${each.value.name}-seed.iso"

  meta_data = yamlencode({
    instance-id    = each.value.name
    local-hostname = each.value.name
  })

  network_config = yamlencode({
    version = 2
    ethernets = {
      eth0 = {
        match = {
          macaddress = each.value.mac
        }
        dhcp4 = true
      }
    }
  })

  user_data = <<-EOT
    #cloud-config
    hostname: ${each.value.name}
    manage_etc_hosts: true
    ssh_pwauth: false
    users:
      - name: ubuntu
        sudo: ALL=(ALL) NOPASSWD:ALL
        groups: users, admin, kvm
        shell: /bin/bash
        ssh_authorized_keys:
          - ${trimspace(tls_private_key.kvm_ssh.public_key_openssh)}
    write_files:
      - path: /etc/modules-load.d/kubevirt.conf
        content: |
          kvm
          vhost_net
          tun
    runcmd:
      - modprobe kvm || true
      - modprobe kvm_intel || modprobe kvm_amd || true
      - modprobe vhost_net || true
      - modprobe tun || true
      - |
        if [ "${each.value.role}" = "server" ]; then
          curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${var.k3s_version}" K3S_TOKEN="${random_password.k3s_token.result}" sh -s - server ${local.k3s_server_flags}
        else
          for i in $(seq 1 90); do
            if curl -skf "https://${local.server_ip}:6443/cacerts" >/dev/null 2>&1; then
              break
            fi
            sleep 5
          done
          curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${var.k3s_version}" K3S_URL="https://${local.server_ip}:6443" K3S_TOKEN="${random_password.k3s_token.result}" sh -s - agent --node-ip ${each.value.ip}
        fi
  EOT
}

resource "libvirt_volume" "cloudinit" {
  for_each = local.nodes

  name = "${each.value.name}-seed.iso"
  pool = libvirt_pool.kvm.name

  create = {
    content = {
      url = "file://${libvirt_cloudinit_disk.node[each.key].path}"
    }
  }
}

resource "libvirt_domain" "node" {
  for_each = local.nodes

  name        = each.value.name
  type        = "kvm"
  vcpu        = var.vcpu_per_node
  memory      = var.memory_mb_per_node
  memory_unit = "MiB"
  running     = true
  autostart   = true

  cpu = {
    mode = "host-passthrough"
  }

  features = {
    acpi = true
    apic = {}
  }

  clock = {
    offset = "utc"
  }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    boot_devices = [
      {
        dev = "hd"
      }
    ]
  }

  devices = {
    disks = [
      {
        device = "disk"
        driver = {
          name = "qemu"
          type = "qcow2"
        }
        source = {
          volume = {
            pool   = libvirt_pool.kvm.name
            volume = libvirt_volume.node_disk[each.key].name
          }
        }
        target = {
          dev = "vda"
          bus = "virtio"
        }
      },
      {
        device = "cdrom"
        driver = {
          name = "qemu"
          type = "raw"
        }
        source = {
          volume = {
            pool   = libvirt_pool.kvm.name
            volume = libvirt_volume.cloudinit[each.key].name
          }
        }
        target = {
          dev = "sda"
          bus = "sata"
        }
      }
    ]

    interfaces = [
      {
        mac = {
          address = each.value.mac
        }
        model = {
          type = "virtio"
        }
        source = {
          network = {
            network = libvirt_network.kvm.name
          }
        }
        wait_for_ip = {
          source  = "lease"
          timeout = 180
        }
      }
    ]

    serials = [
      {
        target = {
          type = "isa-serial"
          port = 0
        }
      }
    ]

    consoles = [
      {
        target = {
          type = "serial"
          port = 0
        }
      }
    ]
  }
}

resource "terraform_data" "wait_for_k3s" {
  triggers_replace = [
    for k in sort(keys(local.nodes)) : libvirt_domain.node[k].id
  ]

  input = {
    server_ip       = local.server_ip
    ssh_key_path    = local_sensitive_file.ssh_private_key.filename
    kubeconfig_path = local.kubeconfig_path
    node_count      = var.node_count
  }

  provisioner "local-exec" {
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
      mkdir -p "$(dirname "${self.input.kubeconfig_path}")"

      SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -i ${self.input.ssh_key_path}"

      echo "Waiting for SSH on ${self.input.server_ip}..."
      ssh_ready=0
      for i in $(seq 1 60); do
        if ssh $SSH_OPTS ubuntu@${self.input.server_ip} "true" 2>/dev/null; then
          ssh_ready=1
          break
        fi
        sleep 3
      done
      if [[ "$ssh_ready" -ne 1 ]]; then
        echo "ERROR: Timed out waiting for SSH on ${self.input.server_ip}." >&2
        exit 1
      fi

      if ! ssh $SSH_OPTS ubuntu@${self.input.server_ip} "test -r /etc/rancher/k3s/k3s.yaml" 2>/dev/null; then
        echo "Checking outbound internet access from ${self.input.server_ip} (required for K3s install)..."
        if ! ssh $SSH_OPTS ubuntu@${self.input.server_ip} "curl -sfI --max-time 10 https://get.k3s.io >/dev/null" 2>/dev/null; then
          echo "ERROR: KVM VM ${self.input.server_ip} cannot reach https://get.k3s.io (outbound forwarding/NAT blocked on host)." >&2
          echo "If system docker.service is active, it sets iptables-legacy FORWARD to DROP while libvirt uses nftables." >&2
          echo "Fix on host, then run 'make kvm-down && make kvm-up':" >&2
          echo "  sudo iptables-legacy -I FORWARD -i virbr+ -j ACCEPT" >&2
          echo "  sudo iptables-legacy -I FORWARD -o virbr+ -j ACCEPT" >&2
          echo "(Or if using rootless Docker exclusively: sudo systemctl disable --now docker.service docker.socket)" >&2
          exit 1
        fi
      fi

      echo "Waiting for K3s API kubeconfig on ${self.input.server_ip}..."
      for i in $(seq 1 90); do
        if ssh $SSH_OPTS ubuntu@${self.input.server_ip} "test -r /etc/rancher/k3s/k3s.yaml" 2>/dev/null; then
          break
        fi
        ci_status=$(ssh $SSH_OPTS ubuntu@${self.input.server_ip} "cloud-init status 2>/dev/null | awk '{print \$2}'" 2>/dev/null || true)
        if [[ "$ci_status" == "done" || "$ci_status" == "error" ]]; then
          if ! ssh $SSH_OPTS ubuntu@${self.input.server_ip} "test -r /etc/rancher/k3s/k3s.yaml" 2>/dev/null; then
            echo "ERROR: cloud-init finished (status=$${ci_status}) on ${self.input.server_ip} without installing K3s." >&2
            ssh $SSH_OPTS ubuntu@${self.input.server_ip} "sudo tail -n 30 /var/log/cloud-init-output.log" >&2 || true
            exit 1
          fi
        fi
        sleep 5
      done

      ssh $SSH_OPTS ubuntu@${self.input.server_ip} "cat /etc/rancher/k3s/k3s.yaml" \
        | sed "s|https://127.0.0.1:6443|https://${self.input.server_ip}:6443|g" \
        > "${self.input.kubeconfig_path}"
      chmod 600 "${self.input.kubeconfig_path}"

      echo "Waiting for all ${self.input.node_count} K3s KVM node(s) to register and become Ready..."
      for i in $(seq 1 60); do
        ready_count=$(kubectl --kubeconfig "${self.input.kubeconfig_path}" get nodes --no-headers 2>/dev/null | awk '$2=="Ready"' | wc -l || echo 0)
        if [[ "$ready_count" -ge "${self.input.node_count}" ]]; then
          echo "All ${self.input.node_count} K3s KVM node(s) Ready."
          exit 0
        fi
        sleep 5
      done

      echo "Timed out waiting for ${self.input.node_count} Ready K3s KVM nodes." >&2
      kubectl --kubeconfig "${self.input.kubeconfig_path}" get nodes -o wide >&2 || true
      exit 1
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/usr/bin/env", "bash", "-c"]
    command     = "rm -f \"${self.input.kubeconfig_path}\""
  }

  depends_on = [libvirt_domain.node]
}
