# LMS (Commit Ma3ana) – Infrastructure & GitOps

Terraform + Argo CD + Argo CD Image Updater + External Secrets + AWS Load Balancer Controller for the LMS platform.

## Architecture

```
GitHub repos (LMS_backend, LMS-Student-Web, LMS-Admin-Instructor)
      │  push to main
      ▼
GitHub Actions (OIDC, no static keys) ── build ──► Amazon ECR  (tags: sha-<7 chars>, immutable)
                                                      │
                                    Argo CD Image Updater (polls ECR, newest sha-* tag)
                                                      │ git commit: kubernetes/overlays/dev/kustomization.yaml
                                                      ▼
                           this repo (main) ◄── Argo CD (auto-sync, prune, self-heal)
                                                      │
                                                      ▼
 Internet ─► ALB (AWS LB Controller, one group)
              ├─ /api /admin /static /swagger ─► backend (Django, :8000) ─► RDS MySQL (private subnets)
              │                                      └─► S3 media bucket (Pod Identity)
              ├─ /admin-app ───────────────────► admin-web (Flutter web)
              └─ /  ───────────────────────────► student-web (Angular)

Secrets: AWS Secrets Manager ─► External Secrets Operator ─► Kubernetes Secret `backend-env`
```

How the three apps are wired together

| From | To | How |
|---|---|---|
| Student Web (Angular) | Backend | built with `baseUrl: '/'`, calls `/api/...`; the ALB sends `/api` to the `backend` Service |
| Admin/Instructor (Flutter web) | Backend | built with `--dart-define=BASE_URL=/api/` and `--base-href=/admin-app/`; same ALB, same origin (no CORS) |
| Backend (Django) | MySQL | `DB_HOST/PORT/NAME/USER` + `DB_PASSWORD` env vars from the `backend-env` Secret (RDS endpoint + RDS-managed password) |
| Backend | S3 | boto3 default credentials via EKS Pod Identity (role `lms-dev-backend-pod`) |

Note: the LMS code does not use Redis (`django-redis` is installed but no cache is configured), so no Redis pod is deployed.

## Repository layout

```
terraform/
  modules/{vpc,eks,ecr,iam,s3,rds,workload-identity}
  environments/dev/
kubernetes/
  base/{namespace,backend,student-web,admin-web,ingress}
  overlays/dev/           <- Argo CD syncs this; Image Updater edits its `images:` tags
argocd/
  bootstrap/root-app.yaml <- apply once (app-of-apps)
  apps/                   <- lms-dev + platform add-ons (ESO, LB controller, Image Updater)
  image-updater/          <- ImageUpdater CR, ECR token refresher, git credentials
external-secrets/         <- ClusterSecretStore
scripts/set-cluster-values.sh
```

## Setup

1. **Terraform** (needs `terraform >= 1.10`, run `terraform init` again – a `random` provider was added)
   ```bash
   cd terraform/environments/dev
   terraform init && terraform apply
   ```
   Creates VPC, EKS, ECR, IAM, **RDS MySQL**, Secrets Manager secrets and the Pod Identity associations.
2. **Fill the two secrets that Terraform cannot know** (AWS console or CLI):
   - `lms/dev/backend-email` – real SMTP values.
   - `lms/dev/gitops-git-creds` – `{"username":"<github-user>","password":"<PAT with repo write on this repo>"}`.
3. **Copy Terraform outputs into the manifests, then commit**
   ```bash
   ./scripts/set-cluster-values.sh && git commit -am "chore: cluster values" && git push
   ```
4. **Install Argo CD** (Helm, namespace `argocd`) if not already installed, then bootstrap:
   ```bash
   aws eks update-kubeconfig --name lms-dev-eks --region eu-north-1
   kubectl apply -f argocd/bootstrap/root-app.yaml
   ```
   Argo CD installs External Secrets, the AWS Load Balancer Controller, Image Updater (waves 0–2) and then the LMS app (wave 3).
5. **First-run ECR token** (otherwise wait ≤ 6 h for the CronJob):
   ```bash
   kubectl -n argocd create job --from=cronjob/ecr-credentials-sync ecr-sync-first-run
   ```
6. **Application repos** – set Actions variable `ENABLE_ECR_PUBLISH=true` on `LMS_backend`, `LMS-Student-Web`, `LMS-Admin-Instructor`, then push to `main`.
7. Get the URL: `kubectl -n lms-dev get ingress` → ALB hostname. Put `http://<alb-hostname>` in `CSRF_EXTRA_ORIGINS` (`kubernetes/base/backend/configmap.yaml`) so Django admin login works.

## CI/CD flow

1. Developer pushes to `main` in an app repo → GitHub Actions tests, builds the Docker image and pushes `lms-<app>:sha-<commit>` to ECR (OIDC role per repo).
2. Image Updater sees the newest `sha-*` tag and commits it to `kubernetes/overlays/dev/kustomization.yaml`.
3. Argo CD syncs: ExternalSecret (wave 0) → DB migration Job (wave 1) → Deployments (wave 2). Rolling update, self-heal on drift.

## Known assumptions to double-check

- `engine_version = "8.0.46"` in `environments/dev/main.tf` must be an available RDS MySQL version in `eu-north-1` (`aws rds describe-db-engine-versions --engine mysql`).
- Helm chart versions are `1.*`; pin exact versions once validated. Image Updater must be v1.x (CRD-based).
- The initial tags in the overlay (`sha-8d9649b`, `sha-e7e52e8`, `sha-382fbae`) must exist in ECR, otherwise pods show `ImagePullBackOff` until CI publishes the first image.
- HTTPS (bonus): needs a domain + ACM certificate; see the commented annotations in `kubernetes/base/ingress/ingress.yaml`.
