FROM python:3.12-slim AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /app
RUN addgroup --gid 10001 portfolio && adduser --disabled-password --gecos "" --uid 10001 --gid 10001 portfolio

FROM base AS emulator
COPY requirements-test.txt requirements.txt ./
RUN pip install --no-cache-dir -r requirements-test.txt
USER 10001:10001
EXPOSE 5000
CMD ["moto_server", "-H", "0.0.0.0", "-p", "5000"]

FROM base AS runtime
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY server.py init_bucket.py ./
USER 10001:10001
EXPOSE 8080
CMD ["python", "server.py"]
