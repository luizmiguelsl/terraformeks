import json
import os
import sys
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

os.environ["AWS_ACCESS_KEY_ID"] = "demo"
os.environ["AWS_SECRET_ACCESS_KEY"] = "demo"
os.environ["AWS_EC2_METADATA_DISABLED"] = "true"
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "app"))

import boto3
from moto import mock_aws
from server import ArtifactStore, create_server


class ApiTests(unittest.TestCase):
    def setUp(self):
        self.mock = mock_aws()
        self.mock.start()
        self.client = boto3.client("s3", region_name="us-east-1")
        self.bucket = "test-portfolio-artifacts"
        self.client.create_bucket(Bucket=self.bucket)
        self.store = ArtifactStore(self.client, self.bucket)
        self.server = create_server(self.store, "127.0.0.1", 0)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.mock.stop()

    def request(self, path, method="GET", body=None):
        try:
            with urlopen(Request(self.base + path, method=method, data=body), timeout=3) as response:
                return response.status, response.read()
        except HTTPError as exc:
            return exc.code, exc.read()

    def test_health_and_readiness(self):
        self.assertEqual(self.request("/healthz")[0], 200)
        self.assertEqual(self.request("/readyz")[0], 200)

    def test_round_trip_and_namespace(self):
        self.assertEqual(self.request("/artifacts/test.txt", "PUT", b"hello")[0], 201)
        self.assertEqual(self.request("/artifacts/test.txt"), (200, b"hello"))
        self.client.put_object(Bucket=self.bucket, Key="outside/private", Body=b"hidden")
        status, body = self.request("/artifacts")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), {"artifacts": ["test.txt"]})

    def test_missing_and_invalid(self):
        self.assertEqual(self.request("/artifacts/missing.txt")[0], 404)
        self.assertEqual(self.request("/artifacts/nested/file", "PUT", b"no")[0], 400)
        self.assertEqual(self.request("/artifacts/too-large", "PUT", b"x" * 65537)[0], 413)

    def test_readiness_fails_when_backend_missing(self):
        self.client.delete_bucket(Bucket=self.bucket)
        self.assertEqual(self.request("/healthz")[0], 200)
        self.assertEqual(self.request("/readyz")[0], 503)


if __name__ == "__main__":
    unittest.main()
