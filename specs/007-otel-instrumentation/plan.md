# Implementation plan · Local OpenTelemetry instrumentation

Use the Specify CLI 1.5.1 spec, plan and tasks templates initialized in a
temporary workspace.

Keep the three static nginx images. In the local Helm mode, an instrumented
Python HTTP container handles Service requests and fetches the page through
localhost. Use the OpenTelemetry SDK with W3C context extraction, an HTTP
server span, a request counter and a duration histogram. Use known route
labels and exclude health checks from telemetry.

Install a pinned collector inside the disposable Kind cluster. Send signals
through its OTLP HTTP receiver. Write traces and metrics to files on a bounded
emptyDir, then read both outputs with a read-only container. Use the existing
Kind smoke requests and verify service identity, route and status in JSON.
