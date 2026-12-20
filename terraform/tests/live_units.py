"""Check actual Terragrunt includes, backend keys and sources without AWS access."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
tg = os.environ.get("TERRAGRUNT", "terragrunt")
with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp).resolve()
    subprocess.run(["git", "init", "-q", str(repo)], check=True)
    live = repo / "terraform/live"
    shutil.copytree(root / "live", live, ignore=shutil.ignore_patterns(".terragrunt-cache", ".terraform", "*.tfstate*"))
    for color in ("red", "green", "yellow"):
        page = Path("apps") / color / "index.html"
        (repo / page.parent).mkdir(parents=True)
        shutil.copy(root.parent / page, repo / page)
    env = dict(PATH=os.environ["PATH"], HOME=str(repo), AWS_EC2_METADATA_DISABLED="true",
               EKS_PUBLIC_ACCESS_CIDRS_DEV="192.0.2.1/32")
    for name in ("dev", "stage", "prod"):
        folder = live / name
        subprocess.run([tg, "graph-dependencies", "--terragrunt-no-auto-init"], cwd=folder, env=env,
                       check=True, stdout=subprocess.DEVNULL)
        # Stub dependency units so render-json never attempts remote output reads.
        units = {p: p.read_text() for p in folder.glob("*/terragrunt.hcl")}
        assert units
        for p in units:
            p.write_text("locals { offline = true }\n")
        for p, text in units.items():
            p.write_text(text)
            out = repo / "result.json"
            subprocess.run([tg, "render-json", "--terragrunt-no-auto-init", "--terragrunt-non-interactive",
                            "--terragrunt-json-out", str(out)], cwd=p.parent, env=env, check=True)
            data = json.loads(out.read_text())
            unit = p.parent.name
            source = Path(data["terraform"]["source"]).resolve()
            assert source.parent == repo / "terraform/modules", source
            assert source.name[3:] == unit and (root / "modules" / source.name / "main.tf").exists(), source
            assert data["remote_state"]["config"]["key"] == f"{name}/{unit}/terraform.tfstate"
            if unit == "eks" and name == "dev":
                assert data["inputs"]["public_access_cidrs"] == ["192.0.2.1/32"]
            p.write_text("locals { offline = true }\n")
        print(name, len(units), "units passed")
