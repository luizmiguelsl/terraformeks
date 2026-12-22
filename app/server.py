"""Tiny S3-backed workload shared by the local demo and the EKS example."""
import json
import logging
import os
import re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

LOG = logging.getLogger("artifact-api")
PREFIX = "demo/"
MAX_BODY_BYTES = 65536
VALID_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")


def new_client():
    """No static credentials: Compose only provides dummy emulator credentials."""
    endpoint = os.environ.get("S3_ENDPOINT_URL")
    config = Config(
        connect_timeout=3,
        read_timeout=5,
        retries={"max_attempts": 2, "mode": "standard"},
        s3={"addressing_style": "path"} if endpoint else {},
    )
    return boto3.client(
        "s3", region_name=os.environ.get("AWS_REGION", "us-east-1"),
        endpoint_url=endpoint, config=config
    )


class ArtifactStore:
    def __init__(self, client, bucket):
        self.client = client
        self.bucket = bucket

    def list(self):
        response = self.client.list_objects_v2(
            Bucket=self.bucket, Prefix=PREFIX, MaxKeys=100
        )
        return [item["Key"][len(PREFIX):] for item in response.get("Contents", [])]

    def put(self, name, body):
        if not VALID_NAME.fullmatch(name) or len(body) > MAX_BODY_BYTES:
            raise ValueError("Invalid artifact name or size")
        self.client.put_object(
            Bucket=self.bucket, Key=PREFIX + name,
            Body=body, ContentType="text/plain"
        )

    def get(self, name):
        if not VALID_NAME.fullmatch(name):
            raise ValueError("Invalid artifact name")
        response = self.client.get_object(Bucket=self.bucket, Key=PREFIX + name)
        with response["Body"] as body:
            return body.read(MAX_BODY_BYTES)


def create_server(store, host="0.0.0.0", port=8080):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            LOG.info("%s %s", self.command, self.path.split("?")[0])

        def setup(self):
            super().setup()
            self.connection.settimeout(10)

        def reply(self, status, content, ctype="application/json"):
            payload = json.dumps(content).encode() if ctype == "application/json" else content
            self.send_response(status)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(payload)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(payload)

        def artifact_name(self):
            path = urlparse(self.path).path
            if path.startswith("/artifacts/"):
                name = path[len("/artifacts/"):]
                if VALID_NAME.fullmatch(name):
                    return name
            return None

        def backend_error(self, exc):
            code = exc.response.get("Error", {}).get("Code") if isinstance(exc, ClientError) else None
            if code in {"NoSuchKey", "404", "NotFound"}:
                self.reply(404, {"error": "Artifact not found"})
            else:
                LOG.warning("Storage request failed: %s", type(exc).__name__)
                self.reply(503, {"error": "Storage unavailable"})

        def do_GET(self):
            path = urlparse(self.path).path
            try:
                if path == "/healthz":
                    self.reply(200, {"status": "ok"})
                elif path == "/readyz":
                    store.list()
                    self.reply(200, {"status": "ready"})
                elif path == "/artifacts":
                    self.reply(200, {"artifacts": store.list()})
                elif self.artifact_name():
                    self.reply(200, store.get(self.artifact_name()), "text/plain; charset=utf-8")
                else:
                    self.reply(404, {"error": "Not found"})
            except (ClientError, BotoCoreError) as exc:
                self.backend_error(exc)

        def do_PUT(self):
            name = self.artifact_name()
            if name is None:
                self.reply(400, {"error": "Invalid artifact name"})
                return
            try:
                size = int(self.headers.get("Content-Length", ""))
            except ValueError:
                self.reply(411, {"error": "Content-Length required"})
                return
            if not 0 <= size <= MAX_BODY_BYTES:
                self.reply(413, {"error": "Maximum artifact size is 64 KiB"})
                return
            body = self.rfile.read(size)
            if len(body) != size:
                self.reply(400, {"error": "Incomplete request"})
                return
            try:
                store.put(name, body)
                self.reply(201, {"artifact": name})
            except (ClientError, BotoCoreError) as exc:
                self.backend_error(exc)

    return ThreadingHTTPServer((host, port), Handler)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    bucket = os.environ["ARTIFACT_BUCKET"]
    create_server(ArtifactStore(new_client(), bucket)).serve_forever()
