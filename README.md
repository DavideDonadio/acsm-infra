# ACSM Infrastructure (AWS)

Reproducible infrastructure-as-code and configuration management for an independent deployment of **Assetto Corsa Server Manager (ACSM)** on AWS.

This project separates cloud provisioning (**Terraform**), OS and application configuration (**Ansible**), and automated validation (**GitHub Actions**). It is an independent AWS lab environment and does not touch any external production infrastructure.

---

## Architecture

```text
Internet
  |
  |  HTTPS :443 (acsm-aws.duckdns.org)
  v
AWS EC2 — AC-SERVER (t4g.small / ARM64 / Ubuntu 24.04 LTS / eu-north-1)
  |-- Security Group: TCP 80, 443 (0.0.0.0/0); TCP 22 (restricted IPv4/IPv6)
  |-- Nginx: TLS termination (Let's Encrypt / Certbot) & HTTP->HTTPS redirect
  |     |
  |     |  HTTP 127.0.0.1:8772
  |     v
  |-- ACSM (systemd service: acsm.service, running as ubuntu in /opt/acsm)
  |-- sysctl: UDP socket buffer tuning (/etc/sysctl.d/99-acsm-network.conf)
  +-- cron: DuckDNS IP update every 3 minutes (~/duckdns/duck.sh)
```

### Key Design Decisions
- **Graviton (`t4g.small` ARM64):** Cost-efficient compute capable of running ACSM natively.
- **No direct exposure of ACSM:** ACSM binds only to `127.0.0.1:8772`; all external web traffic passes through Nginx on port `443`.
- **Dynamic DNS over Elastic IP:** Because an ephemeral public IPv4 address changes when a stopped EC2 instance starts, a cron job updates `acsm-aws.duckdns.org` every 3 minutes.
- **Security baselines:** IMDSv2 required (`http_tokens = "required"`), encrypted `gp3` root volume (20 GiB), SSH restricted to specific IPv4/IPv6 CIDRs, and `prevent_destroy = true` on the EC2 instance and Security Group.

---

## Repository Structure

```text
acsm-infrastructure/
├── .github/
│   └── workflows/
│       ├── ansible.yml                  # Syntax check and ansible-lint on push/PR
│       └── terraform.yml                # fmt -check, init -backend=false, validate
├── ansible/
│   ├── ansible.cfg
│   ├── group_vars/
│   │   └── all/
│   │       ├── vars.yml                 # Non-secret configuration variables
│   │       └── vault.yml                # AES-256 encrypted secrets (Ansible Vault)
│   ├── inventory/
│   │   └── hosts.yml
│   ├── playbook.yml
│   └── roles/
│       ├── base/                        # Kernel UDP buffer sysctl tuning
│       ├── acsm/                        # /opt/acsm directory & acsm.service systemd unit
│       ├── nginx/                       # Nginx + Certbot packages, reverse proxy template
│       └── duckdns/                     # DuckDNS update script & cron job
├── terraform/
│   └── aws/
│       ├── main.tf                      # EC2 instance, Security Group, SG rules
│       ├── variables.tf                 # Input variable declarations
│       ├── outputs.tf                   # Instance ID, public IP, state, SG ID
│       ├── terraform.tfvars.example     # Template for local variable values
│       └── .terraform.lock.hcl          # Locked AWS provider version
└── .gitignore
```

---

## Prerequisites

- **Terraform** `>= 1.10.0` (with AWS provider `~> 6.0`)
- **AWS CLI** configured with an active session/profile (e.g., `aws login --profile acsm-lab`)
- **Ansible** (`ansible-core`) and `ansible-lint`
- SSH access to the target host as `ubuntu`

---

## Usage

### 1. Terraform (AWS Infrastructure)

```bash
cd terraform/aws
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your profile, VPC/subnet/AMI IDs, key name, and SSH CIDRs

terraform init
terraform plan
terraform apply
terraform output
```

**Notes:**
- `terraform.tfstate`, `.backup` files, `.terraform/`, and `terraform.tfvars` are excluded via `.gitignore`.
- `aws_instance.ac_server` includes `ignore_changes = [associate_public_ip_address]` so `terraform plan` does not attempt replacement when the instance is stopped and AWS temporarily releases its ephemeral public IP.

### 2. Ansible (Server Configuration)

Verify connectivity:
```bash
cd ansible
ansible all -m ping
```

Dry-run with diff output:
```bash
ansible-playbook playbook.yml --ask-vault-pass --check --diff
```

Apply configuration:
```bash
ansible-playbook playbook.yml --ask-vault-pass
```

Edit encrypted secrets (`vault_duckdns_token`):
```bash
ansible-vault edit group_vars/all/vault.yml
```

**Note:** Proprietary/licensed ACSM files (`/opt/acsm/server-manager`, `config.yml`, `ACSM.License`) and Let's Encrypt certificates are kept on the server and never stored in Git.

---

## CI/CD (GitHub Actions)

- **Terraform CI** (`.github/workflows/terraform.yml`): Triggers on changes to `terraform/**` and runs `terraform fmt -check -recursive`, `terraform init -backend=false`, and `terraform validate` without requiring AWS credentials.
- **Ansible CI** (`.github/workflows/ansible.yml`): Triggers on changes to `ansible/**` and runs `ansible-playbook playbook.yml --syntax-check` and `ansible-lint`.

---

## Planned Improvements

- Monitoring and dashboards with Prometheus (`node_exporter`) and Grafana
- Containerization of ACSM on ARM64 with support for automatic updates
