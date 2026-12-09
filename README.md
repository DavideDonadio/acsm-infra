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
  |-- ACSM (Docker container on ARM64, data volume /opt/acsm:/data)
  |-- sysctl: UDP socket buffer tuning (/etc/sysctl.d/99-acsm-network.conf)
  +-- cron: DuckDNS IP update every 3 minutes & weekly ACSM auto-update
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
│       ├── docker/                      # Docker Engine & Compose v2 installation
│       ├── acsm/                        # ACSM Docker Compose deployment & auto-updater
│       ├── nginx/                       # Nginx + Certbot packages, reverse proxy template
│       └── duckdns/                     # DuckDNS update script & cron job
├── docker/
│   └── acsm/
│       └── Dockerfile                   # Multi-stage ARM64 ACSM image
├── scripts/
│   └── update-acsm.sh                   # Automated ACSM updater with backup & rollback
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
- **AWS account & AWS CLI** configured with an active session/profile (e.g., `aws login --profile acsm-lab`), plus an existing VPC, subnet, and EC2 SSH key pair
- **Ansible** (`ansible-core`) and `ansible-lint`, with SSH access to the target host as `ubuntu`
- **DuckDNS account** with a configured subdomain and API token
- **ACSM License (`ACSM.License`)** obtained from Emperor Servers

---

## Usage

Follow these steps in order when setting up from scratch:

### Step 1: Provision AWS Infrastructure (Terraform)

```bash
cd terraform/aws
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your AWS profile, VPC/subnet/AMI IDs, key name, and SSH CIDRs

terraform init
terraform plan
terraform apply
terraform output
```

- `terraform.tfstate`, `.backup` files, `.terraform/`, and `terraform.tfvars` are excluded via `.gitignore`.
- `aws_instance.ac_server` includes `ignore_changes = [associate_public_ip_address]` so `terraform plan` does not attempt replacement when the instance is stopped and AWS temporarily releases its ephemeral public IP.

### Step 2: Prepare Ansible Variables & ACSM License

1. Update `ansible/inventory/hosts.yml` and `ansible/group_vars/all/vars.yml` with your DuckDNS domain and subdomain.
2. Replace `ansible/group_vars/all/vault.yml` with your own encrypted Vault file containing `vault_duckdns_token`:

   ```bash
   cd ansible
   rm -f group_vars/all/vault.yml
   ansible-vault create group_vars/all/vault.yml
   # Add: vault_duckdns_token: "your-duckdns-token"
   ```

   *(To edit an existing Vault file later, run `ansible-vault edit group_vars/all/vault.yml`.)*
3. Copy your `ACSM.License` to `/opt/acsm/ACSM.License` on the EC2 instance (owned by `ubuntu:ubuntu`).

### Step 3: Configure & Deploy the Server (Ansible)

Verify SSH and Python connectivity:

```bash
ansible all -m ping
```

Preview changes without modifying the server:

```bash
ansible-playbook playbook.yml --ask-vault-pass --check --diff
```

Apply configuration (installs Docker, builds & starts the ACSM container, configures `sysctl`, Nginx, and DuckDNS):

```bash
ansible-playbook playbook.yml --ask-vault-pass
```

### Updates & Persistence

- **Data persistence:** `config.yml`, `ACSM.License`, `server_manager.db`, and `assetto/` live on the host in `/opt/acsm` (mounted into the container at `/data`), and Let's Encrypt certificates stay on the server—none of these are stored in Git.
- **Automatic updates:** A weekly cron job (Sundays at 04:00 UTC) runs `/opt/acsm-docker/update-acsm.sh`, which probes Emperor Servers' download endpoint for the next release (`patch+1`, `minor+1`, `major+1`), backs up `/opt/acsm` to `/opt/acsm-backups/` (retaining the latest 3), rebuilds the container, and automatically rolls back if the healthcheck fails.
- **Manual updates:** Run the updater anytime over SSH:

  ```bash
  # Check for the next release automatically
  /opt/acsm-docker/update-acsm.sh

  # Or pin a specific version
  /opt/acsm-docker/update-acsm.sh 2.5.1
  ```

---

## CI/CD (GitHub Actions)

- **Terraform CI** (`.github/workflows/terraform.yml`): Triggers on changes to `terraform/**` and runs `terraform fmt -check -recursive`, `terraform init -backend=false`, and `terraform validate` without requiring AWS credentials.
- **Ansible CI** (`.github/workflows/ansible.yml`): Triggers on changes to `ansible/**` and runs `ansible-playbook playbook.yml --syntax-check` and `ansible-lint`.

---

## Planned Improvements

- Monitoring and dashboards with Prometheus (`node_exporter`) and Grafana
- Certbot automated renewal verification (`certbot renew --dry-run`)
