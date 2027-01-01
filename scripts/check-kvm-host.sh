#!/usr/bin/env bash
set -euo pipefail

export PATH="$PATH:/usr/sbin:/sbin"

# Host preflight check for Hybrid KVM / libvirt networking (system Docker vs libvirt nftables).
# Modes:
#   --mode warn      Non-fatal advisory check (used by 'make test')
#   --mode preflight Pre-flight check before 'make kvm-up' (fails on hard blockers, verifies iptables if root/sudo -n, warns otherwise)
#   --mode verify    Advisory/diagnostic check before 'make kvm-verify'
#   --mode self-test Unit self-test verifying remediation output (used by 'make test')

MODE="preflight"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)
      MODE="${2:-preflight}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--mode warn|preflight|verify]" >&2
      exit 2
      ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SSH_KEY="${ROOT_DIR}/.state/id_ed25519_kvm"
KVM_SERVER_IP="${KVM_SERVER_IP:-192.168.124.11}"

print_iptables_fix() {
  cat >&2 <<'EOF'
  Fix (run on host):
    sudo iptables-legacy -I FORWARD -i virbr+ -j ACCEPT
    sudo iptables-legacy -I FORWARD -o virbr+ -j ACCEPT
  (Or, if you only use rootless Docker on this host, disable system Docker permanently:
    sudo systemctl disable --now docker.service docker.socket)
EOF
}

if [[ "$MODE" == "self-test" ]]; then
  fix_out="$(print_iptables_fix 2>&1)"
  echo "$fix_out" | grep -q "sudo iptables-legacy -I FORWARD -i virbr+ -j ACCEPT" || { echo "ERROR: Missing -i virbr+ fix in remediation output" >&2; exit 1; }
  echo "$fix_out" | grep -q "sudo iptables-legacy -I FORWARD -o virbr+ -j ACCEPT" || { echo "ERROR: Missing -o virbr+ fix in remediation output" >&2; exit 1; }
  echo "  [OK] KVM host forwarding check self-test passed (iptables-legacy virbr+ remediation verified)."
  exit 0
fi

check_iptables_virbr_rules() {
  local ipt_cmd=()
  if [[ "$(id -u)" -eq 0 ]]; then
    ipt_cmd=(iptables-legacy)
  elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    ipt_cmd=(sudo -n iptables-legacy)
  else
    return 2 # Cannot inspect iptables without sudo
  fi

  if ! command -v iptables-legacy >/dev/null 2>&1; then
    return 0
  fi

  local policy
  policy=$("${ipt_cmd[@]}" -S FORWARD 2>/dev/null | awk '$1=="-P" && $2=="FORWARD" {print $3}' || true)
  if [[ "$policy" != "DROP" ]]; then
    return 0
  fi

  if "${ipt_cmd[@]}" -C FORWARD -i virbr+ -j ACCEPT >/dev/null 2>&1 \
    && "${ipt_cmd[@]}" -C FORWARD -o virbr+ -j ACCEPT >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

check_live_vm_outbound() {
  if [[ ! -r "$SSH_KEY" ]]; then
    return 2
  fi
  local ssh_opts=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=3 -o BatchMode=yes -i "$SSH_KEY")
  if ! ssh "${ssh_opts[@]}" "ubuntu@${KVM_SERVER_IP}" "true" >/dev/null 2>&1; then
    return 2
  fi
  if ssh "${ssh_opts[@]}" "ubuntu@${KVM_SERVER_IP}" "curl -sfI --max-time 5 https://get.k3s.io >/dev/null" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

# In warn mode ('make test'), stay silent if libvirt isn't installed/configured on this host.
has_libvirt_sock=0
if [[ -S /var/run/libvirt/libvirt-sock || -S /var/run/libvirt/virtqemud-sock ]]; then
  has_libvirt_sock=1
fi

if [[ "$MODE" == "preflight" ]]; then
  if [[ ! -e /dev/kvm ]]; then
    echo "WARN: /dev/kvm not found on host; Nested KVM requires host virtualization support." >&2
  fi
  if [[ "$has_libvirt_sock" -eq 0 ]]; then
    echo "ERROR: No libvirt socket found at /var/run/libvirt/{libvirt-sock,virtqemud-sock}." >&2
    echo "  Start libvirt first (e.g. sudo systemctl enable --now virtqemud.socket virtnetworkd.socket virtstoraged.socket)." >&2
    exit 1
  fi
  if [[ -r /proc/sys/net/ipv4/ip_forward ]]; then
    ip_fwd=$(cat /proc/sys/net/ipv4/ip_forward)
  else
    ip_fwd=$(sysctl -n net.ipv4.ip_forward 2>/dev/null || echo "")
  fi
  if [[ "$ip_fwd" == "0" ]]; then
    echo "WARN: Host net.ipv4.ip_forward=0 (virtnetworkd normally enables this when starting the NAT network; if VMs lack internet, run: sudo sysctl -w net.ipv4.ip_forward=1)." >&2
  fi
fi

# Check system Docker + libvirt iptables-legacy FORWARD DROP conflict
sys_docker_active=0
if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet docker.service 2>/dev/null; then
  sys_docker_active=1
fi

if [[ "$has_libvirt_sock" -eq 1 && "$sys_docker_active" -eq 1 ]]; then
  rc=0
  check_iptables_virbr_rules || rc=$?

  if [[ "$rc" -eq 0 ]]; then
    echo "  [OK] Host iptables-legacy FORWARD rules allow libvirt virbr+ traffic."
  elif [[ "$rc" -eq 1 ]]; then
    level="WARN"
    [[ "$MODE" == "preflight" || "$MODE" == "verify" ]] && level="ERROR"
    echo "${level}: System docker.service sets iptables-legacy FORWARD policy to DROP and virbr+ ACCEPT rules are missing." >&2
    echo "  Libvirt KVM VMs will not have outbound internet access to download K3s/container images." >&2
    print_iptables_fix
    if [[ "$MODE" == "preflight" || "$MODE" == "verify" ]]; then
      exit 1
    fi
  else
    # Non-root without passwordless sudo: probe a live VM if one is running, otherwise warn clearly.
    vm_rc=0
    check_live_vm_outbound || vm_rc=$?
    if [[ "$vm_rc" -eq 0 ]]; then
      echo "  [OK] Verified outbound internet connectivity from KVM VM (${KVM_SERVER_IP})."
    elif [[ "$vm_rc" -eq 1 ]]; then
      level="WARN"
      [[ "$MODE" == "preflight" || "$MODE" == "verify" ]] && level="ERROR"
      echo "${level}: KVM VM (${KVM_SERVER_IP}) cannot reach https://get.k3s.io while system docker.service is active!" >&2
      echo "  System Docker sets iptables-legacy FORWARD to DROP while virtnetworkd uses nftables." >&2
      print_iptables_fix
      if [[ "$MODE" == "preflight" || "$MODE" == "verify" ]]; then
        exit 1
      fi
    else
      echo "WARN: System docker.service is active alongside libvirt (cannot inspect iptables-legacy without sudo)." >&2
      echo "  If 'make kvm-up' stalls in wait_for_k3s or VMs lack internet access, ensure virbr+ forwarding is allowed:" >&2
      print_iptables_fix
    fi
  fi
fi
