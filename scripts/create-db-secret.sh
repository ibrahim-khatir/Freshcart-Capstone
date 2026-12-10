#!/usr/bin/env bash
# Creates the database Secret OUTSIDE of Git and Helm.
# In production you'd use AWS Secrets Manager + External Secrets Operator instead.
set -euo pipefail
NS="${NAMESPACE:-freshcart}"
NAME="${SECRET_NAME:-freshcart-db}"

if kubectl get secret "$NAME" -n "$NS" >/dev/null 2>&1; then
  echo "secret $NS/$NAME already exists - leaving it alone"
  exit 0
fi

PASSWORD="$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)"
kubectl create secret generic "$NAME" -n "$NS" \
  --from-literal=username=freshcart \
  --from-literal=password="$PASSWORD"
echo "created secret $NS/$NAME (the password is only stored in the cluster)"
