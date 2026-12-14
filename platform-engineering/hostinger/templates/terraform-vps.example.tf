# terraform-vps.example.tf — minimal pin for the Hostinger Terraform provider.
#
# !!! DANGER: `terraform apply` WITH A hostinger_vps RESOURCE PURCHASES A VPS (real money). !!!
# Always run `terraform plan`, have a human review it, and only then apply.
#
# Purpose : pin provider hostinger/hostinger 0.1.23 (Terraform >= 1.3) and show where VPS
#           resources go. Resource types known to exist: hostinger_vps, hostinger_vps_firewall,
#           hostinger_vps_firewall_activation, hostinger_vps_ssh_key,
#           hostinger_vps_post_install_script, hostinger_dns_record.
# Attributes: intentionally NOT filled in — read the registry docs
#           (https://registry.terraform.io/providers/hostinger/hostinger) for the exact
#           arguments of the version you pin. Do not guess them.
# Token   : inject from a secret manager per the provider docs; never commit it. The token has
#           no scopes (full account control).
# Module, state and plan discipline: see the terraform-iac skill.

terraform {
  required_version = ">= 1.3"

  required_providers {
    hostinger = {
      source  = "hostinger/hostinger"
      version = "0.1.23"
    }
  }
}

provider "hostinger" {
  # Authentication is NOT configured here on purpose: the provider's argument / env var name was
  # not verified (likely HOSTINGER_API_TOKEN, [UNVERIFIED]). Check the registry docs for 0.1.23
  # and inject the token from a secret manager (e.g. `op run -- terraform plan`).
}

# Uncomment only after reading the registry docs and confirming every argument.
# APPLYING THIS BUYS A VPS.
#
# resource "hostinger_vps" "example" {
#   # plan / data center / template / hostname arguments: see registry docs
# }
