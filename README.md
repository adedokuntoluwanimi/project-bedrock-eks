# Project Bedrock

Project Bedrock is InnovateMart's first production-style Kubernetes platform on AWS. It provisions the network, EKS cluster, managed databases, observability, least-privilege developer access, and an event-driven image upload path from one Terraform root.

![Project Bedrock architecture](docs/architecture.png)

## Grading contract

| Requirement | Implemented value |
| --- | --- |
| AWS account | `996255343850` |
| Region | `us-east-1` |
| EKS cluster | `project-bedrock-cluster` |
| VPC name | `project-bedrock-vpc` |
| Namespace | `retail-app` |
| Developer user | `bedrock-dev-view` |
| Assets bucket | `bedrock-assets-alts-soe-tin-025-0089` |
| Lambda function | `bedrock-asset-processor` |
| Project tag | `Project: tinyuka-2025-capstone` |

Kubernetes `1.31` is the default because it was the oldest version still reported as supported by the EKS API in `us-east-1` on 14 August 2026. Check the EKS lifecycle table again immediately before deployment in case AWS support has changed.

## What gets created

- A two-AZ VPC with public and private subnets and one NAT Gateway.
- An EKS control plane with all five control-plane log types and two private `t3.small` workers.
- The CloudWatch Observability add-on for container logs.
- AWS Load Balancer Controller `1.14.0` with an IRSA role.
- The Retail Store `1.6.2` Helm chart in `retail-app`.
- Private, encrypted MySQL and PostgreSQL RDS instances with seven-day backups.
- A DynamoDB carts table accessed through a table-scoped IRSA role.
- Redis and RabbitMQ pods for the allowed in-cluster dependencies.
- A private, encrypted S3 bucket and a least-privilege S3-triggered Lambda.
- The `bedrock-dev-view` user with AWS read-only access, bucket upload access, and namespace-scoped EKS view access.
- A tag-scoped monthly AWS Budget with a forecast alert at 80% of USD 20.

## Prerequisites

Install Terraform 1.11 or newer, AWS CLI, kubectl, and Helm. Authenticate the AWS CLI to account `996255343850` and confirm it before continuing:

```powershell
aws sts get-caller-identity
```

You also need a GitHub repository name and an email address for the budget alert. Keep passwords and keys out of this repository.

## 1. Bootstrap remote state and GitHub OIDC

The bootstrap configuration is separate because Terraform cannot safely create the bucket that stores its own first state. Its small local state contains no application or database credentials; keep it private.

```powershell
Copy-Item bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
# Edit bootstrap/terraform.tfvars with a globally unique bucket and your GitHub repository.
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
terraform -chdir=bootstrap output
```

Use the outputs to:

1. Copy `backend.hcl.example` to `backend.hcl` and set its bucket.
2. Add `TF_STATE_BUCKET` as a GitHub Actions repository variable.
3. Add `AWS_ROLE_TO_ASSUME` as a GitHub Actions repository secret.
4. Add `BUDGET_ALERT_EMAIL` as a GitHub Actions repository secret.

The GitHub OIDC role is restricted to the configured repository. It starts with `AdministratorAccess` because Terraform must create IAM, EKS, VPC, RDS, Lambda, S3, DynamoDB, CloudWatch, and Budget resources. Narrow that bootstrap policy after the stable infrastructure permissions are known.

## 2. Validate and deploy

```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
# Replace the budget email and confirm the current EKS version.

terraform init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform validate
terraform plan -out=bedrock.tfplan
terraform apply bedrock.tfplan
```

Terraform installs both the AWS Load Balancer Controller and application chart. Database passwords are randomly generated, stored in Secrets Manager, and injected into Kubernetes Secrets through sensitive Helm values. They are never root outputs or committed values.

The committed chart also supports the bonus single-command installation pattern. Terraform normally runs this for you; do not create a second release over the Terraform-managed one:

```powershell
helm upgrade --install retail-store ./deploy/retail-store --namespace retail-app --create-namespace --values ./deploy/retail-store/values.yaml
```

