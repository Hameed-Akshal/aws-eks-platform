"""Create disposable realm data and verify Grafana's real OAuth browser flow."""

import argparse
from html.parser import HTMLParser
from http.cookiejar import CookieJar, DefaultCookiePolicy
import json
from pathlib import Path
import secrets
import time
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlencode, urljoin, urlsplit
from urllib.request import HTTPCookieProcessor, HTTPRedirectHandler, ProxyHandler, Request, build_opener

GRAFANA = "http://127.0.0.1:13000"
KEYCLOAK = "http://127.0.0.1:18080"
GROUPS = {"viewer": "grafana-viewers", "editor": "grafana-editors", "denied": "outside-monitoring"}
CALLBACK = "/login/generic_oauth"
DASHBOARD_UID = "monitoring-lab"
DASHBOARD_URL = GRAFANA + f"/apis/dashboard.grafana.app/v1/namespaces/default/dashboards/{DASHBOARD_UID}"


def seed(directory):
    passwords = {username: secrets.token_urlsafe(24) for username in GROUPS}
    client = secrets.token_urlsafe(32)
    realm = {
        "realm": "monitoring",
        "enabled": True,
        "sslRequired": "none",
        "groups": [{"name": group} for group in GROUPS.values()],
        "users": [
            {
                "username": username,
                "enabled": True,
                "firstName": "Lab",
                "lastName": username,
                "email": f"{username}@monitoring.example.test",
                "emailVerified": True,
                "groups": [f"/{group}"],
                "credentials": [{"type": "password", "value": passwords[username], "temporary": False}],
            }
            for username, group in GROUPS.items()
        ],
        "clients": [{
            "clientId": "grafana",
            "protocol": "openid-connect",
            "enabled": True,
            "publicClient": False,
            "secret": client,
            "standardFlowEnabled": True,
            "directAccessGrantsEnabled": False,
            "redirectUris": [GRAFANA + CALLBACK],
            "attributes": {"pkce.code.challenge.method": "S256"},
            "protocolMappers": [{
                "name": "monitoring groups",
                "protocol": "openid-connect",
                "protocolMapper": "oidc-group-membership-mapper",
                "config": {
                    "claim.name": "groups",
                    "full.path": "false",
                    "id.token.claim": "true",
                    "access.token.claim": "true",
                    "userinfo.token.claim": "true",
                },
            }],
        }],
    }
    (directory / "monitoring-realm.json").write_text(json.dumps(realm))
    (directory / "passwords.json").write_text(json.dumps(passwords))
    (directory / "client").write_text(client)
    (directory / "admin").write_text(secrets.token_urlsafe(32))


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def origin(url):
    parts = urlsplit(url)
    return f"{parts.scheme}://{parts.netloc}"


class LabRedirects(HTTPRedirectHandler):
    def __init__(self):
        self.authorization_code = False

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        require(origin(newurl) in {GRAFANA, KEYCLOAK}, "Redirect left the local lab")
        target = urlsplit(newurl)
        if origin(newurl) == GRAFANA and target.path == CALLBACK:
            self.authorization_code = bool(parse_qs(target.query).get("code"))
        return super().redirect_request(req, fp, code, msg, headers, newurl)


class LoginForm(HTMLParser):
    def __init__(self):
        super().__init__()
        self.action = None
        self.fields = {}
        self.in_login = False

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "form" and attrs.get("id") == "kc-form-login":
            self.action = attrs.get("action")
            self.in_login = True
        if self.in_login and tag == "input" and attrs.get("type") == "hidden" and attrs.get("name"):
            self.fields[attrs["name"]] = attrs.get("value", "")

    def handle_endtag(self, tag):
        if tag == "form":
            self.in_login = False


def browser():
    redirects = LabRedirects()
    # Keycloak treats loopback as a secure browser context. This client allows
    # Secure cookies over HTTP only because all of its destinations are loopback.
    cookies = CookieJar(DefaultCookiePolicy(secure_protocols=("https", "http")))
    return build_opener(ProxyHandler({}), HTTPCookieProcessor(cookies), redirects), redirects


def request(session, url, data=None, headers=None, method=None):
    try:
        response = session.open(Request(url, data=data, headers=headers or {}, method=method), timeout=20)
    except HTTPError as exc:
        response = exc
    with response:
        return response.code, response.geturl(), response.read()


def sign_in(username, password):
    session, redirects = browser()
    status, url, body = request(session, GRAFANA + CALLBACK)
    require(status == 200 and origin(url) == KEYCLOAK, "Expected a Keycloak login page")
    form = LoginForm()
    form.feed(body.decode())
    require(form.action, "Keycloak login form missing")
    action = urljoin(url, form.action)
    require(
        origin(action) == KEYCLOAK and urlsplit(action).path.startswith("/realms/monitoring/login-actions/"),
        "Unexpected Keycloak credential form destination",
    )
    data = {**form.fields, "username": username, "password": password}
    status, result_url, _ = request(
        session, action, urlencode(data).encode(), {"Origin": KEYCLOAK, "Referer": url},
    )
    require(redirects.authorization_code,
            f"Keycloak did not authenticate the {username} fixture (HTTP {status} at {urlsplit(result_url).path})")
    return session


