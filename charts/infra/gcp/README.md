# keda-gcp-infra

Config Connector IAM resources for KEDA on GKE

This optional chart provisions an IAM service account and read access for KEDA
on GKE using Config Connector. The main KEDA chart deploys the operator. The
examples below install the infrastructure chart from source.

## Prerequisites

- Install and start [Config Connector](https://docs.cloud.google.com/config-connector/docs/overview)
  first. Its controller must watch the infrastructure release namespace and
  have permission to manage the Google service account, custom roles, and IAM
  bindings shown here.
- Enable [Workload Identity Federation for GKE](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/workload-identity)
  on the cluster and on any Standard node pools where KEDA runs. Enable the
  Cloud Monitoring and IAM APIs in the target project and the IAM Service
  Account Credentials API for Workload Identity Federation.
- Choose an unused Google service account ID. For optional Pub/Sub API reads,
  use existing subscriptions in the target project with the Pub/Sub API enabled.

## Access granted

| Access | Scope |
| --- | --- |
| `roles/iam.workloadIdentityUser` | The chart's Google service account, granted to the exact KEDA operator Kubernetes service account in the specified GKE pool |
| `monitoring.timeSeries.list` | The Cloud Monitoring metrics scope of `projectId` |
| `pubsub.subscriptions.get` | Only the existing subscriptions named in `subscriptions`, when provided |

KEDA reads Pub/Sub backlog metrics through Cloud Monitoring. Both the
deprecated GCP Pub/Sub and Stackdriver scalers and the Prometheus scaler
querying Google Cloud Managed Service for Prometheus use Monitoring for these
metrics. Leave `subscriptions` empty unless you also need subscription
configuration reads through the Pub/Sub API. The subscription grant never
allows listing subscriptions project-wide, pulling messages, or acknowledging
them. The workload that consumes messages needs its own identity.

Cloud Monitoring authorizes queries at the metrics-scope project. That grant
can read all time series visible in the scope, including time series from other
projects monitored by it. A scaler's query filter selects a subscription for
scaling. Use a dedicated metrics scope when you need to restrict which
projects the identity can read.

## Install

Create `infra-values.yaml` with the metrics project, GKE cluster project, and
the new Google service account ID. The operator namespace and service account
must match the main chart.

```yaml
projectId: example-metrics-project
googleServiceAccount:
  id: keda-metrics-reader
workloadIdentity:
  projectId: example-gke-project
  namespace: keda
  serviceAccountName: keda-operator
```

Optional subscription metadata access can be added with
`subscriptions: [orders-worker]`.

```sh
helm upgrade --install keda-gcp-infra ./charts/infra/gcp \
  --namespace config-connector-resources --values infra-values.yaml
kubectl wait --for=condition=Ready --timeout=10m \
  iamserviceaccounts.iam.cnrm.cloud.google.com,iamcustomroles.iam.cnrm.cloud.google.com,iampolicymembers.iam.cnrm.cloud.google.com \
  --selector app.kubernetes.io/name=keda-gcp-infra,app.kubernetes.io/instance=keda-gcp-infra \
  --namespace config-connector-resources
```

In the main KEDA chart, use the values printed in the infrastructure release
notes. On GKE Standard, use:

```yaml
serviceAccount:
  operator:
    name: keda-operator
podIdentity:
  gcp:
    enabled: true
    gcpIAMServiceAccount: keda-metrics-reader@example-metrics-project.iam.gserviceaccount.com
```

Install the main chart in `keda`. On Autopilot, leave `podIdentity.gcp.enabled`
at its default of `false` to omit the Standard-only node selector. Set
`serviceAccount.operator.annotations.iam.gke.io/gcp-service-account` to the
Google service account email through the YAML annotations map. If you manage
the operator's Kubernetes service account yourself, add the annotation to
that account directly.

Create a `TriggerAuthentication` in the namespace of the workload being scaled,
set `spec.podIdentity.provider: gcp`, and reference it from the trigger's
`authenticationRef.name`. These resources belong with the workload or in the
main chart's `extraObjects`. Use the target project in your scaler configuration:

- For [Prometheus](https://keda.sh/docs/2.21/scalers/prometheus/#google-managed-service-for-prometheus),
  use `https://monitoring.googleapis.com/v1/projects/example-metrics-project/location/global/prometheus`
  and a PromQL query that selects the desired time series.
- For [GCP Pub/Sub](https://keda.sh/docs/2.21/scalers/gcp-pub-sub/), use a full
  subscription name such as `projects/example-metrics-project/subscriptions/orders-worker`.
- For [Stackdriver](https://keda.sh/docs/2.21/scalers/gcp-stackdriver/), set
  `projectId` to `example-metrics-project`.

## Uninstall

Stop the affected scalers or migrate their identity. With Config Connector
still running, delete the release's IAM bindings and wait for deletion before
uninstalling. This lets the controller remove the bindings while the Google
service account and custom roles still exist.

```sh
kubectl delete iampolicymembers.iam.cnrm.cloud.google.com \
  --selector app.kubernetes.io/name=keda-gcp-infra,app.kubernetes.io/instance=keda-gcp-infra \
  --namespace config-connector-resources --wait=true
helm uninstall keda-gcp-infra --namespace config-connector-resources --wait
```

The uninstall deletes the chart's IAM service account and custom roles.
Existing subscriptions, topics, and messages are outside the Helm release.
Use a fresh account and release to move projects or change the Google service
account ID, then retire the old release after switching the scalers.

## Local checks

With Helm and Python 3 with PyYAML installed, run from the repository root:

```sh
helm lint charts/infra/gcp --values charts/infra/gcp/tests/values.yaml --strict
python3 charts/infra/gcp/tests/test_render.py
```

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| googleServiceAccount.id | string | `""` | Unused Google service account ID to create in projectId. |
| projectId | string | `""` | Google Cloud project ID that owns the Google service account, the custom roles, and the Monitoring metrics scope. |
| subscriptions | list | `[]` | Existing subscription names in projectId to grant optional Pub/Sub metadata reads. |
| workloadIdentity.namespace | string | `"keda"` | Namespace where the main KEDA chart runs its operator. |
| workloadIdentity.projectId | string | `""` | Google Cloud project ID of the GKE cluster's Workload Identity pool. |
| workloadIdentity.serviceAccountName | string | `"keda-operator"` | Kubernetes service account name used by the KEDA operator. |