For a standalone Helm install, supply the RDS endpoints, generated database passwords, and carts IRSA role through private `--set` values. The checked-in defaults deliberately contain no live credentials.

## 3. Connect and verify

```powershell
aws eks update-kubeconfig --region us-east-1 --name project-bedrock-cluster
kubectl get nodes
kubectl get pods -n retail-app
kubectl wait --for=condition=available deployment --all -n retail-app --timeout=10m
kubectl get ingress -n retail-app
```

Live Retail Store: http://k8s-retailap-ui-6039ab69e6-865822399.us-east-1.elb.amazonaws.com

The hostname is also available in the `ADDRESS` column from `kubectl get ingress`. ALB provisioning can take several minutes after a fresh deployment.

Check logging:

```powershell
aws logs describe-log-groups --log-group-name-prefix /aws/eks/project-bedrock-cluster
aws logs describe-log-groups --log-group-name-prefix /aws/containerinsights/project-bedrock-cluster
```

Check the S3-to-Lambda path:

```powershell
Set-Content sample-image.txt "Project Bedrock upload test"
aws s3 cp sample-image.txt s3://bedrock-assets-alts-soe-tin-025-0089/tests/sample-image.txt
aws logs tail /aws/lambda/bedrock-asset-processor --since 5m
```

The Lambda log must include `Image received: tests/sample-image.txt`.

## 4. Create grading credentials

Terraform creates the IAM user but intentionally does not place secrets in root outputs. Create the console profile and one access key after a successful apply:

```powershell
./scripts/create-grading-credentials.ps1
```

The script writes `.grading-credentials.json`, which is ignored by Git. Copy its values into the private grading document, then store or delete the local file securely.

Configure a temporary AWS CLI profile with those credentials and verify authorization:

```powershell
aws eks update-kubeconfig --region us-east-1 --name project-bedrock-cluster --profile bedrock-dev-view
kubectl get pods -n retail-app
kubectl delete pod <pod-name> -n retail-app
```

The read command must succeed and the delete command must return `Forbidden`.

## 5. CI/CD behavior

Pull requests run formatting, validation, and `terraform plan`; the full result is posted as a PR comment. A failed plan fails the workflow. A push to `main` runs `terraform apply` and uploads `grading.json` as a workflow artifact.

After the first successful deployment, generate and commit the grading file from the Terraform root as required by the exam:

```powershell
terraform output -json | Set-Content grading.json -Encoding UTF8
git add grading.json
git commit -m "Add Project Bedrock grading outputs"
```

Only the five non-sensitive required outputs are exposed: `cluster_endpoint`, `cluster_name`, `region`, `vpc_id`, and `assets_bucket_name`.

## Resilience evidence

RDS automated backups retain one day of recovery points, the maximum allowed by the assessment account's AWS free plan. To demonstrate Kubernetes self-healing, record the pod list, delete one UI pod using the administrator identity, and time its replacement:

```powershell
kubectl get pods -n retail-app -l app.kubernetes.io/name=ui
kubectl delete pod -n retail-app -l app.kubernetes.io/name=ui
kubectl get pods -n retail-app -l app.kubernetes.io/name=ui --watch
```

Save before-and-after screenshots and the recovery time in the submission document.

## Full teardown

Run teardown from the Terraform root while the remote backend still exists:

```powershell
terraform destroy
```

If an S3 object or retained log group blocks deletion, inspect the exact resource name first and remove only Project Bedrock data. The assets bucket uses `force_destroy`, so Terraform normally empties it automatically.

After the root destroy succeeds:

```powershell
aws iam list-access-keys --user-name bedrock-dev-view
# Deactivate or delete the grading key if the IAM user was retained for any reason.

terraform -chdir=bootstrap destroy
```

The bootstrap state bucket may need to be emptied because versioning preserves old state versions. Empty that exact bucket, including versions and delete markers, and then rerun the bootstrap destroy. Never delete the remote state bucket before the root infrastructure is gone.

EKS, NAT Gateway, RDS, and ALB are continuously billable. Destroy the environment promptly after grading.
