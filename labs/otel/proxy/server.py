"""Instrument requests to one color's nginx container and export OTLP over HTTP."""
import http.client
import os
import signal
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

from opentelemetry import propagate, trace
from opentelemetry.exporter.otlp.proto.http.metric_exporter import OTLPMetricExporter
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor

COLOR = os.environ["COLOR"]
if COLOR not in {"green", "red", "yellow"}:
    raise ValueError("Expected a configured color")
ROUTE = f"/{COLOR}/index.html"
resource = Resource.create({"service.name": f"color-app-{COLOR}", "color": COLOR})
traces = TracerProvider(resource=resource)
traces.add_span_processor(BatchSpanProcessor(OTLPSpanExporter(), schedule_delay_millis=1000))
tracer = traces.get_tracer("color-app.http")
metrics = MeterProvider(resource=resource, metric_readers=[
    PeriodicExportingMetricReader(OTLPMetricExporter(), export_interval_millis=2000)
])
meter = metrics.get_meter("color-app.http")
requests = meter.create_counter("color.http.requests", unit="{request}")
duration = meter.create_histogram("color.http.duration", unit="s")


class ColorHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/healthz":
            self.send_response(204)
            self.end_headers()
            return
        if path != ROUTE:
            self.send_error(404)
            return

        started = time.monotonic()
        headers = {name.lower(): value for name, value in self.headers.items()}
        attributes = {"http.request.method": "GET", "http.route": ROUTE}
        with tracer.start_as_current_span(
            f"GET {ROUTE}", context=propagate.extract(headers),
            kind=trace.SpanKind.SERVER, attributes=attributes
        ) as span:
            connection = http.client.HTTPConnection("127.0.0.1", 8080, timeout=3)
            try:
                connection.request("GET", ROUTE)
                upstream = connection.getresponse()
                status, body = upstream.status, upstream.read()
                content_type = upstream.getheader("Content-Type", "text/html")
            except (OSError, http.client.HTTPException):
                status, body, content_type = 502, b"Color backend unavailable\n", "text/plain"
            finally:
                connection.close()

            attributes["http.response.status_code"] = status
            span.set_attribute("http.response.status_code", status)
            if status >= 500:
                span.set_status(trace.StatusCode.ERROR)
            requests.add(1, attributes)
            duration.record(time.monotonic() - started, attributes)
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)


def exit_on_signal(_signal, _frame):
    raise SystemExit(0)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, exit_on_signal)
    try:
        with ThreadingHTTPServer(("0.0.0.0", 8081), ColorHandler) as server:
            server.serve_forever()
    finally:
        traces.shutdown()
        metrics.shutdown()
