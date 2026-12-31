#!/usr/bin/env bash
set -euo pipefail

# Edit these 2 lines before running
PROJECT_ID="projects-2027"
REGION="us-central1"

STATE_BUCKET="tfstate-${PROJECT_ID}"
GITHUB_REPO="srk310590/gcp-infra-pipeline"
SA_EMAIL="sa-infra-ci@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud config set project "$PROJECT_ID"
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")

# Enable required APIs
gcloud services enable \
  container.googleapis.com \
  compute.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  sts.googleapis.com

# Create versioned GCS bucket for Terraform state
gcloud storage buckets create "gs://$STATE_BUCKET" \
  --location="$REGION" \
  --uniform-bucket-level-access
gcloud storage buckets update "gs://$STATE_BUCKET" --versioning

# Create CI service account + permissions
gcloud iam service-accounts create sa-infra-ci \
  --display-name="Infra CI Service Account"

gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$SA_EMAIL" \
  --role="roles/container.admin"

gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$SA_EMAIL" \
  --role="roles/iam.serviceAccountUser"

gcloud storage buckets add-iam-policy-binding "gs://$STATE_BUCKET" \
  --member="serviceAccount:$SA_EMAIL" \
  --role="roles/storage.objectAdmin"

# Workload Identity Federation for GitHub Actions
gcloud iam workload-identity-pools create github-pool \
  --location="global" \
  --display-name="GitHub Actions Pool"

gcloud iam workload-identity-pools providers create-oidc github-provider \
  --location="global" \
  --workload-identity-pool="github-pool" \
  --display-name="GitHub Provider" \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
  --attribute-condition="assertion.repository=='${GITHUB_REPO}'"

gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/attribute.repository/${GITHUB_REPO}"

echo ""
echo "=== Paste these into GitHub Actions Variables ==="
echo "GCP_PROJECT_ID   = $PROJECT_ID"
echo "GCP_REGION       = $REGION"
echo "TF_STATE_BUCKET  = $STATE_BUCKET"
echo "GCP_SA_EMAIL     = $SA_EMAIL"
echo "WIF_PROVIDER     = projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
