"""Render isolated LAB-003 units without contacting EKS or reading state."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    tree = Path(tmp).resolve()
    subprocess.run(["git", "init", "-q", str(tree)], check=True)
    shutil.copytree(root / "labs", tree / "labs", ignore=shutil.ignore_patterns(".terragrunt-cache", ".terraform"))
    (tree / "live").mkdir()
    shutil.copy(root / "live/account.hcl", tree / "live")
    for env in ("dev", "stage", "prod"):
        unit = tree / "labs" / env / "cilium-hubble"
        config = tree / "live" / env / "env.hcl"
        config.parent.mkdir()
        original = (root / "live" / env / "env.hcl").read_text()
        for mode in ("off", "cilium", "hubble"):
            config.write_text(original.replace('network_lab_mode = "off"', f'network_lab_mode = "{mode}"'))
            dest = unit / "lab.json"
            subprocess.run([os.getenv("TERRAGRUNT", "terragrunt"), "render-json", "--terragrunt-log-level", "error", "--terragrunt-no-auto-init",
                            "--terragrunt-non-interactive", "--terragrunt-json-out", str(dest)], cwd=unit, check=True)
            result = json.loads(dest.read_text())
            assert Path(result["terraform"]["source"]).resolve() == tree / "modules/17-cilium-hubble"
            assert result["inputs"]["mode"] == mode and result["inputs"]["environment"] == env
            assert not result["inputs"]["enable_ui"]
            assert result["remote_state"]["config"]["key"] == f"labs/{env}/cilium-hubble/terraform.tfstate"
        print(env, "configuration and state isolation passed")
