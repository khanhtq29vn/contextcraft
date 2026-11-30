"""Bounded loopback server for the shared standalone playground page."""

from __future__ import annotations

import hmac
import json
import secrets
import socket
import sys
import threading
import webbrowser
from dataclasses import dataclass, replace
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from importlib.resources import files
from typing import Any, cast

from .. import Analysis, Artifact, Config, ContextCraftError, Engine, File
from .settings import decode

SETTING_KEYS = ("budget_tokens", "focus_query", "output_format", "tokenizer_encoding", "max_tier")
CSP = (
    "default-src 'none'; script-src 'unsafe-inline' "
    "https://cdn.jsdelivr.net/npm/@tailwindcss/browser@4.3.0; "
    "style-src 'unsafe-inline'; connect-src 'self'; img-src 'none'; "
    "base-uri 'none'; frame-ancestors 'none'; form-action 'none'"
)


def apply_settings(base: Config, value: dict[str, Any]) -> Config:
    if set(value) != set(SETTING_KEYS):
        raise ValueError("invalid playground settings")
    budget = value["budget_tokens"]
    focus = value["focus_query"]
    if type(budget) is not int or not 1 <= budget <= 1_000_000:
        raise ValueError("budget must be between 1 and 1000000")
    if not isinstance(focus, str) or len(focus.encode("utf-8")) > 8192:
        raise ValueError("focus query exceeds 8192 bytes")
    for key, choices in (
        ("output_format", ("markdown", "json", "xml")),
        ("tokenizer_encoding", ("cl100k_base", "o200k_base")),
        ("max_tier", ("tree", "sigs", "skel", "full")),
    ):
        if value[key] not in choices:
            raise ValueError(f"invalid {key}")
    return replace(base, **value)


@dataclass(frozen=True, slots=True)
class Repository:
    """Only the immutable metadata needed by the UI, with no resolution payloads."""

    files: tuple[File, ...]
    edge_count: int
    project_count: int

    @classmethod
    def read(cls, analysis: Analysis) -> Repository:
        metadata = analysis.metadata()
        return cls(metadata.files, len(metadata.edges), metadata.project_count)


def encode(value: dict[str, Any]) -> bytes:
    return json.dumps(value, ensure_ascii=False, allow_nan=False).encode("utf-8")


def snapshot(metadata: Repository, artifact: Artifact, config: Config) -> dict[str, Any]:
    protected = {finding.file for finding in artifact.findings}
    hidden_paths = {finding.file for finding in artifact.findings if finding.location == "path"}
    return {
        "settings": {key: getattr(config, key) for key in SETTING_KEYS},
        "secret_mode": config.secrets.mode,
        "tokens": artifact.tokens,
        "listing_count": artifact.listing_count,
        "project_count": metadata.project_count,
        "edge_count": metadata.edge_count,
        "protected_count": len(artifact.findings),
        "files": [
            {
                "id": file.id,
                "path": "[protected path]" if file.id in hidden_paths else file.path,
                "language": file.language,
                "tier": artifact.selection[file.id],
                "score": artifact.scores[file.id],
                "source_bytes": file.source_bytes,
                "protected": file.id in protected,
            }
            for file in metadata.files
        ],
        "content": artifact.content,
    }


class Server(ThreadingHTTPServer):
    """At most eight connections, each with a bounded socket wait."""

    daemon_threads = False
    request_queue_size = 8
    connection_timeout = 30.0

    def __init__(
        self, engine: Engine, analysis: Analysis, artifact: Artifact, config: Config, port: int = 0
    ) -> None:
        apply_settings(config, {key: getattr(config, key) for key in SETTING_KEYS})
        self.engine = engine
        self.analysis = analysis
        self.config = config
        self.repository = Repository.read(analysis)
        self.initial = encode(snapshot(self.repository, artifact, config))
        self.html = files("contextcraft.cli").joinpath("index.html").read_bytes()
        self.token = secrets.token_hex(32)
        self.slots = threading.BoundedSemaphore(8)
        super().__init__(("127.0.0.1", port), Handler)
        self.authority = f"127.0.0.1:{self.server_port}"
        self.origin = f"http://{self.authority}"

    def get_request(self) -> Any:
        connection, address = super().get_request()
        connection.settimeout(self.connection_timeout)
        return connection, address

    def process_request(self, request: Any, client_address: Any) -> None:
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except BaseException:
            self.slots.release()
            raise

    def process_request_thread(self, request: Any, client_address: Any) -> None:
        # A socket timeout alone can be extended indefinitely by trickling bytes.
        deadline = threading.Timer(self.connection_timeout, self.expire, args=(request,))
        deadline.daemon = True
        try:
            deadline.start()
            super().process_request_thread(request, client_address)
        finally:
            deadline.cancel()
            if deadline.ident is not None:
                deadline.join()
            self.slots.release()

    @staticmethod
    def expire(request: socket.socket) -> None:
        try:
            request.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def handle_error(self, request: Any, client_address: Any) -> None:
        if not isinstance(sys.exc_info()[1], (ConnectionError, TimeoutError)):
            super().handle_error(request, client_address)


