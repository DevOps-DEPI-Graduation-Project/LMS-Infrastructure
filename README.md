# Commit Ma3ana LMS — AWS Infrastructure & GitHub Actions CD

This repository owns the AWS infrastructure and Kubernetes manifests for the LMS platform.
**GitHub Actions is the only CI/CD system. Argo CD and Argo CD Image Updater are not used.**

## Target architecture

```
LMS_backend ─────────────┐
LMS-Student-Web ─────────┼─ GitHub Actions (tests -> Docker build -> ECR -> kubectl rollout)
LMS-Admin-Instructor ────┘                              │
                                                       ▼
                                             EKS namespace: lms-dev
                                                       │
Internet -> AWS Load Balancer Controller -> ALB        │
  /api, /admin, /static, /swagger -> Django backend ───┼── RDS MySQL (private)
  /admin-app                  -> Flutter Web           │
  /                           -> Angular Web           │
                                                       └── S3 media (EKS Pod Identity)

AWS Secrets Manager -> External Secrets Operator -> Kubernetes Secret backend-env
```

The Student Mobile Flutter app has its own CI workflow that tests and builds an APK artifact. Its API URL is supplied at build time with `API_BASE_URL`.

## Repositories

| Repository | Application | CI/CD |
|---|---|---|
| `LMS_backend` | Django REST API | Test, build/push ECR, run migrations, deploy backend |
| `LMS-Student-Web` | Angular | Production build, build/push ECR, deploy student-web |
| `LMS-Admin-Instructor` | Flutter Web | Analyze/test, build/push ECR, deploy admin-web |
| `LMS-Student-Mobile` | Flutter Android | Analyze/test, build APK artifact |

## Infrastructure layout

```
terraform/
  modules/{vpc,eks,ecr,iam,s3,rds,workload-identity}
  environments/dev/
kubernetes/
  base/{namespace,backend,student-web,admin-web,ingress}
  overlays/dev/
external-secrets/
  cluster-secret-store.yaml
scripts/
  set-cluster-values.sh
.github/workflows/
  bootstrap-dev.yml
```

Terraform provisions VPC, EKS, ECR, IAM/OIDC, RDS MySQL 8.4, Secrets Manager, and EKS Pod Identity associations. The GitHub Actions infrastructure role can bootstrap cluster-wide add-ons. Application-specific GitHub Actions roles can deploy only into namespace `lms-dev`.

## Important: no Terraform apply until CI/CD is ready

The intended order is:

1. Review and validate Terraform configuration locally.
2. Finish all application CI workflows and verify tests/builds.
3. Finish and review the GitHub Actions OIDC roles and EKS access policies.
4. Run `terraform plan` and inspect every resource and estimated cost.
5. Only after explicit approval, run `terraform apply`.
6. Set `ENABLE_ECR_PUBLISH_AFTER_INFRA=true` in the three EKS application repositories and run their main workflows once to publish the first images to ECR. Keep `ENABLE_EKS_DEPLOY` unset.
7. Run the **Bootstrap Dev Cluster** workflow manually from this repository's Actions tab. It installs platform add-ons, applies Kubernetes resources, and deploys the latest images already published to ECR.
8. Set `ENABLE_EKS_DEPLOY=true` in the three EKS application repositories, then manually rerun their workflows once. Future pushes to `main` will build, publish, migrate (backend), and deploy automatically.
9. Verify migrations, rollout health, ingress and API connectivity.

Do not run `terraform apply` as part of CI. The infrastructure bootstrap workflow is manual and can run only after the cluster exists.

## Required GitHub Actions repository variables

Set `ENABLE_ECR_PUBLISH_AFTER_INFRA=true` in each of the three EKS application repositories to publish the initial images after Terraform apply. Keep `ENABLE_EKS_DEPLOY` unset for the first push. After the Bootstrap Dev Cluster workflow creates the workloads, set `ENABLE_EKS_DEPLOY=true` in each repository to enable continuous deployment. Repositories:

- `LMS_backend`
- `LMS-Student-Web`
- `LMS-Admin-Instructor`

The app workflows use separate gates: `ENABLE_ECR_PUBLISH_AFTER_INFRA=true` permits OIDC, ECR publish, and image pushes; `ENABLE_EKS_DEPLOY=true` permits the Kubernetes rollout step. Keep both unset/false while validating CI before Terraform apply. Pull requests and normal CI runs still test and build locally without AWS access.

For `LMS-Student-Mobile`, set `LMS_API_BASE_URL` to the final public API base URL (for example, `https://<domain>/api`). If unset, the build retains the legacy API URL as a temporary fallback.

## Deployment behavior

### Backend

On a successful main-branch build, GitHub Actions:

1. Authenticates to AWS using GitHub OIDC (no long-lived AWS keys).
2. Pushes an immutable `sha-<7-char-commit>` image to `lms-backend`.
3. Creates a commit-specific Kubernetes Job to run `python manage.py migrate --noinput`.
4. Waits for migrations to complete.
5. Updates the backend Deployment and waits for rollout.

### Angular and Flutter Web

Each web workflow builds and pushes its image to its ECR repository, updates the matching Deployment image with `kubectl set image`, and waits for a successful rollout.

### Secrets and database

The backend reads its environment from `backend-env`, created by External Secrets Operator from AWS Secrets Manager:

- `lms/dev/backend-infra`: Django secret key and RDS connection metadata.
- RDS-managed master secret: database password.
- `lms/dev/backend-email`: SMTP settings; replace placeholders before enabling email features.

RDS MySQL 8.4 remains in private subnets. The media bucket `commit-ma3ana-lms-storage-2026-v3` is an existing external dependency (not created by this Terraform stack); verify it exists before apply. The backend uses EKS Pod Identity for S3 access; no static AWS credentials are stored in Kubernetes.

## Cluster bootstrap workflow

After Terraform has been applied and the cluster is ready, run:

**GitHub → LMS-Infrastructure → Actions → Bootstrap Dev Cluster → Run workflow**

It installs External Secrets Operator and AWS Load Balancer Controller with Helm, resolves the current VPC and RDS secret ARN, applies the ClusterSecretStore and LMS Kubernetes manifests, waits for the backend secret, runs the initial database migrations, deploys the latest ECR images, configures Django's ALB CSRF origin, and prints the ingress status.

The workflow assumes the Terraform-created role:
`arn:aws:iam::110844250998:role/lms-github-infrastructure`.

## API routing

The ALB routes:

- `/api`, `/admin`, `/static`, `/swagger` → Django backend
- `/admin-app` → Flutter Admin/Instructor Web
- `/` → Angular Student Web

Angular uses a same-origin relative API base URL. Flutter Web is built with `BASE_URL=/api/`. Configure the final public domain and HTTPS/ACM certificate before production use.

## Safety and cost

- No workflow runs Terraform apply.
- Application deployments require successful tests/builds and the explicit `ENABLE_ECR_PUBLISH_AFTER_INFRA` repository variable.
- GitHub OIDC replaces static AWS access keys.
- The EKS API endpoint is public so GitHub-hosted runners can reach it; authentication is still required through IAM access entries. App deploy roles are scoped to `lms-dev`; only the infrastructure role has cluster-wide bootstrap access. For stricter network isolation, use a self-hosted runner inside the VPC.
- Review EKS node count/instance type, NAT Gateway, ALB, and RDS sizing in the Terraform plan before approval.
