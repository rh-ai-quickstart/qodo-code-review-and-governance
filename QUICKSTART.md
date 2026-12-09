# Quick Start: Qodo on OpenShift

Install Qodo 7.32.8 with standard images in an OpenShift project, publish it through OpenShift Routes and sign in from your browser. The base installation runs bundled PostgreSQL with pgvector, Redis, RabbitMQ and local Zitadel sign-in. You can add AI models, Git, webhooks and corporate SSO later. If nothing may be exposed outside the cluster, use [private access](#option-private-access) instead.

You need:

- your Qodo Trial email and license ID
- the `values.yaml` for your project. [`quickstart/openshift/values.yaml`](quickstart/openshift/values.yaml) is ready for a project named `qodo-eval`. It contains no credentials.
- Helm 3.8 or later, kubectl and a browser
- the `admin` role in a prepared project

## Prepare the project (cluster administrator, once)

A prepared project is an empty, dedicated OpenShift project that meets these requirements:

| Requirement | Detail |
| --- | --- |
| Cluster | OpenShift 4.17 or later (Kubernetes 1.30 or later) with Linux AMD64 workers |
| Security | The default `restricted-v2` SCC. Do not grant `anyuid` or set fixed user and group IDs; OpenShift assigns them. |
| Storage | A default StorageClass with ReadWriteOnce provisioning and room for five claims, 141 GiB in total: two 50 GiB Git caches, 20 GiB for PostgreSQL, 16 GiB for RabbitMQ and 5 GiB for Redis |
| Capacity | About 6 vCPU and 20 GiB of memory in requests |
| Routes | The router's default `*.apps` certificate is issued by a public CA, such as Let's Encrypt. Qodo's pods call its own hostnames through the router, and Git providers deliver webhooks to them. |
| Network | Workers can pull images from `artif-reg-self-hosted.codium.ai`. Your workstation can reach `artifacts-self-hosted.qodo.ai`. If the project has a default-deny NetworkPolicy, allow traffic between its pods, DNS, the Kubernetes API and the router. |

```bash
NS=qodo-eval
EVALUATOR='evaluator-openshift-user'
kubectl create namespace "$NS"
kubectl create rolebinding qodo-evaluator --clusterrole=admin --user="$EVALUATOR" -n "$NS"
kubectl get storageclass   # one class must show (default)
```

If the router uses OpenShift's self-signed default certificate, also give Qodo's pods its CA:

```bash
kubectl get configmap default-ingress-cert -n openshift-config-managed \
  -o jsonpath='{.data.ca-bundle\.crt}' > router-ca.pem
kubectl create secret generic custom-ca-cert -n "$NS" --from-file=router-ca.pem
```

## Install

Save `values.yaml` in a new directory, for example `~/qodo-eval/values.yaml`. Run every command from that directory.

```bash
cd ~/qodo-eval
CTX="$(kubectl config current-context)"
NS=qodo-eval
TRIAL_EMAIL='your-trial-email'
```

Write your cluster's apps domain into `values.yaml`. It is the part of the console address after `console-openshift-console.`:

```bash
APPS_DOMAIN="$(kubectl --context "$CTX" get configmap console-public -n openshift-config-managed \
  -o jsonpath='{.data.consoleURL}' | sed 's#^https://console-openshift-console\.##')"
echo "${APPS_DOMAIN:?could not read the apps domain}"
sed -i.orig "s/CLUSTER_APPS_DOMAIN/$APPS_DOMAIN/g" values.yaml
```

```bash
helm registry login artifacts-self-hosted.qodo.ai --username "$TRIAL_EMAIL"

helm upgrade --install qodo \
  oci://artifacts-self-hosted.qodo.ai/codium-stack/qodo-onprem/qodo-onprem \
  --version 7.32.8 --kube-context "$CTX" --namespace "$NS" \
  -f ./values.yaml --timeout 15m
```

At the `Password:` prompt, enter your Trial license ID.

The hourly repository sync job always calls the AI gateway, which stays off in this installation. Pause the job until you connect AI:

```bash
kubectl --context "$CTX" -n "$NS" patch cronjob qodo-sync-installations -p '{"spec":{"suspend":true}}'
```

Wait until all pods are Ready, all jobs are Complete and all claims are Bound. The first installation takes several minutes.

```bash
kubectl --context "$CTX" -n "$NS" get pods,jobs,pvc,routes
```

## Sign in

Display the first administrator password, then open the portal at `https://qodo-app-qodo-eval.<apps domain>`:

```bash
kubectl --context "$CTX" -n "$NS" get secret qodo-zitadel-secrets \
  -o jsonpath='{.data.ZITADEL_INITIAL_ADMIN_PASSWORD}' | base64 -d; echo
echo "https://qodo-app-qodo-eval.$APPS_DOMAIN"
```

Sign in as `zitadel-admin@zitadel.qodo-auth-qodo-eval.<apps domain>` with the password. Complete any enrollment prompts, then set a new password when Zitadel asks.

Qodo makes no one an administrator automatically. After this first sign-in, promote the account:

```bash
kubectl --context "$CTX" -n "$NS" exec deploy/qodo-platform -- \
  python -m modules.auth.scripts.promote_admin_cli \
  --email admin@qodo-eval.internal --workspace-id onprem-workspace --yes
```

Reload the portal. If **Account management** does not appear, sign out and sign in again.

## Connect your Git provider

In the portal, open **Integrations**, choose your Git provider and select **Add installation**. The wizard connects Qodo to your organization. For GitHub it creates a private GitHub App and you choose the repositories it can access. The provider delivers webhooks to `https://qodo-webhooks-qodo-eval.<apps domain>`.

Qodo reviews pull requests once a model endpoint is configured. After you connect AI, resume the sync job:

```bash
kubectl --context "$CTX" -n "$NS" patch cronjob qodo-sync-installations -p '{"spec":{"suspend":false}}'
```

To configure a model or corporate SSO, see [Deploy the retail PR demo](README.md#deploy-the-retail-pr-demo).

## Option: private access

Use [`quickstart/openshift-private/values.yaml`](quickstart/openshift-private/values.yaml) to keep everything inside the cluster. It creates no Route, needs no DNS record or certificate, and serves Qodo through an HTTPS gateway inside the project with a certificate the installation generates. You reach it through a localhost tunnel. Git providers cannot deliver webhooks to a private installation, so use Routes to review pull requests.

Install with the same commands, without the apps-domain step, and pause the sync job. You also need OpenSSL and Google Chrome or Chromium. Start the tunnel, which listens on 127.0.0.1 only, then display the first administrator password:

```bash
kubectl --context "$CTX" -n "$NS" port-forward --address 127.0.0.1 \
  service/qodo-private-gateway 8443:443 >/dev/null &
kubectl --context "$CTX" -n "$NS" get secret qodo-zitadel-secrets \
  -o jsonpath='{.data.ZITADEL_INITIAL_ADMIN_PASSWORD}' | base64 -d; echo
```

Open Chrome with a separate profile. It sends the project hostnames to the tunnel and accepts only this installation's certificate:

```bash
kubectl --context "$CTX" -n "$NS" get secret qodo-private-tls \
  -o jsonpath='{.data.tls\.crt}' | base64 -d > qodo-private.crt
SPKI="$(openssl x509 -in qodo-private.crt -pubkey -noout |
  openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | base64)"
CHROME='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'   # Linux: google-chrome
"$CHROME" --user-data-dir="$PWD/chrome-profile" \
  --host-resolver-rules="MAP *.$NS.svc.cluster.local 127.0.0.1:8443" \
  --ignore-certificate-errors-spki-list="$SPKI" \
  "https://qodo-app.$NS.svc.cluster.local"
```

Sign in as `zitadel-admin@zitadel.qodo-auth.qodo-eval.svc.cluster.local`, set a new password and promote the account as shown in [Sign in](#sign-in). When you finish, close Chrome and stop the tunnel with `kill %1`.

> **Tested with:** Qodo 7.32.8 on Red Hat OpenShift 4.22 (Kubernetes 1.35) and Helm 4.2, installed by a user with only the `admin` role in the project. Both the Routes default and the private access option were installed, signed in to and upgraded in place.