class Handler(BaseHTTPRequestHandler):
    @property
    def session(self) -> Server:
        return cast(Server, self.server)

    def log_message(self, format: str, *args: Any) -> None:
        # Avoid logging session credentials or repository details.
        pass

    def reply(
        self,
        status: int,
        body: str | bytes | dict[str, Any],
        content_type: str = "text/plain; charset=utf-8",
    ) -> None:
        if isinstance(body, dict):
            content = encode(body)
            content_type = "application/json; charset=utf-8"
        else:
            content = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(status)
        for key, value in {
            "Content-Type": content_type,
            "Content-Length": str(len(content)),
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
            "Referrer-Policy": "no-referrer",
            "Content-Security-Policy": CSP,
        }.items():
            self.send_header(key, value)
        self.end_headers()
        self.wfile.write(content)

    def allowed(self) -> bool:
        for name in ("Host", "Origin", "X-ContextCraft-Token"):
            if len(self.headers.get_all(name, [])) > 1:
                self.reply(403, "Duplicate request headers")
                return False
        if (
            self.headers.get("Host") != self.session.authority
            or self.headers.get("Origin", self.session.origin) != self.session.origin
        ):
            self.reply(403, "Forbidden")
            return False
        if self.headers.get("Expect"):
            self.reply(417, "Expect is not supported")
            return False
        if self.command == "GET" and self.path == "/":
            return True
        token = self.headers.get("X-ContextCraft-Token", "").encode("utf-8")
        if not hmac.compare_digest(token, self.session.token.encode("ascii")):
            self.reply(401, "Invalid session token")
            return False
        return True

    def do_GET(self) -> None:
        if not self.allowed():
            return
        if self.path == "/":
            self.reply(200, self.session.html, "text/html; charset=utf-8")
        elif self.path == "/api/state":
            self.reply(200, self.session.initial, "application/json; charset=utf-8")
        else:
            self.reply(404, "Not found")

    def do_POST(self) -> None:
        if not self.allowed():
            return
        if self.path != "/api/generate":
            self.reply(404, "Not found")
            return
        if self.headers.get("Content-Type") != "application/json":
            self.reply(415, "Send application/json")
            return
        if (
            self.headers.get("Transfer-Encoding")
            or len(self.headers.get_all("Content-Length", [])) != 1
        ):
            self.reply(400, "Send one Content-Length header")
            return
        try:
            length = int(self.headers["Content-Length"])
            if not 0 <= length <= 16 * 1024:
                self.reply(413, "Request body exceeds 16 KiB")
                return
            body = self.rfile.read(length)
            if len(body) != length:
                raise ValueError("incomplete request body")
            config = apply_settings(self.session.config, decode(body.decode("utf-8")))
        except RecursionError:
            self.reply(400, "Settings are nested too deeply")
            return
        except ValueError as error:
            self.reply(400, str(error))
            return
        try:
            artifact = self.session.engine.generate(self.session.analysis, config)
            self.reply(200, snapshot(self.session.repository, artifact, config))
        except (ValueError, ContextCraftError, MemoryError):
            self.reply(422, "Generation failed")


def serve(
    engine: Engine,
    analysis: Analysis,
    artifact: Artifact,
    config: Config,
    port: int,
    open_browser: bool,
) -> None:
    import click

    with Server(engine, analysis, artifact, config, port) as server:
        url = f"{server.origin}/#{server.token}"
        click.echo(f"Playground: {url}\nPress Ctrl+C to stop.", err=True)
        if open_browser:
            try:
                opened = webbrowser.open(url)
            except webbrowser.Error:
                opened = False
            if not opened:
                click.echo("Could not open a browser. Open the URL above.", err=True)
        server.serve_forever()
