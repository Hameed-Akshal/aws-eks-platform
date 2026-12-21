"""Check live Blackbox and Sloth recording rules during the Kind drill."""
import json
import math
import sys
import time
from urllib.error import URLError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, build_opener

COLORS = ("green", "red", "yellow")
OPENER = build_opener(ProxyHandler({}))


def values(base, expression, label, timestamp):
    query = urlencode({"query": expression, "time": timestamp})
    with OPENER.open(f"{base}/api/v1/query?{query}", timeout=4) as response:
        payload = json.load(response)
    if payload["status"] != "success" or payload["data"]["resultType"] != "vector":
        raise ValueError("Expected a successful Prometheus instant vector")
    samples = payload["data"]["result"]
    result = {sample["metric"][label]: float(sample["value"][1]) for sample in samples}
    if len(samples) != len(result) or any(not math.isfinite(value) for value in result.values()):
        raise ValueError("Expected one finite value per series")
    return result


def check(base, phase):
    now = time.time()
    probes = values(base, 'probe_success{job="color-http"}', "color", now)
    expected_probes = {color: int(phase != "failure" or color != "green") for color in COLORS}
    if probes != expected_probes:
        raise ValueError(f"Expected {expected_probes}, saw {probes}")

    series = {}
    for metric in ("slo:objective:ratio", "slo:period_burn_rate:ratio",
                   "slo:period_error_budget_remaining:ratio"):
        series[metric] = values(base, f'{metric}{{sloth_service="color-app-blackbox"}}', "sloth_slo", now)
    keys = {f"{color}-availability" for color in COLORS}
    if any(set(samples) != keys for samples in series.values()):
        raise ValueError("Waiting for three Sloth SLOs and their budget series")

    for color in COLORS:
        key = f"{color}-availability"
        objective = series["slo:objective:ratio"][key]
        budget = series["slo:period_error_budget_remaining:ratio"][key]
        burn = series["slo:period_burn_rate:ratio"][key]
        if not math.isclose(objective, 0.999, abs_tol=1e-9):
            raise ValueError(f"Unexpected objective for {key}: {objective}")
        if not math.isclose(budget, 1 - burn, abs_tol=1e-6):
            raise ValueError(f"Budget and period burn rate disagree for {key}")
        if phase == "baseline" or color != "green":
            if not math.isclose(budget, 1, abs_tol=1e-6):
                raise ValueError(f"Expected a full budget for {key}, saw {budget}")
        elif phase == "failure" and not budget < 0:
            raise ValueError(f"Waiting for green to overspend its budget, saw {budget}")
        elif phase == "recovery" and not budget < 1:
            raise ValueError("Recovered probe should still retain recent green failures")

    print(f"{phase}: probes={probes}, remaining budgets={series['slo:period_error_budget_remaining:ratio']}")


def main(base, phase):
    if phase not in {"baseline", "failure", "recovery"}:
        raise SystemExit("Expected baseline, failure or recovery")
    deadline = time.monotonic() + 120
    while True:
        try:
            check(base, phase)
            return
        except (ValueError, KeyError, URLError, TimeoutError) as error:
            if time.monotonic() >= deadline:
                raise SystemExit(str(error)) from error
            time.sleep(2)


if __name__ == "__main__":
    main(*sys.argv[1:])
