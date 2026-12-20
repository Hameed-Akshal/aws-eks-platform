"""Offline Terragrunt v0.67.16 smoke test. No state, AWS credentials or cluster required."""
import json
import os
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

live = Path(__file__).resolve().parents[1] / "live"
tg = os.getenv("TERRAGRUNT", "terragrunt")
units = {"istio-kiali": "16-istio-kiali", "addons": "05-addons", "observability": "10-observability",
         "elastic-stack": "14-elastic-stack", "log-forwarding": "15-log-forwarding"}


def render(folder, unit, valid=True):
    dest = folder / unit / "render.json"
    result = subprocess.run([tg, "render-json", "--terragrunt-no-auto-init", "--terragrunt-non-interactive",
                             "--terragrunt-json-out", str(dest)], cwd=folder / unit, capture_output=True, text=True)
    if not valid:
        assert result.returncode != 0, "Invalid configuration accepted"
        return
    if result.returncode:
        raise RuntimeError(result.stderr[-1500:])
    data = json.loads(dest.read_text())
    assert Path(data["terraform"]["source"]).name == units[unit]
    return data["inputs"]


with TemporaryDirectory() as temp:
    root = Path(temp) / "terraform" / "live"
    shutil.copytree(live.parents[1] / "apps", Path(temp) / "apps")
    shutil.copytree(live / "_envcommon", root / "_envcommon")
    # Replace remote state and unrelated units before invoking Terragrunt.
    stub = "locals { offline = true }\n"
    (root / "terragrunt.hcl").write_text(stub)
    for env, mode in [("dev", "none"), ("stage", "both"), ("prod", "both")]:
        folder = root / env
        folder.mkdir()
        for dep in ["eks", "node-group", "vpc"]:
            (folder / dep).mkdir()
            (folder / dep / "terragrunt.hcl").write_text(stub)
        for unit in units:
            (folder / unit).mkdir()
            shutil.copy(live / env / unit / "terragrunt.hcl", folder / unit)
        config = folder / "env.hcl"
        shutil.copy(live / env / "env.hcl", config)
        assert render(folder, "addons")["grafana_loki_enabled"] == (mode == "both")
        (folder / "addons/terragrunt.hcl").write_text(stub)
        assert render(folder, "observability")["enable_loki"] == (mode == "both")
        assert render(folder, "elastic-stack")["logging_backend"] == mode
        assert render(folder, "log-forwarding")["logging_backend"] == mode
        lab = render(folder, "istio-kiali")
        assert lab["environment"] == env and lab["mode"] == "off"
        assert lab["weights"] == {"green": 70, "red": 20, "yellow": 10}
        assert lab["kiali"] == (env != "prod") and lab["monitor"]
        for color in lab["weights"]:
            assert lab["pages"][color] == (live.parents[1] / "apps" / color / "index.html").read_text()
        print(env, mode)
    initial = config.read_text()
    for mode in ("elastic", "loki", "none"):
        config.write_text(initial.replace('logging_backend = "both"', f'logging_backend = "{mode}"'))
        route = render(folder, "observability")
        assert route["enable_loki"] == (mode == "loki") and route["enable_tempo"]
        assert route["retain_loki_storage"]
    for setting in ['logging_backend = "typo"', 'logging_backend = "both"\n  enable_loki = false']:
        config.write_text(initial.replace('logging_backend = "both"', setting))
        render(folder, "elastic-stack", valid=False)
    print("Route changes, storage retention and invalid inputs passed")
