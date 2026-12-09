# Qodo - The AI Code Review and Governance Layer.

See how Qodo on OpenShift catches critical bugs and enforces enterprise dependency policies in a single pull request, before code reaches production.

## Table of Contents

- [Quick Start](#quick-start)
- [Overview](#overview)
- [Detailed description](#detailed-description)
  - [See it in action](#see-it-in-action)
  - [Architecture diagrams](#architecture-diagrams)
- [Requirements](#requirements)
  - [Minimum hardware requirements](#minimum-hardware-requirements)
  - [Minimum software requirements](#minimum-software-requirements)
  - [Required user permissions](#required-user-permissions)
- [Deploy the retail PR demo](#deploy-the-retail-pr-demo)
  - [Prerequisites](#prerequisites)
  - [Installation](#installation)
    - [If your quickstart requires a model](#if-your-quickstart-requires-a-model)
    - [Testing model access (before deploying)](#testing-model-access-before-deploying)
  - [Validating the deployment](#validating-the-deployment)
- [Repository structure](#repository-structure)
- [References](#references)
- [Tags](#tags)

## Quick Start

Install Qodo 7.32.8 in an OpenShift project with one `values.yaml`, sign in and connect your Git provider from the portal. OpenShift Routes are the default; a private option keeps everything inside the cluster. Follow [QUICKSTART.md](QUICKSTART.md).

## Overview

This quickstart demonstrates how Qodo on Red Hat OpenShift brings AI-powered code review and governance into enterprise development workflows. It helps engineering teams improve code quality, enforce organizational standards, and maintain consistency across human-written and AI-generated code. Using a real-world retail scenario, you'll learn how to detect critical defects and prevent policy violations before code reaches production. [Explore Qodo’s code review and governance platform](https://www.qodo.ai/)

## Detailed description

A developer adds stock reservations and a new dependency to the same pull request. The subtraction looks reasonable when stock is plentiful. When demand exceeds supply, it leaves inventory negative. The dependency creates a second review question. Its tarball comes directly from public npm, while this retailer requires its internal registry.

Give Qodo the registry policy once. On the pull request, the checkout developer can inspect the stock calculation alongside the policy finding, reproduce the oversell locally, and push one fix. The reviewer can then trace what changed between commits in the Qodo portal. For a retailer with several teams, that shared rule carries an engineering decision into each team’s review. [How a Fortune 100 retailer uses Qodo](https://www.qodo.ai/blog/case-study-fortune-100-company-improves-code-quality-with-qodo/)

### See it in action

[Watch Qodo’s 3.0 product overview on YouTube](https://www.youtube.com/watch?v=ulEZK4SIDRs) for a look at how teams apply their engineering standards to AI-generated code.

### Architecture diagrams

![The Git provider sends a review webhook to Qodo on OpenShift. Qodo calls the OpenShift AI model endpoint and publishes findings to the pull request and its portal.](docs/images/qodo-openshift-architecture.svg)

The Git provider delivers the review event to the webhook Route. Qodo loads the diff and the team’s active rule, sends the review request through its AI gateway, and records the findings. The developer sees them on the PR and in the portal.

## Requirements

The following requirements apply to the optional retail PR review demo.

| Dependency | What you need |
| --- | --- |
| **PostgreSQL with pgvector** | The default installation uses external PostgreSQL 15 or 16. Allow pods to reach it on TCP 5432, configure database TLS, and supply the installation user’s password in the project Secret `qodo-db-admin` under `POSTGRES_PASSWORD`. The `vector` extension must be creatable in `rag_db` and `qodo_rules`. **This demo uses bundled PostgreSQL**. Its values enable the server, point applications at `qodo-postgres`, and let Helm create the credential. [Database setup](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview#5-database) |
| **OpenShift and persistent storage** | A dedicated project, schedulable workers, and a StorageClass or matching ReadWriteOnce volumes. Allocate claims for the repository cache, bundled Redis and RabbitMQ, and the demo’s PostgreSQL database. [Storage configuration](https://docs.qodo.ai/on-prem/persistent-storage) |
| **Routing, DNS, and TLS** | An OpenShift router and a certificate covering the six hostnames under your base domain, `app`, `api`, `portal-api`, `auth`, `sdk`, and `git`. The Git provider must reach the webhook over HTTPS. Pods need access to the sign-in hostname, the Git provider, the identity provider, model endpoints, and backing services. Supply your CA certificate when a dependency uses private trust. [Network requirements](https://docs.qodo.ai/on-prem/qodo-on-premise/network-and-security-considerations) |
| **Licensed release and registry access** | Obtain the Qodo registry username, license ID, chart version, and matching base and customer values. The Helm client needs HTTPS access to `artifacts-self-hosted.qodo.ai` and workers must pull images from `artif-reg-self-hosted.codium.ai` or your configured mirror. [Registry prerequisites](https://docs.qodo.ai/on-prem/qodo-on-premise/critical-prerequisites) |
| **Single sign-on** | Register Qodo with a supported identity provider such as Entra ID, Okta, Ping Identity, or Google Workspace. Configure its callback URL and supply its client credentials in the project. [SSO configuration](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview) |
| **AI model access** | Supply reachable chat and embedding endpoints, credentials, and the model names expected by your release. The review model must support tool calls. The bundled gateway forwards requests to the models you provision. [AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway) |
| **Git integration** | A reachable, supported Git provider, a demo repository, and the credentials and permissions required to connect that repository to Qodo. Follow the setup guide for your provider. [Git provider setup](https://docs.qodo.ai/on-prem/git-integration/setup-the-git-integration) |

If your deployment enables monitoring, autoscaling, or external secret synchronization, prepare the corresponding Prometheus/Grafana stack, KEDA installation, or External Secrets Operator and secret store first. [Optional infrastructure dependencies](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements)

### Minimum hardware requirements

Size workers from the CPU and memory requests in your release’s rendered chart. Each pod must fit on one eligible node. Leave headroom for concurrent reviews, indexing, setup jobs, and rolling updates. A separately hosted model uses its own compute. [Qodo capacity planning](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#cluster-access-and-capacity)

For a starting storage budget, the documented claims are 50 GiB for the repository cache, 8 GiB for RabbitMQ, 5 GiB for Redis, and 20 GiB for bundled PostgreSQL. Adjust the claims for repository size, queue traffic, retention, and backups. [Persistent storage sizing](https://docs.qodo.ai/on-prem/persistent-storage)

### Minimum software requirements

| Component | Version or capability |
| --- | --- |
| Cluster | Qodo documents Kubernetes 1.25 or later. Its published OpenShift support statement covers Qodo 3.1 on OpenShift Container Platform 4.12 or later. Confirm the product and chart versions in your evaluation bundle. [OpenShift support](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#red-hat-openshift-support) |
| Deployment client | Helm 3 with OCI registry support and an authenticated OpenShift CLI (`oc`) compatible with your cluster. [Helm prerequisites](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview#1-prerequisites) |
| Demo workstation | Git and Node.js 18 or later for the model probe and the local inventory checks. |

### Required user permissions

- **OpenShift installer.** Use an account with permission to install Helm releases and manage workloads, Services, Routes, Secrets, and volume claims in the dedicated project. The platform administrator provisions the router, DNS, TLS, StorageClass, and project access.
- **External database administrator (external PostgreSQL only).** Grant the installation role `LOGIN`, `CREATEDB`, `CREATEROLE`, and the role-management grants in the release’s `READINESS.md`. The Agent Runtime identity must lack `SUPERUSER` and `BYPASSRLS`. Confirm who owns backups and restores. [Database preparation](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#database-preparation)
- **Model consumer.** Obtain permission to call the selected chat and embedding models from the Qodo project.
- **Git provider and Qodo.** Have an administrator authorize the integration for the demo repository using the provider’s setup guide. The developer needs permission to push a branch and submit a change for review. A Qodo workspace administrator can activate the repository-scoped review rule.

## Deploy the retail PR demo

Use a separate demo project for this routed deployment with Git, model access and a corporate identity provider. The base installation and sign-in steps are in [QUICKSTART.md](QUICKSTART.md).

### Prerequisites

1. Obtain your evaluation license, registry username, and release-matched values files from Qodo. Copy the customer values template to `openshift-values.yaml` and keep it alongside `onprem-base.yaml` outside the repository.
2. Have the platform team prepare the project’s Routes, storage, SSO client, and model access. Create the identity-provider and model Secrets in the target project. Reference the names of those Secrets in your site configuration.
3. Merge the settings below into `openshift-values.yaml`, alongside your site-specific SSO and model settings. Replace `retail.example.com` with the routed base domain. These settings enable OpenShift Routes and start the bundled PostgreSQL database. Helm creates the bundled database credential.

```yaml
postgres:
  enabled: true
global:
  baseDomain: retail.example.com
  ingress:
    enabled: false
  route:
    enabled: true
  externalDatabase:
    host: qodo-postgres
    adminUser: postgres
    sslMode: disable
    existingSecret: qodo-db-admin
```

Check the namespace’s security constraints and the hostnames required for SSO, the portal, and webhooks when preparing your overrides. [Helm prerequisites and values](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview)

### Installation

Set the following variables in one shell. Replace the example context, project, registry email, and directory. Match the chart version to the base values issued for your evaluation.

```bash
OPENSHIFT_CONTEXT=retail-lab
OPENSHIFT_PROJECT=retail-review
QODO_REGISTRY_USER=you@example.com
QODO_CHART_VERSION=7.32.8
QODO_VALUES_DIR="$HOME/retail-evaluation"
```

1. **Clone the quickstart.** This gives you the deployment guide and architecture diagram.

```bash
git clone https://github.com/rh-ai-quickstart/qodo-code-review-and-governance.git
cd qodo-code-review-and-governance
```

2. **Check the prepared OpenShift project.** Confirm that the selected context points to the intended project and that you can create deployments there.

```bash
oc --context "$OPENSHIFT_CONTEXT" get project "$OPENSHIFT_PROJECT"
oc --context "$OPENSHIFT_CONTEXT" -n "$OPENSHIFT_PROJECT" auth can-i create deployments.apps
```

3. **Install Qodo using Helm.** First complete the [model-access check](#testing-model-access-before-deploying). Then run the following two commands. Enter your evaluation license ID at the registry password prompt. Helm reads the release’s base values first and applies your site settings last.

```bash
helm registry login artifacts-self-hosted.qodo.ai --username "$QODO_REGISTRY_USER"

helm upgrade --install qodo oci://artifacts-self-hosted.qodo.ai/codium-stack/qodo-onprem/qodo-onprem \
  --version "$QODO_CHART_VERSION" \
  --kube-context "$OPENSHIFT_CONTEXT" --namespace "$OPENSHIFT_PROJECT" \
  --values "$QODO_VALUES_DIR/onprem-base.yaml" \
  --values "$QODO_VALUES_DIR/openshift-values.yaml" \
  --timeout 30m
```

#### If your quickstart requires a model

**Option A: Use your own model (MaaS - Model as a Service)**

If you have an existing model endpoint, provide the model name, endpoint, and API key:

Set the gateway’s upstream URL to the provider’s OpenAI-compatible base URL. Map the chat and embedding routes in your evaluation values and configure the review provider. Supply the bundled AI gateway’s baseline credential in the `OPENAI_API_KEY` key of the `qodo-openai` Secret.

**Option B: Use a model served by vLLM on OpenShift AI**

Have the model-serving team deploy the chosen model, enable the required tool-calling support, and supply an embedding endpoint that supports the dimensions required by your chart. Point the same gateway settings at those endpoints. In both configurations the Qodo Helm release consumes an independently provisioned model service. [Qodo AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway)

#### Testing model access (before deploying)

From a shell with the same network access to the model as the project, use the provider’s HTTPS base URL including `/v1`. Export `MODEL_BASE_URL`, `CHAT_MODEL`, and `MODEL_API_KEY` through your evaluation environment. The check sends a small prompt to the selected upstream chat model.

```bash
node --input-type=module <<'JS'
const { MODEL_BASE_URL, MODEL_API_KEY, CHAT_MODEL } = process.env;
if (!MODEL_BASE_URL || !MODEL_API_KEY || !CHAT_MODEL) {
  throw new Error("Set MODEL_BASE_URL, MODEL_API_KEY and CHAT_MODEL");
}
const endpoint = MODEL_BASE_URL.replace(/\/$/, "") + "/chat/completions";
const response = await fetch(endpoint, {
  method: "POST",
  headers: {
    Authorization: "Bearer " + MODEL_API_KEY,
    "Content-Type": "application/json"
  },
  body: JSON.stringify({
    model: CHAT_MODEL,
    messages: [{ role: "user", content: "Reply with OK." }],
    max_tokens: 16
  }),
  redirect: "error",
  signal: AbortSignal.timeout(15000)
});
if (!response.ok) throw new Error("Model endpoint returned HTTP " + response.status);
if (!(await response.json()).choices?.[0]?.message) throw new Error("Missing chat completion");
console.log("Chat completion received");
JS
```

A successful response prints `Chat completion received`. After the install, run the gateway checks for tool calls and embeddings against the aliases used by the review service. [Verify model access and application behavior](https://docs.qodo.ai/on-prem/ai-gateway#5-verify-model-access-and-application-behavior)

### Validating the deployment

Check the platform rollout, setup jobs, and Routes for the evaluation project.

```bash
oc --context "$OPENSHIFT_CONTEXT" -n "$OPENSHIFT_PROJECT" rollout status deployment/qodo-platform --timeout=20m
oc --context "$OPENSHIFT_CONTEXT" -n "$OPENSHIFT_PROJECT" get pods,jobs
oc --context "$OPENSHIFT_CONTEXT" -n "$OPENSHIFT_PROJECT" get routes
```

Wait for the application pods to be Ready and the setup jobs to complete. Open the portal Route configured in your values and sign in through SSO. Connect the demo repository using the instructions for your Git provider. Submit a test change for review (a pull request, merge request, or Gerrit change), check delivery of the review event, and confirm that Qodo posts findings for the expected commit. [Git provider setup](https://docs.qodo.ai/on-prem/git-integration/setup-the-git-integration)

## Repository structure

The licensed Qodo application chart comes from the OCI registry used in the install command. The repository contains the quickstart documentation and the starter chart supplied by Red Hat.

```text
.
├── chart/
│   ├── Chart.yaml                       # Red Hat quickstart starter chart
│   ├── values.yaml                      # Starter chart values
│   └── templates/test-model-access.yaml # Starter chart's Helm test
├── quickstart/
│   ├── openshift/values.yaml            # Quick Start values, OpenShift Routes (project qodo-eval)
│   └── openshift-private/values.yaml    # Quick Start values, private access (project qodo-eval)
├── docs/images/
│   └── qodo-openshift-architecture.svg  # Webhook, inference, and review flow
├── LICENSE
├── QUICKSTART.md                        # OpenShift install, sign-in and Git connection
└── README.md                            # Deployment guide and product video
```

## References

- [Deploy Qodo using Helm](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview)
- [Qodo infrastructure requirements](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements)
- [Configure the Qodo AI gateway](https://docs.qodo.ai/on-prem/ai-gateway)
- [Connect your Git provider](https://docs.qodo.ai/on-prem/git-integration/setup-the-git-integration)
- [Manage review rules](https://docs.qodo.ai/governance/rule-enforcement/generate-and-manage-rules)
- [Red Hat OpenShift AI documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed)

## Tags

- **Title:** Qodo - The AI Code Review and Governance Layer.
- **Description:** See how Qodo on OpenShift catches critical bugs and enforces enterprise dependency policies in a single pull request, before code reaches production.
- **Industry:** Retail
- **Product:** Red Hat OpenShift AI
- **Use case:** Code review
- **Partner:** Qodo
