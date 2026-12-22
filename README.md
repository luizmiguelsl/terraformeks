# Terraform EKS | Infrastructure & local workload lab

A refreshed AWS EKS reference demonstrating network design, Terraform composition,
secure workload identity, and a reproducible developer workflow. It modernizes the
original 2021 EKS project without attempting to migrate any real cluster or cloud state.

## Quick start (local, free)

Prerequisites: Docker Engine/Desktop with Compose v2, internet for the first image
build, and the repository checkout. No AWS account, CLI, credentials, or Terraform
are required for the local demonstration.

```bash
docker compose up -d
docker compose ps
./tests/smoke.sh
```

The first build may take a few minutes. The API is bound to
`http://127.0.0.1:8081`; the Moto S3 emulator is not exposed to the host. Try:

```bash
curl http://127.0.0.1:8081/healthz
curl http://127.0.0.1:8081/readyz
curl http://127.0.0.1:8081/artifacts
curl -X PUT --data-binary 'hello from the local lab' \
  http://127.0.0.1:8081/artifacts/hello.txt
curl http://127.0.0.1:8081/artifacts/hello.txt
docker compose logs app
docker compose down --volumes
```

Set `EKS_DEMO_PORT=8085` for a different loopback port. The demo creates a
synthetic S3 bucket and stores small artifacts (up to 64 KiB). Moto runs in
memory, and restarting the stack is not durable storage. The API is intentionally
unauthenticated because it is for local evaluation only. It must not be exposed
publicly.

**What is simulated?** The local demo exercises the AWS SDK against a real
HTTP emulator for S3, startup orchestration, liveness/readiness, and the same
application image that the Kubernetes sample uses. It is **not** an EKS
control plane, does not reproduce VPC or IAM authorization, and does not create
any cloud resources. The independent Terraform plan uses real AWS providers. The emulator stays on an internal Docker network, while the application is connected to a separate frontend bridge for the loopback port. See [verification](docs/verification.md).

## Repository map

| Path | Purpose |
| --- | --- |
| `compose.yaml`, `app/` | One-command S3 emulator and sample container |
| `infra/` | New Terraform root; VPC, EKS, IAM/S3 modules |
| `infra/tests/` | Mocked root validation and opt-in guardrails |
| `k8s/` | Pod Identity service account, Deployment, ClusterIP, PDB |
| `tests/` | API unit/integration tests and local HTTP smoke script |
| `docs/architecture.md` | Diagram, tradeoffs and limitations |
| `terraform/` | **Legacy v1**, preserved as historical source; do not apply |

## Real AWS reference

The AWS path is deliberately separate and **billable**. An EKS control plane,
EC2 nodes, NAT gateways, CloudWatch, network traffic and S3 can generate charges.
Review the [EKS pricing](https://aws.amazon.com/eks/pricing/) and your region's
other prices before opting in. Do not apply to an existing environment or use
the old Terraform state. This sample has not been deployed to AWS.

Requirements: Terraform 1.11.4+, configured AWS CLI with short-lived credentials,
an existing cluster admin IAM role, three region AZs, authorized network access
for a private Kubernetes API, and an approved disposable AWS account.

First run credential-free syntax validation and mocked plan tests:

```bash
terraform -chdir=infra init -backend=false
terraform -chdir=infra fmt -check -recursive
terraform -chdir=infra validate
terraform -chdir=infra test
```

Only after explicitly approving cost and reviewing the configuration:

```bash
cp infra/terraform.tfvars.example infra/terraform.tfvars
# Edit admin_role_arn, region/AZs if needed, and confirm_paid_sandbox=true.
# For lower-cost sandbox evaluation, single_nat_gateway=true is optional.
aws sts get-caller-identity
aws eks describe-cluster-versions --region us-east-2
terraform -chdir=infra init
terraform -chdir=infra plan -out=review.tfplan
# Never auto-apply; inspect the plan.
terraform -chdir=infra apply review.tfplan
terraform -chdir=infra output -raw kubeconfig_command
```

The EKS API defaults to **private only**, so run kubectl from a connected network
or configure an explicit /32 public CIDR before evaluation (only /24–/32 ranges are accepted). The example requests
Kubernetes 1.36 and a standard-support policy; check AWS support and add-on versions
before any deployment. Managed AL2023 node groups span private subnets, with an
optional Spot group. Node bounds are configured, but no node autoscaler is
installed. See [architecture decisions](docs/architecture.md).

### Optional Kubernetes workload

Build and push the application runtime image to a registry you control (e.g.
your sandbox ECR; create and authenticate to the repository using your normal
approved workflow). Never commit registry credentials.

```bash
IMAGE=YOUR_REGISTRY/artifact-api:YOUR_IMMUTABLE_TAG
docker build --target runtime -t "$IMAGE" ./app
docker push "$IMAGE"
BUCKET=$(terraform -chdir=infra output -raw artifact_bucket)
REGION=us-east-2 # Match your Terraform variable.

# Ensure kubectl context points to the intended new sandbox, not production.
kubectl config current-context
kubectl apply -f k8s/namespace.yaml
sed -e "s|__IMAGE__|$IMAGE|g" \
    -e "s|__ARTIFACT_BUCKET__|$BUCKET|g" \
    -e "s|__AWS_REGION__|$REGION|g" k8s/workload.yaml | kubectl apply -f -
kubectl -n portfolio rollout status deploy/artifact-api
kubectl -n portfolio port-forward svc/artifact-api 8081:8080
```

The workload uses short-lived **EKS Pod Identity** credentials; there are no static
AWS credentials in the manifests. The IAM role is scoped to the private bucket
and the `demo/` prefix. Use the same HTTP smoke script above while port-forwarding,
then stop the port-forward.

### Cleanup

Delete the workload namespace only in the new intended sandbox. The S3 bucket
retains versioned objects deliberately; review and remove the evaluation object's
versions/delete markers using an authorized S3 operator before destroy. Confirm
the Terraform plan and account again, and use `terraform -chdir=infra destroy`.
Review the console for residual billable resources. No destructive cleanup is
automated by this repository.

## Validation and limitations

The GitHub Actions workflow performs Terraform formatting, initialization, validation,
mocked guardrail tests, app tests and a Compose HTTP smoke test without assigning
cloud credentials. It never provisions real AWS resources. Local app tests can also
run with `pip install -r app/requirements-test.txt` in a virtual environment and
`python -m unittest discover -s tests -v`.

See [verification report](docs/verification.md) for the checks actually run and the remaining gates.

The old `terraform/` directory is preserved for historical context. It contains
2021-era approaches including static pipeline access-key generation, and is not
maintained or suitable for deployment. New code has a separate state boundary in
`infra/`. Upgrading a live old cluster would require inventory, state migration,
Kubernetes lifecycle planning, access identity migration, a reviewed change plan,
and a tested rollback path; it is not part of this example.

This is original portfolio lab code using documented public upstream modules.
It is not copied from a client deployment and does not make claims of production
load, savings, or uptime.
