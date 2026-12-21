# Feature specification · Synthetic availability on Kind

## User story

As a platform learner, I can see whether each color page responds to an
HTTP probe and how failure consumes its SLO budget without an AWS account.

## Acceptance criteria

- Blackbox Exporter probes the green, red and yellow HTTP paths. Prometheus
  keeps a separate synthetic availability series for each color.
- Sloth generates a 99.9% objective, burn rate and remaining error-budget
  series per color. Healthy probes start with full budgets.
- A bounded green outage consumes only green's budget. Green returns to
  healthy after restoration, and its budget still reflects recent failures.
- The generated rules return no budget before observations exist.
- CI exercises the drill on disposable Kind without AWS credentials.
