# Unlock elite code quality and governance with Qodo

Catch critical bugs and enforce enterprise dependency policies in a single pull request, before code reaches production.

## Table of Contents

- [Detailed description](#detailed-description)
  - [See it in action](#see-it-in-action)
  - [Architecture diagrams](#architecture-diagrams)
- [Requirements](#requirements)
  - [Minimum hardware requirements](#minimum-hardware-requirements)
  - [Minimum software requirements](#minimum-software-requirements)
  - [Required user permissions](#required-user-permissions)
- [Deploy](#deploy)
  - [Prepare your environment](#1-prepare-your-environment)
  - [Choose your model service](#2-choose-your-model-service)
  - [Configure credentials (optional)](#3-configure-credentials-optional)
  - [Deploy Qodo](#4-deploy-qodo)
  - [Sign in and connect Git](#sign-in)
  - [Verify deployment](#validating-the-deployment)
  - [Advanced deployment options](#advanced-deployment-options)
  - [Delete](#delete)
- [Repository structure](#repository-structure)
- [References](#references)
- [Technical details](#technical-details)
- [Tags](#tags)

## Detailed description

A developer opens one pull request that does two unrelated things: it adds stock reservations and it brings in a new third-party dependency. Each one carries a different risk to the business. The reservation logic subtracts reserved units from available stock. That works when there's plenty of inventory. When orders outnumber units on hand, nothing stops the count from going below zero, so the retailer could sell products it doesn't have. That means cancelled orders, unhappy customers, and fulfillment problems. The dependency raises a separate compliance problem. Its package is downloaded directly from the public npm registry, but the retailer's policy says all packages must come through its internal registry, which is how it vets and controls third-party code. Reviewers have to catch both a logic flaw that only appears under heavy demand and a supply-chain policy violation, and both are hidden in the same change.

Give Qodo&reg; the registry policy once. On the pull request, the checkout developer can inspect the stock calculation alongside the policy finding, reproduce the oversell locally, and push one fix. The reviewer can then trace what changed between commits in the Qodo portal. For a retailer with several teams, that shared rule carries an engineering decision into each team’s review. [How a Fortune 100 retailer uses Qodo](https://www.qodo.ai/blog/case-study-fortune-100-company-improves-code-quality-with-qodo/)

This quickstart demonstrates how Qodo on Red Hat OpenShift&reg; brings AI-powered code review and governance into enterprise development workflows. It helps engineering teams improve code quality, enforce organizational standards, and maintain consistency across human-written and AI-generated code. Using a real-world retail scenario, you'll learn how to detect critical defects and prevent policy violations before code reaches production. [Explore Qodo’s code review and governance platform](https://www.qodo.ai/)

### See it in action

[Watch Qodo’s 3.0 product overview on YouTube](https://www.youtube.com/watch?v=ulEZK4SIDRs) for a look at how teams apply their engineering standards to AI-generated code.

### Architecture diagrams

![The Git provider sends a review webhook to Qodo on OpenShift. Qodo calls the OpenShift AI model endpoint and publishes findings to the pull request and its portal.](docs/images/qodo-openshift-architecture.svg)

The Git provider delivers the review event to the webhook Route. Qodo loads the diff and the team’s active rule, sends the review request through its AI gateway, and records the findings. The developer sees them on the PR and in the portal.

## Requirements

The base installation runs Qodo in one OpenShift project with bundled PostgreSQL with pgvector, Redis, RabbitMQ and local Zitadel sign-in. Reviewing pull requests also needs an AI model endpoint and a Git provider, which you connect after the install.

### Minimum hardware requirements

| Node Type     | Qty | vCPU | Memory (GB) | Storage (GB)  |
|---------------|-----|------|-------------|----------------
| Control Plane | 3   | 8    | 16          | 128           |
| Worker        | 2   | 8    | 32          | 256           |

**NOTE**: A GPU is not required for this quickstart unless the model used is hosted locally on OpenShift AI and requires a GPU. 

For larger teams, size workers and storage from the [Qodo capacity planning](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements#cluster-access-and-capacity) guidance.

### Minimum software requirements

| Component | Version or capability |
| --- | --- |
| Cluster | OpenShift 4.22 or later (Kubernetes 1.35 or later). |
| Helm | 3.8 or later |
| kubectl | 1.25 |
| Qodo    | 7.32.8 |
| Qodo license | A Qodo evaluation license: your registry username (Trial email) and license ID. |
| PostgreSQL    | XXX |
| Redis    | XXX |
| Model | model URL and API key |

The bundled PostgreSQL and Redis are fine for a proof of concept. For full production, we recommend external PostgreSQL and Redis.

Production deployments usually add external PostgreSQL, corporate SSO, monitoring and autoscaling. See [database setup](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview#5-database), [SSO configuration](https://docs.qodo.ai/on-prem/qodo-on-prem-helm-chart-overview), [network requirements](https://docs.qodo.ai/on-prem/qodo-on-premise/network-and-security-considerations) and [optional infrastructure dependencies](https://docs.qodo.ai/on-prem/qodo-on-premise/infrastructure-requirements).

### Required user permissions

- **Cluster administrator, once.** Creates the project, grants the evaluator the `admin` role in it and, if the router certificate is self-signed, adds its CA to the project.
- **Evaluator.** The `admin` role in the prepared project. Installs Qodo with Helm, signs in and promotes the first administrator.
- **Git provider administrator.** Approves the Qodo integration for the demo repositories. The developer needs permission to push a branch and open a pull request.
- **Model consumer.** Permission to call the selected chat and embedding models from the Qodo project.

## Deploy
Install Qodo in an OpenShift project with one `values.yaml`, sign in and connect your Git provider from the portal. OpenShift Routes are the default. The private option disables inbound Routes. Every step is in [Deploy](#deploy).

Run the commands from the repository root with `kubectl` set to the target cluster. Have your Qodo Trial email and license ID ready.

### 1. Prepare your environment

Check the [requirements](#requirements), then clone the repository.

```bash
git clone https://github.com/rh-ai-quickstart/qodo-code-review-and-governance.git
cd qodo-code-review-and-governance
```

If you already have the `admin` role in the `qodo-eval` project, continue to step 2. Otherwise, ask the cluster administrator to confirm there is one default StorageClass and run this command once, replacing `your-openshift-user` with your username.

```bash
make prepare EVALUATOR=your-openshift-user
```

<details>
<summary><strong>Certificates, macOS and tested versions</strong></summary>

For Routes with a self-signed router certificate, append `SELF_SIGNED=true` to that command. Private access creates its own `custom-ca-cert` Secret.

Use Git, GNU Make 3.82 or later, Bash and the tools listed in [Requirements](#requirements). If macOS uses GNU Make 3.81, run `brew install make` and use `gmake` wherever this guide says `make`.

> **Tested with:** Qodo 7.32.8 on Red Hat OpenShift 4.22 (Kubernetes 1.35) and Helm 4.2, installed by a user with only the `admin` role in the project. Both the Routes default and the private access option were installed, signed in to and upgraded in place.

</details>

### 2. Choose your model service

**Option A — Red Hat Demo Platform MaaS.** For workshops, use your lab’s API key and model IDs. Accept the default URL in step 4. Qodo sends inference requests to the shared demo service, so use only approved repositories. Skip the local MaaS check.

**Option B — Your organization’s Red Hat OpenShift AI Models-as-a-Service (MaaS).** A shared service can support multiple projects. Ask your cluster administrator to check local MaaS using `kubectl` or `oc` from the repository root. Enter your organization’s endpoint in step 4 or set `MODEL_BASE_URL` in step 3.

```bash
make check-maas
```

<details>
<summary><strong>Check readiness, enable MaaS and obtain an API key</strong></summary>

On OpenShift AI 3.5, this read-only check exits successfully only when OpenShift AI reports `Managed` and `ModelsAsAServiceReady=True`. If the state is `Removed` or unset, follow the [OpenShift AI 3.5 MaaS guide](https://docs.redhat.com/en/documentation/red_hat_openshift_ai_self-managed/3.5/pdf/govern_llm_access_with_models-as-a-service/Red_Hat_OpenShift_AI_Self-Managed-3.5-Govern_LLM_access_with_Models-as-a-Service-en-US.pdf) to configure prerequisites and enable MaaS. Ensure that a chat model with tool calling and an embedding model are published, then grant the evaluator access to both through a subscription and authorization policies.

In the OpenShift AI dashboard, open **Gen AI studio → AI asset endpoints** to find the model IDs and endpoint URLs. Under **Gen AI studio → API keys**, create a key for Qodo using the subscription that covers both models.

Replace the demo URL in [`.env`](#3-configure-credentials-optional) or enter your MaaS URL at the prompt. The Quickstart requires one HTTPS base URL ending in `/v1` and one key for both models. For separate endpoints, see [Qodo AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway).

</details>

For either option, have one HTTPS base URL ending in `/v1`, one API key for both models, the chat model’s context window and the embedding dimensions ready. Qodo sizes its database at first install. See [Test model access](#test-model-access) for fixed-size embeddings.

### 3. Configure credentials (optional)

By default, `make deploy` prompts for model settings and Qodo credentials. To skip some or all prompts, copy the example once and edit `.env` in the repository root. The file contains plaintext credentials and Git ignores it.

```bash
(umask 077 && cp -n .env.example .env)
```

<details>
<summary><strong>Model settings and credential variables</strong></summary>

Use one literal `NAME=value` per line without quotes or inline comments. Exported variables take precedence over the file. Blank or missing settings prompt when needed.

- `make test-model` uses `MODEL_BASE_URL`, `CHAT_MODEL`, `EMBEDDING_MODEL`, `CHAT_CONTEXT_TOKENS` and `EMBEDDING_DIMENSIONS`. Set dimensions to `auto` for models that accept the dimensions parameter, or enter a fixed size such as `768`.
- `make install` uses `QODO_EMAIL` and passes `QODO_LICENSE_ID` to Helm through standard input. For a deployment with both steps, run `make deploy`.

</details>

### 4. Deploy Qodo

Run this command to test both models and install Qodo with OpenShift Routes. It uses an existing endpoint and does not enable MaaS or deploy models.

> Check the endpoint before running the test. It uses the existing `qodo-openai` Secret even if you change the URL. It uses `MODEL_API_KEY` only to create a missing Secret. To replace the key, run `make test-model RESET_KEY=1`.

```bash
make deploy
```

If prompted, enter your Trial email and use your license ID as the password. This Helm registry login replaces any existing login to `artifacts-self-hosted.qodo.ai` on your workstation.

For a staged installation or private access, see [Advanced deployment options](#advanced-deployment-options).

<a name="sign-in"></a>

<details>
<summary><strong>5. Sign in and connect Git</strong></summary>

Run the following in a private terminal to display the initial password, portal URL and username.

```bash
make sign-in
```

Open the portal with the displayed credentials. Complete enrollment and set a new password when prompted. After the first sign-in, promote the administrator.

```bash
make promote-admin
```

Reload the portal. If **Account management** does not appear, sign out and sign in again.

In the portal, open **Integrations**, choose your Git provider and select **Add installation**. The wizard connects Qodo to your organization. For GitHub it creates a private GitHub App and you choose the repositories it can access. The provider delivers webhooks to `https://qodo-webhooks-qodo-eval.<apps domain>`. [Git provider setup](https://docs.qodo.ai/on-prem/git-integration/setup-the-git-integration)

</details>

<a name="validating-the-deployment"></a>

<details>
<summary><strong>6. Verify deployment</strong></summary>

```bash
make verify
```

Check that all pods are **Ready**, jobs are **Complete** and persistent volume claims are **Bound**. For the default installation, confirm the Routes exist.

Open a test pull request in a connected repository. Confirm that Qodo posts a review on the pull request and shows the findings in the portal.

</details>

### Advanced deployment options

<a name="test-model-access"></a>

<details>
<summary><strong>Test model access</strong></summary>

Run `make test-model` from the repository root after the project is prepared. You can do this before installing Qodo. Enter the OpenAI-compatible HTTPS base URL ending in `/v1`, or press Enter to use Red Hat's demo MaaS (`https://maas-rhdp.apps.maas.redhatworkshops.io/v1`), then the chat and embedding model names, and the chat model’s context window in tokens. At the embedding dimensions prompt, press Enter if the embedding model accepts the `dimensions` parameter; otherwise enter the fixed number of values it returns, such as `768`. The check uses the existing `qodo-openai` Secret or prompts for the API key to create it. If the endpoint needs no key, enter any value. If the project has a `custom-ca-cert` Secret, the check also trusts its certificates.

A working endpoint prints `Chat model: tool call OK` and `Embedding model: 2000 values OK` and `1024 values OK`, or the fixed size you entered. Qodo sizes its database at the first install, so run the check before `make install` if you entered a fixed size: the install then includes the model values. After you connect the model, you can also run Qodo's own gateway checks. [Verify model access and application behavior](https://docs.qodo.ai/on-prem/ai-gateway#5-verify-model-access-and-application-behavior)

</details>

<details>
<summary><strong>Install Qodo separately</strong></summary>

To install without testing models first, run the following command.

```bash
make install
```

Make fills in the apps domain in a copy of the [install values](deploy/helm/profiles/openshift/values.yaml) under `~/qodo-eval`, installs Qodo and pauses hourly repository sync until you connect a model. If `~/qodo-eval/model-values.yaml` already exists, the install uses those settings and enables sync.

</details>

<details>
<summary><strong>Connect a model after installation</strong></summary>

If you ran `make test-model` before installation, `make install` already connected the model. Otherwise, use your MaaS endpoint or ask the OpenShift AI team for a vLLM endpoint that supports tool calling and embeddings.

```bash
make test-model
make connect-model
```

The second command upgrades Qodo with the [model values](deploy/helm/profiles/model/values.yaml) configured by the check, waits for the review workers and resumes sync. For models on separate endpoints, see [Qodo AI gateway configuration](https://docs.qodo.ai/on-prem/ai-gateway).

</details>

<details>
<summary><strong>Private access</strong></summary>

The [private profile](deploy/helm/profiles/openshift-private/values.yaml) creates no Routes. It does not change where Qodo sends inference requests. Git providers cannot deliver webhooks to a private installation, so use Routes to review pull requests.

```bash
make install PROFILE=openshift-private
make private-access
```

The second command displays the sign-in details and opens Chrome through a localhost tunnel. Set `CHROME` to your browser executable if it differs from `google-chrome`; on macOS, run `make private-access CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"`. After signing in, run `make promote-admin` in a second terminal. Close the separate browser to stop the tunnel.

</details>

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

## Technical details

| Component | Comments |
| --- | --- |
| Security | The default `restricted-v2` SCC. Do not grant `anyuid` or set fixed user and group IDs; OpenShift assigns them. |
| Routes | The router's default `*.apps` certificate is issued by a public CA, such as Let's Encrypt. Qodo's pods call its own hostnames through the router, and Git providers deliver webhooks to them. A self-signed router certificate needs one extra step in [Prepare your environment](#1-prepare-your-environment). |
| Network | Workers can pull images from `artif-reg-self-hosted.codium.ai`. Your workstation can reach `artifacts-self-hosted.qodo.ai`. If the project has a default-deny NetworkPolicy, allow traffic between its pods, DNS, the Kubernetes API and the router. |

## Tags

- **Industry:** Retail
- **Product:** Red Hat OpenShift AI
- **Use case:** Code review
- **Partner:** Qodo
