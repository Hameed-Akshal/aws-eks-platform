# Loki alert runbook

<a id="high-error-log-rate"></a>
## High error-log rate

1. Read the namespace and alert window. In Grafana Explore query
   `{namespace="<namespace>"} |~ "(?i)(error|exception|panic|fatal)"`.
2. Compare the first unusual log time to the latest rollout and check app health.
   Separate one noisy pod from failures across the namespace.
3. Follow the app's normal incident or rollback procedure. Verify that the error
   rate drops below the rule threshold and the ruler resolves the alert.

<a id="pod-logging-stopped"></a>
## Pod logging stopped

1. Confirm that this namespace and workload are expected to emit logs. Compare
   fresh pod stdout to Grafana Explore results for the same namespace.
2. If stdout is present but Loki data is missing, check the configured
   log shipper and its authentication, routing, and retry logs. Check Loki
   readiness and look for rejected writes.
3. If the namespace disappears from the result set entirely, the current
   aggregate-equals-zero rule may return no series rather than fire. Use a
   separate expected-stream check to detect complete disappearance; do not
   treat the absence of an alert as proof of delivery.

## Dev-only smoke test

Use an existing dev cluster and an explicitly selected dev kubeconfig context.
Don't apply Terraform or generate load against stage or production.

1. Identify the existing Loki service with `kubectl --context <dev-context> -n <observability-namespace> get svc`.
   Port-forward it to localhost on port 3100 with
   `kubectl --context <dev-context> -n <observability-namespace> port-forward svc/<loki-service> 3100:3100`.
2. In a second shell, send one synthetic line directly to Loki:

   ```sh
   token="loki-smoke-$(date +%s)"
   ts="$(date +%s)000000000"
   printf '{"streams":[{"stream":{"namespace":"loki-smoke","job":"manual-smoke"},"values":[["%s","%s ERROR synthetic dev smoke"]]}]}' "$ts" "$token" |
     curl --fail --silent --show-error --header 'Content-Type: application/json' \
       --data-binary @- http://127.0.0.1:3100/loki/api/v1/push
   curl --fail --silent --show-error --get \
     --data-urlencode "query={namespace=\"loki-smoke\",job=\"manual-smoke\"} |= \"$token\"" \
     http://127.0.0.1:3100/loki/api/v1/query_range
   ```

3. Look for the token in the returned stream; a successful HTTP response with
   no matching stream is not a pass. Confirm the log query evaluates in Loki
   and that the ruler has loaded the rules. This direct write verifies Loki
   ingestion and querying, not the app-to-Loki shipper.
4. To check the full app-to-alert path, emit the same marker from an isolated
   dev workload using the configured log shipper. Confirm it is queryable,
   then use a temporary dev-only alert scoped to that stream with a low test
   threshold. Verify pending/firing and Alertmanager receipt, then remove the
   temporary rule. Do not lower the shared rule threshold or generate a high
   volume of errors just to trip it.

The pull-request validator checks YAML structure, required alert metadata,
and the checked-in runbook anchors. It does not parse LogQL or run this live test.
