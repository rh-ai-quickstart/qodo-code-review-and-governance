SHELL := /bin/bash
.ONESHELL:
.SHELLFLAGS := -eu -o pipefail -c

REGISTRY := artifacts-self-hosted.qodo.ai
CHART := oci://$(REGISTRY)/codium-stack/qodo-onprem/qodo-onprem
VERSION := 7.32.8
PROFILES := deploy/helm/profiles
WORK := $(HOME)/qodo-eval
# Both base profiles require the qodo-eval namespace.
KUBE := kubectl -n qodo-eval
HELM_FLAGS := --namespace qodo-eval --version $(VERSION) --timeout 15m --wait
PROFILE ?= openshift
CHROME ?= google-chrome
# Default model endpoint for make test-model: Red Hat's demo MaaS.
DEFAULT_MODEL_BASE_URL := https://maas-rhdp.apps.maas.redhatworkshops.io/v1

.PHONY: help lint test check-maas prepare deploy install verify sign-in promote-admin test-model connect-model private-access undeploy uninstall teardown
help:
	@echo 'Local: lint, test'
	echo 'Cluster administrator: check-maas, prepare EVALUATOR=username, teardown CONFIRM=delete-qodo-eval'
	echo 'Evaluator: deploy (test-model, then install), undeploy'
	echo 'Evaluator: install [PROFILE=openshift-private], verify, sign-in, promote-admin, uninstall'
	echo 'Optional: test-model, connect-model, private-access'

lint:
	helm lint deploy/helm

test: lint
	helm template smoke deploy/helm --set model.name=test,model.endpoint=https://example.invalid \
		--show-only templates/test-model-access.yaml >/dev/null

check-maas:
	@cli=kubectl
	if ! command -v kubectl >/dev/null; then cli=oc; fi
	if ! result=$$("$$cli" get datascienceclusters.datasciencecluster.opendatahub.io \
		-o 'jsonpath={range .items[*]}{.metadata.name}{"|"}{.spec.components.kserve.modelsAsService.managementState}{"|"}{.status.conditions[?(@.type=="ModelsAsAServiceReady")].status}{"|"}{.spec.components.aigateway.modelsAsAService.managementState}{"\n"}{end}'); then
		echo "Cannot verify local MaaS. Check cluster access, DataScienceCluster permissions and the OpenShift AI installation." >&2
		exit 1
	fi
	if [[ -z "$$result" ]]; then
		echo "No DataScienceCluster found. Configure OpenShift AI before enabling local MaaS." >&2
		exit 1
	fi
	while IFS='|' read -r name state ready gateway; do
		echo "$$name: AI gateway modelsAsAService managementState=$${gateway:-unset} (informational)"
		if [[ "$$state" != Managed ]]; then
			echo "$$name: local MaaS is not enabled under OpenShift AI management (managementState=$${state:-unset}). See README Option B to enable it." >&2
			exit 1
		elif [[ "$$ready" != True ]]; then
			echo "$$name: local MaaS readiness is unconfirmed (ModelsAsAServiceReady=$${ready:-unset}). Check DataScienceCluster conditions." >&2
			exit 1
		fi
		echo "$$name: local MaaS is enabled and ready. Run make test-model to check model access."
	done <<< "$$result"

prepare:
	@: "$${EVALUATOR:?Set EVALUATOR to the evaluator username}"
	kubectl create namespace qodo-eval
	kubectl label namespace qodo-eval quickstart=qodo-eval
	$(KUBE) create rolebinding qodo-evaluator --clusterrole=admin --user="$$EVALUATOR"
	kubectl get storageclass
	if [[ "$${SELF_SIGNED:-}" == true ]]; then
		kubectl get configmap default-ingress-cert -n openshift-config-managed \
			-o jsonpath='{.data.ca-bundle\.crt}' | \
			$(KUBE) create secret generic custom-ca-cert --from-file=router-ca.pem=/dev/stdin
	fi

deploy: test-model install

