# Architecture and decisions

## Deployment boundaries

```mermaid
flowchart LR
    Dev[Developer / reviewer]
    subgraph Local["Local Docker Compose (no AWS credentials)"]
      API[Artifact API :8081]
      AWS[Moto S3 emulator]
      Seed[Bucket initializer]
      Dev --> API
      API -->|AWS SDK| AWS
      Seed --> AWS
    end
    subgraph Real["Separate AWS sandbox (billable)"]
      Admin[IAM role / VPN or restricted CIDR]
      EKS[EKS private API]
      Nodes[Managed AL2023 nodes in private subnets]
      Pod[Artifact API pods]
      Identity[EKS Pod Identity]
      Bucket[Private S3 bucket]
      Logs[CloudWatch]
      Admin --> EKS
      EKS --> Nodes
      Nodes --> Pod
      Pod --> Identity
      Identity -->|Scoped IAM role| Bucket
      Pod -->|AWS SDK / TLS| Bucket
      EKS --> Logs
    end
```

* **Network:** three AZs, large private address ranges for VPC CNI pod IPs, public subnets for NAT or approved internet-facing load balancers (not created), no automatic public node IPs. Per-AZ NAT by default is a resilience choice, not a cost optimization. A one-NAT sandbox reduces hourly spend but adds a single-AZ dependency and cross-AZ traffic risk.
* **Identity:** explicit pre-existing admin role via EKS access entries; no generated pipeline access key or state output containing a secret. In the app, AWS SDK credential resolution uses EKS Pod Identity with a role scoped to one bucket and prefix. The local emulator uses synthetic credentials solely inside the demo.
* **Control plane:** private-only EKS API by default; restricted public CIDRs are an opt-in, never a wildcard. API/audit/authenticator/controller/scheduler logs and VPC flow logs have 14-day sandbox retention. Change retention to meet policy in real production.
* **Node groups:** baseline On-Demand managed AL2023 nodes, IMDSv2 required, metadata hop limit one, encrypted gp3 disks, rolling updates. Optional diversified Spot capacity is tainted; workloads must explicitly tolerate interruption. Node-group min/max are capacity bounds, not an installed Cluster Autoscaler or Karpenter. Add an autoscaler and its scoped IAM as a distinct change, then test interruption, scale-up/scale-down, and capacity behavior.
* **Application:** two replicas, topology spreading as a preference, PDB, read-only root filesystem, non-root process, resource limits, separate liveness and dependency-aware readiness. Service is internal-only; the sample unauthenticated API is not intended for production ingress.
* **Security:** S3 blocks public access, uses bucket-owner enforcement, TLS-only policy, SSE-S3 and versioning. The node group still inherits the upstream module's default VPC CNI IAM attachment; a production hardening iteration should move CNI permissions to its own Pod Identity role after validation. EKS secrets encryption follows the upstream module's configured defaults; production owners must review keys and organizational policy.
* **State:** the reference uses local state to avoid requiring another deployment. A team should establish a separately controlled, encrypted remote state bucket with locking and short-lived credentials before using shared environments.

## Testing contract

Peer-reviewed architecture and automated checks reduce mistakes but are not proof of AWS deployment. The demo verifies object persistence and behavior only within Moto. It neither emulates EKS, VPC routing, IAM enforcement, controller scheduling, nor AWS cost/performance. A real cloud validation requires a disposable sandbox, a budget, region-specific add-on checks and cleanup.

Official references:

- [AWS EKS lifecycle and standard support](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)
- [EKS access entries](https://docs.aws.amazon.com/eks/latest/userguide/access-entries.html)
- [EKS Pod Identity](https://docs.aws.amazon.com/eks/latest/userguide/pod-identities.html)
- [Pod Identity role trust](https://docs.aws.amazon.com/eks/latest/userguide/pod-id-role.html)
- [EKS module v21.31.0](https://github.com/terraform-aws-modules/terraform-aws-eks/tree/v21.31.0)
- [VPC module v6.9.0](https://github.com/terraform-aws-modules/terraform-aws-vpc/tree/v6.9.0)
- [Moto server mode](https://docs.getmoto.org/en/latest/docs/server_mode.html)
