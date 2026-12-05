#!/usr/bin/env bash
set -euo pipefail

# Dry-run only. No installation, registration, AWS changes, or host changes.
required_commands=(aws curl jq kubectl helm tofu terragrunt)

printf '%s\n' "Private GitHub runner Linux preflight (dry-run)"
printf '%s\n' "==============================================="

if [[ "$(uname -s)" == "Linux" ]]; then
  printf 'PASS: Linux host (%s)\n' "$(uname -m)"
else
  printf 'FAIL: expected Linux, found %s\n' "$(uname -s)"
fi

for command_name in "${required_commands[@]}"; do
  if command -v "$command_name" >/dev/null 2>&1; then
    printf 'PASS: %s is installed\n' "$command_name"
  else
    printf 'FAIL: %s is missing\n' "$command_name"
  fi
done

if [[ -n "${AWS_REGION:-}" ]]; then
  printf 'PASS: AWS_REGION=%s\n' "$AWS_REGION"
else
  printf '%s\n' "WARN: AWS_REGION is not set"
fi

printf '%s\n' "Required labels: self-hosted linux eks-private"
printf '%s\n' "Required network: private EKS DNS/routing and HTTPS egress"
printf '%s\n' "Required registration: short-lived GitHub runner token"
printf '%s\n' "DRY RUN COMPLETE: no installation or registration performed"
