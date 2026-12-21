from unittest import TestCase
from unittest.mock import patch

from ci_paths import ROUTES, changed_paths, matching_routes


class CiPathsTests(TestCase):
    def test_docs_skip_all_checks(self):
        self.assertEqual(matching_routes({"nextsteps.md", "labs/kind/README.md"}), set())

    def test_terraform_only_runs_infrastructure_checks(self):
        self.assertEqual(matching_routes({"terraform/live/dev/env.hcl"}), {"terraform"})

    def test_app_chart_runs_its_consumers(self):
        self.assertEqual(
            matching_routes({"helm/app/values.yaml"}),
            {"manifests", "kind", "rollouts", "security", "gateway", "otel", "blackbox"},
        )

    def test_color_page_runs_kind_consumers_and_k6(self):
        self.assertEqual(
            matching_routes({"apps/green/index.html"}),
            {"kind", "rollouts", "gateway", "otel", "blackbox", "k6"},
        )

    def test_specific_labs_run_independently(self):
        for lab in ("gateway", "otel", "blackbox", "crossplane", "kyverno", "rollouts", "k6", "keycloak"):
            with self.subTest(lab=lab):
                self.assertEqual(matching_routes({f"labs/{lab}/fixture.yaml"}), {lab})

    def test_policy_and_terraform_chart_keep_shared_checks(self):
        self.assertEqual(
            matching_routes({
                "kubernetes/policies/baseline-policies.yaml",
                "terraform/modules/17-cilium-hubble/chart/Chart.yaml",
            }),
            {"terraform", "manifests", "kyverno"},
        )

    def test_ci_workflow_edits_validate_all_routes(self):
        self.assertEqual(matching_routes({".github/workflows/ci-checks.yml"}), set(ROUTES))
        self.assertEqual(matching_routes({".github/workflows/drift.yml"}), {"workflow"})

    @patch("ci_paths.subprocess.check_output", return_value=b"labs/otel/a\x00labs/gateway/b\x00")
    def test_diff_ranges_and_both_sides_of_a_rename(self, git_diff):
        pr = {"pull_request": {"base": {"sha": "base"}, "head": {"sha": "head"}}}
        self.assertEqual(matching_routes(changed_paths(pr)), {"otel", "gateway"})
        git_diff.assert_called_with(
            ["git", "diff", "--no-renames", "--name-only", "-z", "base...head", "--"]
        )
        changed_paths({"before": "before", "after": "after"})
        git_diff.assert_called_with(
            ["git", "diff", "--no-renames", "--name-only", "-z", "before..after", "--"]
        )
