"""Bounded LAB-003 verification using kubectl and a local Hubble Relay tunnel."""
import argparse
from datetime import datetime, timezone
import ipaddress
import json
import subprocess
import time


def run(*args, expected=0):
    result = subprocess.run(args, timeout=20, text=True, capture_output=True)
    if result.returncode != expected:
        raise SystemExit(f"{args[0]} exited {result.returncode}, expected {expected}. {result.stderr.strip()}")
    return result.stdout.strip()


def check_target(env, region):
    cluster = json.loads(run("aws", "eks", "describe-cluster", "--name", f"{env}-lab-003",
                             "--region", region, "--output", "json"))["cluster"]
    server = run("kubectl", "config", "view", "--minify", "-o", "jsonpath={.clusters[0].cluster.server}")
    if cluster["endpoint"] != server or cluster.get("tags", {}).get("DisposableLab") != "LAB-003":
        raise SystemExit("Wrong cluster endpoint or missing disposable lab tag")
    for name in ("aws-node", "kube-proxy"):
        ds = json.loads(run("kubectl", "-n", "kube-system", "get", "ds", name, "-o", "json"))
        if ds["status"]["numberReady"] != ds["status"]["desiredNumberScheduled"] or not ds["status"]["numberReady"]:
            raise SystemExit(f"{name} is not ready")
        for container in ds["spec"]["template"]["spec"]["containers"]:
            if "network-policy-agent" in container["name"] or "aws-eks-nodeagent" in container["name"]:
                if "--enable-network-policy=false" not in container.get("args", []):
                    raise SystemExit("AWS network policy must be explicitly disabled on the lab cluster")
    print("Verified disposable EKS target, aws-node and kube-proxy")


def evidence(lines, source, destination, verdict):
    for line in lines.splitlines():
        flow = json.loads(line).get("flow", {})
        if (flow.get("verdict") == verdict
                and flow.get("source", {}).get("pod_name") == source
                and flow.get("destination", {}).get("pod_name") == destination
                and flow.get("l4", {}).get("TCP", {}).get("destination_port") == 8080
                and (verdict != "DROPPED" or flow.get("drop_reason_desc", "").upper().replace(" ", "_") == "POLICY_DENIED")):
            return True
    return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("environment", choices=["dev", "stage"])
    parser.add_argument("--region", required=True)
    parser.add_argument("--preflight", action="store_true")
    args = parser.parse_args()
    check_target(args.environment, args.region)
    if args.preflight:
        return
    k = ["kubectl", "-n", "flow-lab"]
    pods = {}
    for app in ("server", "allowed", "denied"):
        items = json.loads(run(*k, "get", "pods", "-l", f"app={app}", "-o", "json"))["items"]
        if len(items) != 1 or not all(s["ready"] for s in items[0]["status"]["containerStatuses"]):
            raise SystemExit(f"Wait for a single ready {app} pod")
        pods[app] = items[0]["metadata"]["name"]
        print(pods[app], ipaddress.IPv4Address(items[0]["status"]["podIP"]))
    service = run(*k, "get", "svc", "server", "-o", "jsonpath={.spec.clusterIP}")
    dns = "server.flow-lab.svc.cluster.local"
    since = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for app in ("allowed", "denied"):
        cmd = [*k, "exec", pods[app], "--"]
        if service not in run(*cmd, "nslookup", dns).split():
            raise SystemExit(f"DNS mismatch from {app}")
        code = run(*cmd, "curl", "--noproxy", "*", "--connect-timeout", "3", "--max-time", "5",
                   "-sS", "-o", "/dev/null", "-w", "%{http_code}", f"http://{dns}:8080/",
                   expected=0 if app == "allowed" else 28)
        if code != ("200" if app == "allowed" else "000"):
            raise SystemExit(f"Unexpected HTTP result from {app}: {code}")
    time.sleep(2)
    for app, verdict in (("allowed", "FORWARDED"), ("denied", "DROPPED")):
        lines = run("hubble", "observe", "--server", "127.0.0.1:4245", "--since", since,
                    "--from-pod", "flow-lab/" + pods[app], "--to-pod", "flow-lab/" + pods["server"],
                    "--verdict", verdict, "-o", "json")
        if not evidence(lines, pods[app], pods["server"], verdict):
            raise SystemExit(f"No matching {verdict} flow from {app}")
        print(pods[app], "->", pods["server"], "TCP/8080", verdict)


if __name__ == "__main__":
    main()
