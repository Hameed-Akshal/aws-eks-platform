"""Validate dev deployment settings before requesting credentials or changing state."""
import ipaddress
import os
import re
import sys
from pathlib import Path


def setting(file, key):
    text = (Path(__file__).resolve().parents[2] / "terraform/live" / file).read_text()
    match = re.search(rf'^\s*{key}\s*=\s*"([^"]+)"', text, re.M)
    if not match:
        raise ValueError(f"Missing {key} in {file}")
    return match[1]


def errors(env):
    if env.get("AWS_REGION") != setting("dev/env.hcl", "region"):
        yield "AWS_REGION must match the configured dev region"
    account = setting("account.hcl", "account_id")
    if not re.fullmatch(rf"arn:aws:iam::{account}:role/[\w+=,.@/-]+", env.get("AWS_DEV_APPLY_ROLE", "")):
        yield "AWS_DEV_APPLY_ROLE must be a dev account IAM role ARN"
    try:
        for item in env.get("EKS_PUBLIC_ACCESS_CIDRS_DEV", "").split(","):
            if "/" not in item or item != item.strip():
                raise ValueError
            network = ipaddress.IPv4Network(item)
            if not network.prefixlen or not network.is_global or network.is_multicast:
                raise ValueError
    except ValueError:
        yield "EKS_PUBLIC_ACCESS_CIDRS_DEV requires approved public IPv4 CIDRs separated by commas without spaces"


if __name__ == "__main__":
    problems = list(errors(os.environ))
    for problem in problems:
        print(f"::error::{problem}")
    sys.exit(bool(problems))
