# Feature specification · Local OpenTelemetry instrumentation

## User story

As a platform learner, I can request each color page and verify its server
span and HTTP metrics in a local OpenTelemetry Collector on Kind.

## Acceptance criteria

- The Kind lab serves the existing HTML bytes with HTTP 200 for all colors.
- Collector output contains a server span with method, route and status for
  each request. Each color has its own service.name.
- The same route and service appear in a positive request count and duration
  histogram in the collector output.
- Application Helm defaults leave telemetry disabled. The local verification
  requires no AWS account or credentials.
