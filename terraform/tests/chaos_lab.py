"""Render isolated LAB-004 units without contacting EKS or reading state."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    tree = Path(tmp).resolve() / "terraform"
    tree.mkdir()
    for color in ("green", "red", "yellow"):
        page = Path("apps") / color / "index.html"
        (tree.parent / page.parent).mkdir(parents=True)
        shutil.copy(root.parent / page, tree.parent / page)
    subprocess.run(["git", "init", "-q", str(tree)], check=True)
    shutil.copytree(root / "labs", tree / "labs", ignore=shutil.ignore_patterns(".terragrunt-cache", ".terraform"))
    (tree / "live").mkdir()
    shutil.copy(root / "live/account.hcl", tree / "live")
    for env in ("dev", "stage", "prod"):
        unit = tree / "labs" / env / "chaos-mesh"
        config = tree / "live" / env / "env.hcl"
        config.parent.mkdir()
        original = (root / "live" / env / "env.hcl").read_text()
        for mode in ("off", "baseline", "ready"):
            config.write_text(original.replace('chaos_lab_mode = "off"', f'chaos_lab_mode = "{mode}"'))
            dest = unit / "lab.json"
            subprocess.run([os.getenv("TERRAGRUNT", "terragrunt"), "render-json", "--terragrunt-log-level", "error", "--terragrunt-no-auto-init",
                            "--terragrunt-non-interactive", "--terragrunt-json-out", str(dest)], cwd=unit, check=True)
            result = json.loads(dest.read_text())
            assert Path(result["terraform"]["source"]).resolve() == tree / "modules/18-chaos-mesh"
            assert result["inputs"]["mode"] == mode and result["inputs"]["environment"] == env
            assert set(result["inputs"]["pages"]) == {"green", "red", "yellow"}
            assert result["remote_state"]["config"]["key"] == f"labs/{env}/chaos-mesh/terraform.tfstate"
        print(env, "configuration and state isolation passed")
