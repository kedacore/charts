"""Render the chart with Helm and check its resource and IAM boundaries."""

import subprocess
import unittest
from pathlib import Path

import yaml


CHART = Path(__file__).resolve().parents[1]
VALUES = CHART / "tests" / "values.yaml"
PROJECT = "sample-metrics-project"


def render(*args):
    result = subprocess.run(
        ["helm", "template", "scaler-infra", str(CHART), "--include-crds",
         "--values", str(VALUES), *args],
        check=True, capture_output=True, text=True,
    )
    return [resource for resource in yaml.safe_load_all(result.stdout)
            if resource is not None]


class RenderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.monitoring_only = render()
        cls.with_subscriptions = render("--set-json", 'subscriptions=["order-events","order.events"]')

    def test_only_config_connector_resources(self):
        for resources in (self.monitoring_only, self.with_subscriptions):
            with self.subTest(resource_count=len(resources)):
                self.assertTrue(resources)
                for resource in resources:
                    self.assertRegex(
                        resource["apiVersion"],
                        r"^[^.]+\.cnrm\.cloud\.google\.com/[^/]+$",
                        resource,
                    )

    def test_monitoring_only_is_default(self):
        self.assertCountEqual(
            [resource["kind"] for resource in self.monitoring_only],
            ["IAMServiceAccount", "IAMCustomRole", "IAMPolicyMember", "IAMPolicyMember"],
        )
        account, = [r for r in self.monitoring_only if r["kind"] == "IAMServiceAccount"]
        self.assertEqual(account["spec"]["resourceID"], "keda-metrics-reader")
        self.assertEqual(account["metadata"]["annotations"]["cnrm.cloud.google.com/project-id"], PROJECT)

        role, = [r["spec"] for r in self.monitoring_only if r["kind"] == "IAMCustomRole"]
        self.assertEqual(role["permissions"], ["monitoring.timeSeries.list"])

        bindings = [r["spec"] for r in self.monitoring_only if r["kind"] == "IAMPolicyMember"]
        self.assertCountEqual(bindings, [
            {
                "member": "serviceAccount:sample-cluster-project.svc.id.goog[autoscaling/scaler-operator]",
                "role": "roles/iam.workloadIdentityUser",
                "resourceRef": {"kind": "IAMServiceAccount", "name": "scaler-infra-gsa"},
            },
            {
                "memberFrom": {"serviceAccountRef": {"name": "scaler-infra-gsa"}},
                "role": f"projects/{PROJECT}/roles/{role['resourceID']}",
                "resourceRef": {"kind": "Project", "external": f"projects/{PROJECT}"},
            },
        ])

    def test_subscription_metadata_is_bound_only_to_named_subscriptions(self):
        extra = [r for r in self.with_subscriptions if r not in self.monitoring_only]
        self.assertCountEqual(
            [r["kind"] for r in extra], ["IAMCustomRole", "IAMPolicyMember", "IAMPolicyMember"]
        )
        role, = [r["spec"] for r in extra if r["kind"] == "IAMCustomRole"]
        self.assertEqual(role["permissions"], ["pubsub.subscriptions.get"])
        bindings = [r for r in extra if r["kind"] == "IAMPolicyMember"]
        self.assertEqual(len({r["metadata"]["name"] for r in bindings}), len(bindings))
        self.assertCountEqual(
            [r["spec"] for r in bindings],
            [{
                "memberFrom": {"serviceAccountRef": {"name": "scaler-infra-gsa"}},
                "role": f"projects/{PROJECT}/roles/{role['resourceID']}",
                "resourceRef": {
                    "kind": "PubSubSubscription",
                    "external": f"projects/{PROJECT}/subscriptions/{subscription}",
                },
            } for subscription in ("order-events", "order.events")],
        )

    def test_subscription_ids_reject_wildcards_and_duplicates(self):
        for subscriptions in ('["*"]', '["order-events","order-events"]'):
            with self.subTest(subscriptions=subscriptions), self.assertRaises(
                subprocess.CalledProcessError
            ) as failure:
                render("--set-json", f"subscriptions={subscriptions}")
            self.assertRegex(failure.exception.stderr, "subscriptions")


if __name__ == "__main__":
    unittest.main()
