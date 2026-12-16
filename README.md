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
- [Deploy](#deploy)
  - [Configure Red Hat OpenShift AI Models-as-a-Service](#configure-red-hat-openshift-ai-models-as-a-service)
  - [Prerequisites](#prerequisites)
  - [Optional credentials and model settings](#optional-credentials-and-model-settings)
  - [Installation](#installation)
    - [Sign in](#sign-in)
    - [Connect your Git provider](#connect-your-git-provider)
    - [Test model access](#test-model-access)
    - [Connect a model](#connect-a-model)
    - [Option: private access](#option-private-access)
  - [Validating the deployment](#validating-the-deployment)
  - [Delete](#delete)
- [Repository structure](#repository-structure)
- [References](#references)
- [Tags](#tags)

## Quick Start

Install Qodo 7.32.8 in an OpenShift project with one `values.yaml`, sign in and connect your Git provider from the portal. OpenShift Routes are the default. The private option disables inbound Routes. Every step is in [Deploy](#deploy).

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

The base installation runs Qodo in one OpenShift project with bundled PostgreSQL with pgvector, Redis, RabbitMQ and local Zitadel sign-in. Reviewing pull requests also needs an AI model endpoint and a Git provider, which you connect after the install.

### Minimum hardware requirements

- Linux AMD64 workers with about 6 vCPU and 20 GiB of memory free for the installation's requests.
- A default StorageClass with ReadWriteOnce provisioning and room for five claims, 141 GiB in total: two 50 GiB Git caches, 20 GiB for PostgreSQL, 16 GiB for RabbitMQ and 5 GiB for Redis.
- Qodo itself needs no GPU. A model served on OpenShift AI uses its own compute.

For larger teams, size workers and storage from the [Qodo capacity planning](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#cluster-access-and-capacity) guidance.

### Minimum software requirements

| Component | Version or capability |
| --- | --- |
| Cluster | OpenShift 4.17 or later (Kubernetes 1.30 or later). [OpenShift support statement](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#red-hat-openshift-support) |
| Security | The default `restricted-v2` SCC. Do not grant `anyuid` or set fixed user and group IDs; OpenShift assigns them. |
| Routes | The router's default `*.apps` certificate is issued by a public CA, such as Let's Encrypt. Qodo's pods call its own hostnames through the router, and Git providers deliver webhooks to them. A self-signed router certificate needs one extra step in [Prerequisites](#prerequisites). |
| Network | Workers can pull images from `artif-reg-self-hosted.codium.ai`. Your workstation can reach `artifacts-self-hosted.qodo.ai`. If the project has a default-deny NetworkPolicy, allow traffic between its pods, DNS, the Kubernetes API and the router. |
| Workstation | Helm 3.8 or later, kubectl 1.25 or later and a browser. OpenSSL and Google Chrome or Chromium for the private access option. |
| Qodo license | A Qodo evaluation license: your registry username (Trial email) and license ID. |

The bundled PostgreSQL and Redis are fine for a proof of concept. For full production, we recommend external PostgreSQL and Redis.

Production deployments usually add external PostgreSQL, corporate SSO, monitoring and autoscaling. See [database setup](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview#5-database), [SSO configuration](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview), [network requirements](https://docs.qodo.ai/on-prem/qodo-on-premise/network-and-security-considerations) and [optional infrastructure dependencies](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements).

### Required user permissions

- **Cluster administrator, once.** Creates the project, grants the evaluator the `admin` role in it and, if the router certificate is self-signed, adds its CA to the project.
- **Evaluator.** The `admin` role in the prepared project. Installs Qodo with Helm, signs in and promotes the first administrator.
- **Git provider administrator.** Approves the Qodo integration for the demo repositories. The developer needs permission to push a branch and open a pull request.
- **Model consumer.** Permission to call the selected chat and embedding models from the Qodo project.

## Deploy

To install Qodo with AI reviews enabled, choose a model service below, complete the [prerequisites](#prerequisites) and run `make deploy`. This command tests an existing endpoint and installs Qodo. **It does not enable MaaS or deploy models.** To install Qodo first and connect models later, skip to [Prerequisites](#prerequisites).

> **Tested with:** Qodo 7.32.8 on Red Hat OpenShift 4.22 (Kubernetes 1.35) and Helm 4.2, installed by a user with only the `admin` role in the project. Both the Routes default and the private access option were installed, signed in to and upgraded in place.

### Configure Red Hat OpenShift AI Models-as-a-Service

**Option A — Red Hat Demo Platform MaaS.** If you have workshop access, use the API key and model IDs provided by your lab. Press Enter at the model URL prompt to accept `https://maas-rhdp.apps.maas.redhatworkshops.io/v1`. You can skip local MaaS setup because Qodo sends inference requests to the shared demo service. Use only repositories approved for that service.

**Option B — Your organization's OpenShift AI MaaS.** A single MaaS service can serve multiple projects. Creating a new Qodo namespace does not require a separate MaaS installation.

1. **Cluster administrator.** From the cloned repository, check local MaaS on OpenShift AI 3.5 with `kubectl` or `oc` pointed at the target cluster. Skip this check for the shared demo service.

   ```bash
   make check-maas
   ```

   This read-only check exits successfully only when OpenShift AI reports `Managed` and `ModelsAsAServiceReady=True`. If the state is `Removed` or unset, follow the [OpenShift AI 3.5 MaaS guide](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5/pdf/govern_llm_access_with_models-as-a-service/Red_Hat_OpenShift_AI_Self-Managed-3.5-Govern_LLM_access_with_Models-as-a-Service-en-US.pdf) to configure prerequisites and enable MaaS. Ensure that a chat model with tool calling and an embedding model are published, then grant the evaluator access to both through a subscription and authorization policies.
2. **Evaluator.** In the OpenShift AI dashboard, open **Gen AI studio → AI asset endpoints** to find the model IDs and endpoint URLs. Under **Gen AI studio → API keys**, create a key for Qodo using the subscription that covers both models.
3. Replace the demo URL in [`.env`](#optional-credentials-and-model-settings) or enter your MaaS URL at the prompt. The Quickstart requires one HTTPS base URL ending in `/v1` and one key for both models. For separate endpoints, see [Qodo AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway).

For either option, confirm the chat context window and embedding dimensions [before the first install](#test-model-access). Choose [private access](#option-private-access) to disable inbound Routes. This setting does not change where Qodo sends inference requests.

### Prerequisites

Use Git, GNU Make 3.82 or later, Bash and the tools listed in [Requirements](#requirements). macOS includes GNU Make 3.81, which runs each line of a multi-line target separately and breaks `make install`; run `brew install make` and use `gmake` wherever this guide says `make`. Have your Qodo Trial email and license ID ready. Clone the repository and run the following commands from its root with kubectl set to the intended cluster.

```bash
git clone https://github.com/rh-ai-quickstart/qodo-code-review-and-governance.git
cd qodo-code-review-and-governance
```

If the dedicated `qodo-eval` project and your `admin` role are already set up, skip to [Installation](#installation). Otherwise, the cluster administrator runs `make prepare EVALUATOR=your-openshift-user` once and checks that one StorageClass is marked as default. For Routes with a self-signed router certificate, append `SELF_SIGNED=true` to that command. Private access creates its own `custom-ca-cert` Secret.

### Optional credentials and model settings

By default, `make deploy` prompts for model settings and Qodo credentials. To skip some or all prompts, copy the example once and edit `.env` in the repository root. The file contains plaintext credentials and Git ignores it.

```bash
(umask 077 && cp -n .env.example .env)
```

Use one literal `NAME=value` per line without quotes or inline comments. Exported variables take precedence over the file. Blank or missing settings prompt when needed.

- `make test-model` uses `MODEL_BASE_URL`, `CHAT_MODEL`, `EMBEDDING_MODEL`, `CHAT_CONTEXT_TOKENS` and `EMBEDDING_DIMENSIONS`. Set dimensions to `auto` for models that accept the dimensions parameter, or enter a fixed size such as `768`.
- Check the endpoint before running the test. It uses the existing `qodo-openai` Secret even if you change the URL. It uses `MAAS_API_KEY` only to create a missing Secret.
- `make install` uses `QODO_EMAIL` and passes `QODO_LICENSE_ID` to Helm through standard input. For a deployment with both steps, run `make deploy`.

### Installation

For OpenShift Routes, run the following commands as the evaluator. For an internal installation, use [private access](#option-private-access) instead.

```bash
make install
make verify
```

If prompted, enter your Trial email and use your license ID as the password. This Helm registry login replaces any existing login to `artifacts-self-hosted.qodo.ai` on your workstation. Make fills in the apps domain in a copy of the [install values](deploy/helm/profiles/openshift/values.yaml) under `~/qodo-eval`, installs Qodo and pauses hourly repository sync until you connect a model.

To install Qodo with its model in one step, run `make deploy` instead of `make install`. It runs [`make test-model`](#test-model-access) and then installs Qodo with the model connected.

#### Sign in

Run `make sign-in` in a private terminal to display the initial password, portal URL and username. Open the portal and sign in as `zitadel-admin@zitadel.qodo-auth-qodo-eval.<apps domain>`, or `zitadel-admin@zitadel.qodo-auth.qodo-eval.svc.cluster.local` with private access. Complete any enrollment prompts, then set a new password when Zitadel asks.

Qodo makes no one an administrator automatically. After this first sign-in, run `make promote-admin`.

Reload the portal. If **Account management** does not appear, sign out and sign in again.

#### Connect your Git provider

In the portal, open **Integrations**, choose your Git provider and select **Add installation**. The wizard connects Qodo to your organization. For GitHub it creates a private GitHub App and you choose the repositories it can access. The provider delivers webhooks to `https://qodo-webhooks-qodo-eval.<apps domain>`. [Git provider setup](https://docs.qodo.ai/on-prem/git-integration/setup-the-git-integration)

Qodo reviews pull requests once a model endpoint is configured.

#### Test model access

Run `make test-model` from the repository root after the project is prepared. You can do this before installing Qodo. Enter the OpenAI-compatible HTTPS base URL ending in `/v1`, or press Enter to use Red Hat's demo MaaS (`https://maas-rhdp.apps.maas.redhatworkshops.io/v1`), then the chat and embedding model names, and the chat model’s context window in tokens. At the embedding dimensions prompt, press Enter if the embedding model accepts the `dimensions` parameter; otherwise enter the fixed number of values it returns, such as `768`. The check uses the existing `qodo-openai` Secret or prompts for the API key to create it. If the endpoint needs no key, enter any value. If the project has a `custom-ca-cert` Secret, the check also trusts its certificates.

A working endpoint prints `Chat model: tool call OK` and `Embedding model: 2000 values OK` and `1024 values OK`, or the fixed size you entered. Qodo sizes its database at the first install, so run the check before `make install` if you entered a fixed size: the install then includes the model values. After you connect the model, you can also run Qodo's own gateway checks. [Verify model access and application behavior](https://docs.qodo.ai/on-prem/ai-gateway#5-verify-model-access-and-application-behavior)

#### Connect a model

**Option A: Use your own model (MaaS - Model as a Service).** Use the base URL, model names and API key your provider gives you.

**Option B: Use a model served by vLLM on OpenShift AI.** Have the model-serving team deploy a chat model with tool calling enabled and an embedding model, and give you one OpenAI-compatible base URL for both.

If you ran the check before installing, `make install` already connected the model. Otherwise, after the test passes, run `make connect-model`. It upgrades Qodo with the [model values](deploy/helm/profiles/model/values.yaml) configured by the check, waits for the review workers and resumes sync. For models on separate endpoints, see [Qodo AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway).

#### Option: private access

The [private profile](deploy/helm/profiles/openshift-private/values.yaml) creates no Routes. Git providers cannot deliver webhooks to a private installation, so use Routes to review pull requests.

```bash
make install PROFILE=openshift-private
make private-access
```

The second command displays the sign-in details and opens Chrome through a localhost tunnel. Set `CHROME` to your browser executable if it differs from `google-chrome`; on macOS, run `make private-access CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"`. After signing in, run `make promote-admin` in a second terminal. Close the separate browser to stop the tunnel.

### Validating the deployment

1. Run `make verify`. Check that all pods are Ready, all jobs are Complete, all claims are Bound and, for the Routes default, that the Routes exist.
2. Open the portal and sign in as described in [Sign in](#sign-in). **Account management** appears after you promote the first administrator.
3. With a Git provider and a model connected, open a test pull request in a connected repository. Qodo posts its review on the pull request, and the findings also appear in the portal.

### Delete

1. Run `make uninstall`, or `make undeploy`, to remove the Helm release and registry login. Persistent volume claims and their data remain.
2. To delete the dedicated project, including claims and Secrets, the cluster administrator checks the current context and runs `make teardown CONFIRM=delete-qodo-eval`. This selects only `qodo-eval` labeled `quickstart=qodo-eval` by `make prepare`.
3. Remove the Git integration you added and the generated values and browser profile under `~/qodo-eval`.

## Repository structure

The licensed Qodo application chart comes from the OCI registry used in the install command. The repository contains the quickstart documentation, the values files and the starter chart supplied by Red Hat.

```text
.
├── deploy/helm/
│   ├── Chart.yaml                         # Red Hat quickstart starter chart
│   ├── values.yaml                        # Starter chart values
│   ├── templates/test-model-access.yaml   # Starter chart's Helm test
│   └── profiles/
│       ├── openshift/values.yaml          # Install values, OpenShift Routes (project qodo-eval)
│       ├── openshift-private/values.yaml  # Install values, private access (project qodo-eval)
│       └── model/values.yaml              # Model values, one OpenAI-compatible endpoint
├── docs/images/
│   └── qodo-openshift-architecture.svg    # Webhook, inference, and review flow
├── LICENSE                                # Apache-2.0, covers this repository's content
├── Makefile                               # Prepare, install, verify, sign-in and delete targets
└── README.md                              # Requirements, deployment steps and product video
```

This repository's documentation, values files and starter chart are licensed under the Apache License 2.0. Qodo itself is proprietary software, installed from the Qodo registry under your Qodo license terms.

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
