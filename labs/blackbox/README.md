# Blackbox probes and Sloth SLOs on Kind

Prometheus scrapes Blackbox Exporter every five seconds for each color URL.
The exporter checks HTTP 200 without following redirects.

| Color | Probe target |
|---|---|
| Green | `green-service` at `/green/index.html` |
| Red | `red-service` at `/red/index.html` |
| Yellow | `yellow-service` at `/yellow/index.html` |

Sloth 0.16.0 generates separate **99.9% synthetic availability objectives**
over 30 days. Failed probes consume the 0.1% budget. A remaining budget
of 1 is full, 0 is exhausted and a negative value indicates overspend.
An absent probe produces no data until samples arrive. Results from a
short lab reflect only its observed history. Paging and ticket alerts
are disabled. The [ingress request SLO](../../monitoring/slo/README.md)
uses different inputs and remains separate.

## Run the drill

Start Docker and install the [Kind prerequisites](../kind/README.md) plus
Python 3. From the repository root run

```sh
bash labs/blackbox/lab.sh up
```

The script creates `color-app-slo`, verifies the existing HTML, and checks
that all probes are healthy and budgets are full. It scales green to zero
only in the disposable cluster. CI requires a failed green probe and
negative green budget while red and yellow remain healthy with full
budgets. The drill restores green and checks probe recovery. Recent
failed samples still count toward its budget. Cleanup attempts to restore
green if the drill stops during the fault.

The lab reads Prometheus through a temporary loopback port-forward. Its
output includes the probes and budgets for all three phases. The Kind
cluster remains available for inspection until you run

```sh
bash labs/blackbox/lab.sh down
```

CI deletes the cluster on exit.

## Test generated rules without Docker

With Sloth 0.16.0 and promtool installed, run from the repository root.

```sh
rules_dir=$(mktemp -d)
sloth generate -i labs/blackbox/slo.yaml -o "$rules_dir/rules.yaml"
cp labs/blackbox/slo.test.yaml "$rules_dir/"
promtool check rules "$rules_dir/rules.yaml"
promtool test rules "$rules_dir/slo.test.yaml"
rm -r "$rules_dir"
```

[Specification](../../specs/008-blackbox-sloth/spec.md) ·
[Plan](../../specs/008-blackbox-sloth/plan.md) ·
[Tasks](../../specs/008-blackbox-sloth/tasks.md)
