# Credential-free root composition/validation checks.
# Replace nested modules because this test must not contact AWS, even accidentally.
mock_provider "aws" {}

override_module {
  override_during = plan
  target          = module.network
  outputs = {
    vpc_id          = "vpc-0123456789abcdef0"
    private_subnets = ["subnet-0123456789abcdef1", "subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
  }
}

override_module {
  override_during = plan
  target          = module.cluster
  outputs = {
    name     = "platform-portfolio"
    endpoint = "https://example.invalid"
  }
}

override_module {
  override_during = plan
  target          = module.artifact_store
  outputs = {
    bucket_name = "example-private-artifacts"
    role_arn    = "arn:aws:iam::111122223333:role/example-artifact-api"
  }
}

variables {
  admin_role_arn       = "arn:aws:iam::111122223333:role/ExampleEKSAdmin"
  confirm_paid_sandbox = true
}

run "valid_sandbox_inputs" {
  command = plan

  assert {
    condition     = length(var.public_api_cidrs) == 0
    error_message = "Private API access must be the default."
  }

  assert {
    condition     = startswith(output.kubeconfig_command, "aws eks update-kubeconfig")
    error_message = "Kubeconfig command must be available."
  }
}

run "deny_unrestricted_api" {
  command = plan

  variables {
    public_api_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.public_api_cidrs]
}

run "require_cost_opt_in" {
  command = plan

  variables {
    confirm_paid_sandbox = false
  }

  expect_failures = [var.confirm_paid_sandbox]
}

run "deny_iam_user_admin" {
  command = plan

  variables {
    admin_role_arn = "arn:aws:iam::111122223333:user/not-a-role"
  }

  expect_failures = [var.admin_role_arn]
}

run "reject_duplicate_zones" {
  command = plan

  variables {
    availability_zones = ["us-east-2a", "us-east-2a", "us-east-2b"]
  }

  expect_failures = [var.availability_zones]
}
