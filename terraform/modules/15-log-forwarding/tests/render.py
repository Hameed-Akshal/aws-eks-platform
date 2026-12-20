"""Offline chart integration tests. Run with Helm 3, PyYAML and jsonschema."""
import json
import os
from pathlib import Path
import shlex
import subprocess

import jsonschema
import yaml

modules = Path(__file__).resolve().parents[2]
helm = os.environ.get("HELM", "helm")


def render(chart, values):
    args = [helm, "template", "test", str(chart), "--namespace", "elastic-logs", "-f", "-"]
    return list(yaml.safe_load_all(subprocess.check_output(args, input=json.dumps(values).encode())))


def resource(items, kind):
    return next(item for item in items if item["kind"] == kind)


def schema_check(obj, schema):
    jsonschema.Draft4Validator(schema).validate(obj)
    if isinstance(obj, dict) and "properties" in schema and not schema.get("x-kubernetes-preserve-unknown-fields"):
        for key, value in obj.items():
            if key not in schema["properties"]:
                raise AssertionError(f"Unexpected ECK property {key}")
            schema_check(value, schema["properties"][key])
    elif isinstance(obj, list) and "items" in schema:
        for value in obj:
            schema_check(value, schema["items"])


operator = os.environ.get("ECK_CHART")
schemas = {}
if operator:
    for item in render(operator, {}):
        if item and item["kind"] == "CustomResourceDefinition":
            for version in item["spec"]["versions"]:
                schemas[item["spec"]["names"]["kind"], version["name"]] = version["schema"]["openAPIV3Schema"]

for logstash in (False, True):
    for snapshots in (False, True):
        values = {"logstash": logstash, "nodes": 3, "retentionDays": 30, "monitor": snapshots}
        if snapshots:
            values["snapshot"] = dict(region="us-east-2", bucket="test-logs", prefix="example",
                                      role_arn="arn:aws:iam::123456789012:role/example")
        stack = render(modules / "14-elastic-stack/chart", values)
        for item in stack:
            if operator and "elastic.co/" in item["apiVersion"]:
                schema_check(item, schemas[item["kind"], item["apiVersion"].split("/")[1]])
        assert any(x["kind"] == "Logstash" for x in stack) == logstash
        assert any(x["kind"] == "ServiceMonitor" for x in stack) == snapshots
        es = resource(stack, "Elasticsearch")["spec"]
        assert es["volumeClaimDeletePolicy"] == "DeleteOnScaledownOnly"
        assert es["nodeSets"][0]["count"] == 3
        assert resource(stack, "Kibana")["spec"]["http"]["service"]["spec"]["type"] == "ClusterIP"
        job = resource(stack, "Job")["spec"]["template"]["spec"]["containers"][0]["args"][0]
        subprocess.run(["sh", "-n"], input=job.encode(), check=True)
        requests = [shlex.split(line) for line in job.splitlines() if line.startswith("put ")]
        payloads = {path: json.loads(body) for _, path, body in requests}
        assert ("_slm/policy/platform-daily" in payloads) == snapshots
        assert payloads["_ilm/policy/platform-logs"]["policy"]["phases"]["delete"]["min_age"] == "30d"

for loki, elastic, logstash in [(True, False, False), (False, True, False),
                                 (True, True, False), (True, True, True)]:
    agent = render(modules / "15-log-forwarding/chart",
                   dict(loki=loki, elastic=elastic, logstash=logstash, monitor=True))
    config = resource(agent, "ConfigMap")["data"]["fluent-bit.conf"]
    assert config.count("[OUTPUT]") == int(loki) + int(elastic)
    assert ("Name loki" in config) == loki
    assert ("Name es" in config) == (elastic and not logstash)
    assert ("Name http" in config) == logstash
    assert ("tls.verify_hostname On" in config) == elastic
    assert ("HTTP_Passwd" in config) == (elastic and not logstash)
    assert resource(agent, "DaemonSet")["spec"]["template"]["spec"]["automountServiceAccountToken"] is False
    assert resource(agent, "ServiceMonitor")
print("Passed 8 chart combinations. ECK CRD validation:", bool(operator))
