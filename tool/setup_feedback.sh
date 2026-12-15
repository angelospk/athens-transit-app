#!/usr/bin/env bash
# Run once in Google Cloud Shell with a fresh pool in the selected project.
set -euo pipefail
project=$(gcloud config get-value project)
number=$(gcloud projects describe "$project" --format='value(projectNumber)')
[[ "$number" =~ ^[0-9]+$ ]]
account=staseis-feedback@$project.iam.gserviceaccount.com
pool=staseis-feedback
gcloud services enable sheets.googleapis.com iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com
gcloud iam service-accounts create staseis-feedback --display-name='Staseis feedback viewer'
gcloud iam workload-identity-pools create "$pool" --location=global
gcloud iam workload-identity-pools providers create-oidc github \
  --location=global --workload-identity-pool="$pool" \
  --issuer-uri=https://token.actions.githubusercontent.com \
  --attribute-mapping='google.subject=assertion.sub,attribute.repository_id=assertion.repository_id' \
  --attribute-condition="assertion.repository_owner_id=='55174356' && assertion.repository_id=='1435514252' && assertion.ref=='refs/heads/main' && assertion.workflow_ref=='angelospk/athens-transit-app/.github/workflows/feedback.yml@refs/heads/main' && assertion.event_name in ['schedule','workflow_dispatch']"
gcloud iam service-accounts add-iam-policy-binding "$account" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/$number/locations/global/workloadIdentityPools/$pool/attribute.repository_id/1435514252"
printf 'Viewer: %s\nFEEDBACK_PROJECT_ID=%s\nFEEDBACK_PROJECT_NUMBER=%s\n' "$account" "$project" "$number"