install:
	@kubectl config current-context
	mkdir -p "$(WORK)"
	case "$(PROFILE)" in
		openshift)
			console=$$(kubectl get configmap console-public -n openshift-config-managed -o jsonpath='{.data.consoleURL}')
			[[ "$$console" == https://console-openshift-console.?* ]] || { echo "Cannot determine the apps domain"; exit 1; }
			domain=$${console#https://console-openshift-console.}
			sed "s/CLUSTER_APPS_DOMAIN/$$domain/g" $(PROFILES)/openshift/values.yaml > "$(WORK)/values.yaml"
			;;
		openshift-private) cp $(PROFILES)/openshift-private/values.yaml "$(WORK)/values.yaml" ;;
		*) echo "Unknown profile: $(PROFILE)"; exit 1 ;;
	esac
	source scripts/deploy-env.sh
	[[ -n "$${QODO_EMAIL:-}" ]] || read -rp 'Qodo Trial email: ' QODO_EMAIL
	[[ "$$QODO_EMAIL" =~ ^[^[:space:]/:]+@[^[:space:]/:]+$$ ]] || { echo "Enter only the Trial email, such as name@example.com"; exit 1; }
	login=(helm registry login $(REGISTRY) --username "$$QODO_EMAIL")
	if [[ -n "$${QODO_LICENSE_ID:-}" ]]; then
		printf '%s' "$$QODO_LICENSE_ID" | "$${login[@]}" --password-stdin
	else
		"$${login[@]}"
	fi
	values=(-f "$(WORK)/values.yaml") suspend=true
	if [[ -f "$(WORK)/model-values.yaml" ]]; then
		echo "Including the model values from make test-model: $(WORK)/model-values.yaml"
		values+=(-f "$(WORK)/model-values.yaml") suspend=false
	fi
	helm upgrade --install qodo $(CHART) $(HELM_FLAGS) "$${values[@]}"
	$(KUBE) patch cronjob qodo-sync-installations -p "{\"spec\":{\"suspend\":$$suspend}}"

verify:
	$(KUBE) get pods,jobs,pvc,routes

sign-in:
	@$(KUBE) get secret qodo-zitadel-secrets -o jsonpath='{.data.ZITADEL_INITIAL_ADMIN_PASSWORD}' | base64 -d
	echo
	awk '/appHostname:/ {print "https://" $$2} /authHostname:/ {print "zitadel-admin@zitadel." $$2}' "$(WORK)/values.yaml"

promote-admin:
	$(KUBE) exec deploy/qodo-platform -- python -m modules.auth.scripts.promote_admin_cli \
		--email admin@qodo-eval.internal --workspace-id onprem-workspace --yes

test-model:
	@source scripts/deploy-env.sh
	[[ -n "$${MODEL_BASE_URL:-}" ]] || read -rp 'Model base URL [$(DEFAULT_MODEL_BASE_URL)]: ' MODEL_BASE_URL
	MODEL_BASE_URL=$${MODEL_BASE_URL:-$(DEFAULT_MODEL_BASE_URL)}
	[[ -n "$${CHAT_MODEL:-}" ]] || read -rp 'Chat model: ' CHAT_MODEL
	[[ -n "$${EMBEDDING_MODEL:-}" ]] || read -rp 'Embedding model: ' EMBEDDING_MODEL
	[[ -n "$${CHAT_CONTEXT_TOKENS:-}" ]] || read -rp 'Chat context window in tokens: ' CHAT_CONTEXT_TOKENS
	[[ -n "$${EMBEDDING_DIMENSIONS:-}" ]] || read -rp 'Embedding dimensions (press Enter if the model accepts the dimensions parameter): ' EMBEDDING_DIMENSIONS
	if [[ "$$EMBEDDING_DIMENSIONS" == auto ]]; then EMBEDDING_DIMENSIONS=; fi
	[[ "$$MODEL_BASE_URL" == https://*/v1 && "$$CHAT_CONTEXT_TOKENS" =~ ^[1-9][0-9]*$$ ]] || exit 1
	[[ -z "$$EMBEDDING_DIMENSIONS" || "$$EMBEDDING_DIMENSIONS" =~ ^[1-9][0-9]*$$ ]] || exit 1
	for value in "$$MODEL_BASE_URL" "$$CHAT_MODEL" "$$EMBEDDING_MODEL"; do
		[[ "$$value" =~ ^[a-zA-Z0-9._:/+-]+$$ ]] || { echo "Invalid endpoint or model name"; exit 1; }
	done
	MODEL_API_KEY=$${MODEL_API_KEY:-$${MAAS_API_KEY:-}}
	if [[ "$${RESET_KEY:-}" == 1 ]]; then $(KUBE) delete secret qodo-openai --ignore-not-found; fi
	secret=$$($(KUBE) get secret qodo-openai --ignore-not-found -o name)
	if [[ -z "$$secret" ]]; then
		if [[ -z "$$MODEL_API_KEY" ]]; then
			read -rsp 'Model API key: ' MODEL_API_KEY
			echo
		fi
		printf '%s' "$$MODEL_API_KEY" | $(KUBE) create secret generic qodo-openai --from-file=OPENAI_API_KEY=/dev/stdin
	fi
	unset MODEL_API_KEY MAAS_API_KEY
	$(KUBE) run qodo-model-check --rm -i --restart=Never \
	  --image=registry.access.redhat.com/ubi9/ubi-minimal \
	  --env=MODEL_BASE_URL="$$MODEL_BASE_URL" --env=CHAT_MODEL="$$CHAT_MODEL" \
	  --env=EMBEDDING_MODEL="$$EMBEDDING_MODEL" --env=EMBEDDING_DIMENSIONS="$$EMBEDDING_DIMENSIONS" --override-type=strategic \
	  --overrides='{"spec":{"volumes":[{"name":"custom-ca","secret":{"secretName":"custom-ca-cert","optional":true}}],
	    "containers":[{"name":"qodo-model-check",
	    "volumeMounts":[{"name":"custom-ca","mountPath":"/custom-ca","readOnly":true}],
	    "env":[{"name":"MODEL_API_KEY","valueFrom":{"secretKeyRef":{"name":"qodo-openai","key":"OPENAI_API_KEY"}}}],
	    "securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},
	      "runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}}}]}}' \
	  -- sh -c '
	set -eu
	if ls /custom-ca/* >/dev/null 2>&1; then
	  cat /etc/pki/tls/certs/ca-bundle.crt /custom-ca/* > /tmp/ca-bundle.pem
	  export CURL_CA_BUNDLE=/tmp/ca-bundle.pem
	fi
	url="$${MODEL_BASE_URL%/}"
	auth="Authorization: Bearer $$MODEL_API_KEY"
	chat=$$(curl -fsS --max-time 60 "$$url/chat/completions" -H "$$auth" -H "Content-Type: application/json" -d "{\"model\":\"$$CHAT_MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Call the get_status tool.\"}],\"tools\":[{\"type\":\"function\",\"function\":{\"name\":\"get_status\",\"description\":\"Return the service status.\",\"parameters\":{\"type\":\"object\",\"properties\":{}}}}],\"max_tokens\":256}" | tr -d " \n\t")
	case "$$chat" in *\"tool_calls\":\[\{*) echo "Chat model: tool call OK" ;; *) echo "Chat model: no tool call in the response"; exit 1 ;; esac
	for dim in $${EMBEDDING_DIMENSIONS:-2000 1024}; do
	  size=",\"dimensions\":$$dim"; [ -z "$${EMBEDDING_DIMENSIONS:-}" ] || size=
	  emb=$$(curl -fsS --max-time 60 "$$url/embeddings" -H "$$auth" -H "Content-Type: application/json" -d "{\"model\":\"$$EMBEDDING_MODEL\",\"input\":\"Qodo\",\"encoding_format\":\"float\"$$size}" | tr -d " \n\t")
	  values=$${emb#*\"embedding\":\[}; values=$${values%%\]*}
	  n=$$(( $$(printf %s "$$values" | tr -cd , | wc -c) + 1 ))
	  [ "$$n" -eq "$$dim" ] || { echo "Embedding model: returned $$n values, not $$dim"; exit 1; }
	  echo "Embedding model: $$dim values OK"
	done'
	mkdir -p "$(WORK)"
	pr_dim=$${EMBEDDING_DIMENSIONS:-2000} rules_dim=$${EMBEDDING_DIMENSIONS:-1024} send=true drop=false
	[[ -z "$$EMBEDDING_DIMENSIONS" ]] || { send=false; drop=true; }
	sed -e "s#MODEL_BASE_URL#$$MODEL_BASE_URL#g" -e "s#CHAT_MODEL_NAME#$$CHAT_MODEL#g" \
		-e "s#EMBEDDING_MODEL_NAME#$$EMBEDDING_MODEL#g" -e "s#CHAT_CONTEXT_TOKENS#$$CHAT_CONTEXT_TOKENS#g" \
		-e "s#PR_EMBEDDING_DIMENSIONS#$$pr_dim#g" -e "s#RULES_EMBEDDING_DIMENSIONS#$$rules_dim#g" \
		-e "s#SEND_EMBEDDING_DIMENSIONS#$$send#g" -e "s#DROP_EMBEDDING_DIMENSIONS#$$drop#g" \
		$(PROFILES)/model/values.yaml > "$(WORK)/model-values.yaml"

connect-model:
	helm upgrade qodo $(CHART) $(HELM_FLAGS) -f "$(WORK)/values.yaml" -f "$(WORK)/model-values.yaml"
	$(KUBE) patch cronjob qodo-sync-installations -p '{"spec":{"suspend":false}}'

private-access: sign-in
	@spki=$$($(KUBE) get secret qodo-private-tls -o jsonpath='{.data.tls\.crt}' | base64 -d | \
		openssl x509 -pubkey -noout | openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | base64)
	log=$$(mktemp)
	$(KUBE) port-forward --address 127.0.0.1 service/qodo-private-gateway 8443:443 > "$$log" &
	tunnel=$$!
	trap 'kill "$$tunnel" 2>/dev/null || true; rm -f "$$log"' EXIT
	until grep -q 'Forwarding from 127.0.0.1:8443' "$$log"; do
		kill -0 "$$tunnel" 2>/dev/null || { echo 'Private tunnel failed'; exit 1; }
		sleep 0.2
	done
	"$(CHROME)" --user-data-dir="$(WORK)/chrome-profile" \
		--host-resolver-rules="MAP *.qodo-eval.svc.cluster.local 127.0.0.1:8443" \
		--ignore-certificate-errors-spki-list="$$spki" https://qodo-app.qodo-eval.svc.cluster.local

undeploy: uninstall

uninstall:
	helm uninstall qodo --namespace qodo-eval
	helm registry logout $(REGISTRY)

teardown:
	@[[ "$${CONFIRM:-}" == delete-qodo-eval ]] || { echo 'Requires CONFIRM=delete-qodo-eval'; exit 1; }
	kubectl delete namespace -l quickstart=qodo-eval --field-selector metadata.name=qodo-eval
