"""Create synthetic data in the emulator, with a strict local endpoint guard."""
import os
import time
from urllib.parse import urlparse

from botocore.exceptions import BotoCoreError, ClientError
from server import new_client


def initialize():
    endpoint = os.environ.get("S3_ENDPOINT_URL")
    parsed = urlparse(endpoint or "")
    if parsed.scheme != "http" or parsed.hostname not in {"aws", "127.0.0.1", "localhost"} or parsed.port not in {5000, 15000}:
        raise SystemExit("Refusing to initialize anything except the local AWS emulator")
    bucket = os.environ["ARTIFACT_BUCKET"]
    client = new_client()
    for attempt in range(20):
        try:
            client.create_bucket(Bucket=bucket)
            client.put_object(Bucket=bucket, Key="demo/welcome.txt", Body=b"Portfolio emulator is ready.\n")
            return
        except (BotoCoreError, ClientError):
            if attempt == 19:
                raise
            time.sleep(1)


if __name__ == "__main__":
    initialize()
