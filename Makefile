SHELL := /bin/bash

CLUSTER  ?= freshcart
ACCOUNT  ?= 000000000000
REGION   ?= us-east-1
ENV      ?= local
NS       ?= freshcart

API_VERSION ?= 1.0.0
WEB_VERSION ?= 1.0.0
# BROKEN=true builds an api whose readiness check never passes (for rollback drills)
BROKEN      ?= false

# Where `docker push` sends images (Floci, path-style) ...
PUSH_REGISTRY    := localhost:4566/$(ACCOUNT)/$(REGION)
# ... and the production-style name pods use (the k3d mirror maps it to Floci).
CLUSTER_REGISTRY := $(ACCOUNT).dkr.ecr.$(REGION).amazonaws.com

# Every aws/terraform command in this Makefile talks to Floci, never to real AWS.
export AWS_ENDPOINT_URL      := http://localhost:4566
export AWS_ACCESS_KEY_ID     := test
export AWS_SECRET_ACCESS_KEY := test
export AWS_DEFAULT_REGION    := $(REGION)

.DEFAULT_GOAL := help
.PHONY: help up down floci infra cluster images image-api image-web import platform secret app status smoke loop rbac-check

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

up: floci infra cluster images platform secret app smoke ## Build everything from zero

floci: ## Start Floci (local AWS)
	docker compose -f infra/local/docker-compose.yaml up -d
	@until curl -sf $(AWS_ENDPOINT_URL)/_floci/health >/dev/null; do echo "waiting for floci..."; sleep 2; done

infra: ## Terraform: ECR repos + S3 bucket in Floci
	terraform -chdir=infra/local init -input=false
	terraform -chdir=infra/local apply -auto-approve -input=false

cluster: ## Create the k3d cluster (1 control plane + 3 workers)
	@k3d cluster get $(CLUSTER) >/dev/null 2>&1 || k3d cluster create --config infra/local/k3d-cluster.yaml
	kubectl config use-context k3d-$(CLUSTER)
	kubectl wait --for=condition=Ready nodes --all --timeout=180s
	kubectl get nodes -L workload

images: image-api image-web ## Build and push both images to Floci ECR

up: floci infra cluster images import platform secret app smoke ## Build everything from zero

image-api:
	docker build -t $(PUSH_REGISTRY)/freshcart/api:$(API_VERSION) \
	  --build-arg APP_VERSION=$(API_VERSION) --build-arg BREAK_READINESS=$(BROKEN) apps/api
	docker push $(PUSH_REGISTRY)/freshcart/api:$(API_VERSION)

image-web:
	docker build -t $(PUSH_REGISTRY)/freshcart/web:$(WEB_VERSION) apps/web
	docker push $(PUSH_REGISTRY)/freshcart/web:$(WEB_VERSION)

import: ## Fallback: load images straight into k3d if pulling from Floci fails
	docker tag $(PUSH_REGISTRY)/freshcart/api:$(API_VERSION) $(CLUSTER_REGISTRY)/freshcart/api:$(API_VERSION)
	docker tag $(PUSH_REGISTRY)/freshcart/web:$(WEB_VERSION) $(CLUSTER_REGISTRY)/freshcart/web:$(WEB_VERSION)
	k3d image import -c $(CLUSTER) \
	  $(CLUSTER_REGISTRY)/freshcart/api:$(API_VERSION) $(CLUSTER_REGISTRY)/freshcart/web:$(WEB_VERSION)

platform: ## Namespaces, RBAC, node agent, platform network policies
	kubectl apply -k platform/

secret: ## Create the DB secret (outside Git)
	./scripts/create-db-secret.sh

app: ## Install/upgrade the FreshCart Helm release
	helm upgrade --install freshcart charts/freshcart -n $(NS) \
	  -f environments/$(ENV)/values.yaml \
	  --set api.image.tag=$(API_VERSION) --set web.image.tag=$(WEB_VERSION) \
	  --timeout 5m
	kubectl rollout status statefulset/freshcart-db -n $(NS) --timeout=5m
	kubectl rollout status deployment/freshcart-web -n $(NS) --timeout=5m
	kubectl rollout status deployment/freshcart-api -n $(NS) --timeout=5m
status: ## What's running where
	kubectl get nodes -L workload
	kubectl get pods -n $(NS) -o wide
	kubectl get pods -n platform -o wide
	kubectl get hpa,pdb,pvc,cronjob -n $(NS)

smoke: ## End-to-end test through the ingress
	./scripts/smoke-test.sh

loop: ## Continuous request loop for drills
	./scripts/request-loop.sh

rbac-check: ## Prove the access model
	@for c in "get pods" "get secrets" "delete pods" "create pods/exec"; do \
	  printf 'contractor  %-16s -> ' "$$c"; kubectl auth can-i $$c -n $(NS) --as contractor; done
	@printf 'deployer    %-16s -> ' "list nodes"; kubectl auth can-i list nodes --as system:serviceaccount:$(NS):freshcart-deployer || true
	@printf 'deployer    %-16s -> ' "create deploy"; kubectl auth can-i create deployments -n $(NS) --as system:serviceaccount:$(NS):freshcart-deployer
	@printf 'auditor     %-16s -> ' "list pods -A"; kubectl auth can-i list pods -A --as auditor --as-group freshcart-auditors

down: ## Tear everything down
	-helm uninstall freshcart -n $(NS)
	-k3d cluster delete $(CLUSTER)
	-terraform -chdir=infra/local destroy -auto-approve -input=false
	-docker compose -f infra/local/docker-compose.yaml down -v