def verify_prometheus(directory, viewer, anonymous):
    resources = json.loads((directory / "network.json").read_text())["items"]
    services = {item["metadata"]["name"]: item["spec"] for item in resources if item["kind"] == "Service"}
    require("prometheus" in services, "Prometheus Service missing")
    for name, spec in services.items():
        require(
            spec["type"] == "ClusterIP" and not spec.get("externalIPs")
            and not any(port.get("nodePort") for port in spec["ports"]),
            f"Service {name} exposes an external endpoint",
        )
    require(not any(item["kind"] == "Ingress" for item in resources), "Unexpected ingress in monitoring lab")
    require(not (directory / "gateway-resources").read_text().strip(), "Unexpected Gateway API resources")
    for pod in (item for item in resources if item["kind"] == "Pod"):
        spec = pod["spec"]
        ports = (port for container in spec["containers"] for port in container.get("ports", []))
        require(not spec.get("hostNetwork") and not any(port.get("hostPort") for port in ports),
                f"Pod {pod['metadata']['name']} exposes a host port")

    proxy = GRAFANA + "/api/datasources/proxy/uid/monitoring-prometheus/api/v1"
    query = proxy + "/query?" + urlencode({"query": 'up{job="monitoring-lab-prometheus"}'})
    require(request(anonymous, query)[0] == 401, "Anonymous client can query Prometheus through Grafana")
    # Readiness can precede the first scheduled scrape.
    for _ in range(10):
        status, _, body = request(viewer, query)
        require(status == 200, f"Grafana Prometheus query failed (HTTP {status})")
        result = json.loads(body)
        require(result["status"] == "success", "Prometheus query was unsuccessful")
        if any(
            sample["metric"].get("job") == "monitoring-lab-prometheus" and sample["value"][1] == "1"
            for sample in result["data"]["result"]
        ):
            break
        time.sleep(2)
    else:
        raise RuntimeError("Grafana did not return the healthy Prometheus scrape sample")

    status, _, body = request(viewer, proxy + "/status/flags")
    require(status == 200, f"Could not check Prometheus flags through Grafana (HTTP {status})")
    flags = json.loads(body)["data"]
    for flag in ("web.enable-admin-api", "web.enable-lifecycle"):
        require(flags[flag] == "false", f"Prometheus {flag} is enabled")
    print("Grafana queried internal Prometheus, anonymous access was denied, and no external endpoint was configured")


def verify(directory):
    passwords = json.loads((directory / "passwords.json").read_text())
    anonymous, _ = browser()
    require(request(anonymous, GRAFANA + "/api/user")[0] == 401, "Anonymous user API access was allowed")

    denied = sign_in("denied", passwords["denied"])
    require(request(denied, GRAFANA + "/api/user")[0] == 401, "Out-of-group user received a Grafana session")
    print("Keycloak authenticates the out-of-group user and Grafana rejects the session")

    def role_org(session, role):
        status, _, body = request(session, GRAFANA + "/api/user/orgs")
        orgs = json.loads(body) if status == 200 else []
        require(len(orgs) == 1 and orgs[0]["role"] == role,
                f"Grafana did not assign the expected {role} role")
        return orgs[0]["orgId"]

    headers = {"Content-Type": "application/json", "Origin": GRAFANA}
    editor = sign_in("editor", passwords["editor"])
    editor_org = role_org(editor, "Editor")
    dashboard = {"dashboard": {"uid": DASHBOARD_UID, "title": "Monitoring lab", "panels": []}}
    write_url = GRAFANA + "/api/dashboards/db"
    status, _, body = request(editor, write_url, json.dumps(dashboard).encode(), headers)
    require(status == 200 and json.loads(body).get("uid") == DASHBOARD_UID,
            f"Editor could not save the dashboard (HTTP {status})")
    # Use Grafana's resource API for reads and updates. The legacy GET can
    # return 403 for the same Viewer even when the resource is readable here.
    require(request(anonymous, DASHBOARD_URL)[0] == 401, "Anonymous dashboard API access was allowed")
    print("Anonymous requests are denied by Grafana")

    viewer = sign_in("viewer", passwords["viewer"])
    require(role_org(viewer, "Viewer") == editor_org, "Viewer did not join the same Grafana organization")
    status, _, body = request(viewer, DASHBOARD_URL)
    require(status == 200, f"Viewer could not read the dashboard (HTTP {status})")
    shared = json.loads(body)
    require(shared["metadata"]["name"] == DASHBOARD_UID and shared["spec"]["title"] == "Monitoring lab",
            "Viewer read the wrong dashboard")

    new_dashboard = {"dashboard": {"uid": "viewer-write", "title": "Viewer write attempt", "panels": []}}
    status, _, _ = request(viewer, write_url, json.dumps(new_dashboard).encode(), headers)
    require(status == 403, f"Expected Viewer dashboard creation to be denied (HTTP {status})")

    shared["spec"]["title"] = "Monitoring lab updated"
    payload = json.dumps(shared).encode()
    status, _, _ = request(viewer, DASHBOARD_URL, payload, headers, method="PUT")
    require(status == 403, f"Expected Viewer dashboard edit to be denied (HTTP {status})")
    status, _, body = request(viewer, DASHBOARD_URL)
    require(status == 200 and json.loads(body)["spec"]["title"] == "Monitoring lab",
            "Viewer edit changed the stored dashboard")
    print("Viewer can read the shared dashboard and its edit is denied")

    status, _, body = request(editor, DASHBOARD_URL, payload, headers, method="PUT")
    require(status == 200 and json.loads(body)["spec"]["title"] == "Monitoring lab updated",
            f"Editor could not update the same dashboard (HTTP {status})")
    status, _, body = request(viewer, DASHBOARD_URL)
    require(status == 200 and json.loads(body)["spec"]["title"] == "Monitoring lab updated",
            "Viewer could not read the Editor's updated dashboard")
    print("Editor can create and edit the same dashboard")
    verify_prometheus(directory, viewer, anonymous)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["seed", "verify"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    {"seed": seed, "verify": verify}[args.command](args.directory)
