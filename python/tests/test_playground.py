"""The Python server implements the shared page's authenticated HTTP contract."""

import http.client
import json
import threading
from contextlib import contextmanager
from importlib.resources import files

import pytest
from contextcraft import Config, Engine, Input, TokenCounter
from contextcraft.cli.playground import Server


@contextmanager
def playground():
    secret = "AKIA" + "A" * 16
    with (
        Engine() as engine,
        engine.analyze_inputs([Input("settings.py", f'value = "{secret}"\n')]) as analysis,
    ):
        artifact = engine.generate(analysis)
        with Server(engine, analysis, artifact, Config()) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                yield server, secret
            finally:
                server.shutdown()
                thread.join(timeout=5)
                assert not thread.is_alive()


def request(server, method, path, body=None, headers=None):
    connection = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
    try:
        connection.request(method, path, body=body, headers=headers or {})
        response = connection.getresponse()
        return response.status, response.read(), dict(response.getheaders())
    finally:
        connection.close()


def test_shared_html_and_protected_state():
    with playground() as (server, secret):
        status, body, headers = request(server, "GET", "/")
        assert status == 200
        assert body == files("contextcraft.cli").joinpath("index.html").read_bytes()
        assert headers["Cache-Control"] == "no-store"
        assert "frame-ancestors 'none'" in headers["Content-Security-Policy"]
        assert request(server, "GET", "/api/state")[0] == 401
        assert request(server, "GET", "/", headers={"Host": "other.example"})[0] == 403
        auth = {"X-ContextCraft-Token": server.token}
        status, body, _ = request(server, "GET", "/api/state", headers=auth)
        assert status == 200
        assert secret.encode() not in body
        state = json.loads(body)
        assert state["protected_count"] > 0
        assert state["files"][0]["source_bytes"] > 0
        auth["Content-Type"] = "application/json"
        settings = {**state["settings"], "budget_tokens": 300, "output_format": "json"}
        status, body, _ = request(server, "POST", "/api/generate", json.dumps(settings), auth)
        assert status == 200
        generated = json.loads(body)
        assert secret not in generated["content"]
        with TokenCounter() as counter:
            assert generated["tokens"] == counter.count(generated["content"]) <= 300
        # Requests cannot weaken the fixed session policy.
        settings["secrets"] = {"mode": "off"}
        assert request(server, "POST", "/api/generate", json.dumps(settings), auth)[0] == 400
        assert request(server, "POST", "/api/generate", "x" * (16 * 1024 + 1), auth)[0] == 413
        assert (
            request(
                server, "GET", "/api/state", headers={**auth, "Origin": "http://other.example"}
            )[0]
            == 403
        )


@pytest.mark.parametrize("value", [0, -1, True, 1_000_001])
def test_invalid_playground_budgets(value):
    from contextcraft.cli.playground import apply_settings

    base = Config()
    settings = {
        "budget_tokens": value,
        "focus_query": "",
        "output_format": "json",
        "tokenizer_encoding": "cl100k_base",
        "max_tier": "full",
    }
    with pytest.raises(ValueError):
        apply_settings(base, settings)


def test_metadata_is_read_once_per_session(monkeypatch):
    from contextcraft import Analysis

    calls = 0
    original = Analysis.metadata

    def metadata(self):
        nonlocal calls
        calls += 1
        return original(self)

    monkeypatch.setattr(Analysis, "metadata", metadata)
    with playground() as (server, _):
        auth = {"X-ContextCraft-Token": server.token, "Content-Type": "application/json"}
        status, body, _ = request(server, "GET", "/api/state", headers=auth)
        assert status == 200
        settings = json.loads(body)["settings"]
        for budget in (200, 300, 400):
            settings["budget_tokens"] = budget
            status, _, _ = request(server, "POST", "/api/generate", json.dumps(settings), auth)
            assert status == 200
        assert calls == 1


def test_saturated_server_rejects_connections_and_recovers():
    import socket

    with playground() as (server, _):
        for _ in range(8):
            assert server.slots.acquire(timeout=2)
        try:
            with socket.create_connection(("127.0.0.1", server.server_port), timeout=2) as client:
                try:
                    assert client.recv(1) == b""
                except ConnectionResetError:
                    pass
        finally:
            for _ in range(8):
                server.slots.release()
        assert request(server, "GET", "/")[0] == 200


def test_slow_client_cannot_extend_connection_deadline(monkeypatch):
    import select
    import socket
    import time

    monkeypatch.setattr(Server, "connection_timeout", 0.4)
    with playground() as (server, _):
        with socket.create_connection(("127.0.0.1", server.server_port), timeout=2) as client:
            started = time.monotonic()
            while time.monotonic() - started < 2:
                try:
                    client.sendall(b"G")
                    if select.select([client], [], [], 0.05)[0]:
                        assert client.recv(1) == b""
                        break
                except (BrokenPipeError, ConnectionResetError):
                    break
            else:
                pytest.fail("trickling bytes kept the connection alive past its deadline")


def test_deeply_nested_settings_are_rejected():
    with playground() as (server, _):
        auth = {"X-ContextCraft-Token": server.token, "Content-Type": "application/json"}
        status, _, _ = request(server, "POST", "/api/generate", "[" * 1500 + "0" + "]" * 1500, auth)
        assert status == 400
