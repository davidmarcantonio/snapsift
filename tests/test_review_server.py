"""The review server only answers its own page: wrong Host (DNS rebinding),
foreign Origin (cross-site POST) or a missing per-run token is refused, and
the export file is left untouched."""
import http.client
import json
import threading
from http.server import ThreadingHTTPServer

import pytest

import review

U1 = "11111111-1111-1111-1111-111111111111"
U2 = "22222222-2222-2222-2222-222222222222"
TOKEN = "test-token-abc"


@pytest.fixture
def server(tmp_path):
    out = tmp_path / "delete-uuids.txt"
    out.write_text("UNCHANGED\n")
    srv = ThreadingHTTPServer(("127.0.0.1", 0), review.Handler)
    port = srv.server_address[1]
    review.Handler.groups = [{"size": 2, "span_sec": 1, "photos": [
        {"uuid": U1, "protected": False, "is_keeper": True},
        {"uuid": U2, "protected": False, "is_keeper": False},
    ]}]
    review.Handler.uuid_out = out
    review.Handler.port = port
    review.Handler.token = TOKEN
    t = threading.Thread(target=srv.serve_forever, daemon=True)
    t.start()
    yield port, out
    srv.shutdown()
    srv.server_close()


def _req(port, method, path, headers=None, body=None):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    h = {"Host": f"127.0.0.1:{port}"}
    h.update(headers or {})
    c.request(method, path, body=body, headers=h)
    r = c.getresponse()
    data = r.read()
    c.close()
    return r.status, data


def _export(port, headers):
    body = json.dumps({"deletes": [U2]})
    base = {"Content-Type": "application/json"}
    base.update(headers)
    return _req(port, "POST", "/api/export", base, body)


def test_page_embeds_the_run_token(server):
    port, _ = server
    status, body = _req(port, "GET", "/")
    assert status == 200
    assert TOKEN.encode() in body
    assert b"__SNAPSIFT_TOKEN__" not in body


def test_export_with_token_writes(server):
    port, out = server
    status, _ = _export(port, {"X-Snapsift-Token": TOKEN,
                               "Origin": f"http://127.0.0.1:{port}"})
    assert status == 200
    assert out.read_text() == U2 + "\n"


def test_export_without_token_is_refused(server):
    port, out = server
    status, _ = _export(port, {})
    assert status == 403
    assert out.read_text() == "UNCHANGED\n"


def test_export_with_wrong_token_is_refused(server):
    port, out = server
    status, _ = _export(port, {"X-Snapsift-Token": "nope"})
    assert status == 403
    assert out.read_text() == "UNCHANGED\n"


def test_cross_site_origin_is_refused_even_with_token(server):
    port, out = server
    status, _ = _export(port, {"X-Snapsift-Token": TOKEN,
                               "Origin": "https://evil.example"})
    assert status == 403
    assert out.read_text() == "UNCHANGED\n"


def test_rebound_host_is_refused(server):
    port, out = server
    status, _ = _req(port, "GET", "/", {"Host": f"attacker.example:{port}"})
    assert status == 403
    status, _ = _export(port, {"Host": f"attacker.example:{port}",
                               "X-Snapsift-Token": TOKEN})
    assert status == 403
    assert out.read_text() == "UNCHANGED\n"


def test_text_plain_simple_request_is_refused(server):
    # A cross-site <form>/fetch can send text/plain without a preflight.
    port, out = server
    body = json.dumps({"deletes": [U2]})
    status, _ = _req(port, "POST", "/api/export",
                     {"Content-Type": "text/plain", "X-Snapsift-Token": TOKEN}, body)
    assert status == 415
    assert out.read_text() == "UNCHANGED\n"


def test_groups_api_needs_token(server):
    port, _ = server
    assert _req(port, "GET", "/api/groups")[0] == 403
    status, body = _req(port, "GET", "/api/groups", {"X-Snapsift-Token": TOKEN})
    assert status == 200
    assert json.loads(body)[0]["size"] == 2


def test_localhost_host_is_accepted(server):
    port, _ = server
    assert _req(port, "GET", "/", {"Host": f"localhost:{port}"})[0] == 200
