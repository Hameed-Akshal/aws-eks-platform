import unittest

from check_dev_apply import errors, setting


class DevApply(unittest.TestCase):
    def setUp(self):
        account = setting("account.hcl", "account_id")
        self.env = {
            "AWS_REGION": setting("dev/env.hcl", "region"),
            "AWS_DEV_APPLY_ROLE": f"arn:aws:iam::{account}:role/ci/test",
            "EKS_PUBLIC_ACCESS_CIDRS_DEV": "1.1.1.1/32,8.8.8.8/32",
        }

    def test_valid(self):
        self.assertEqual(list(errors(self.env)), [])

    def test_reports_all_missing_inputs(self):
        self.assertEqual(len(list(errors({}))), 3)

    def test_rejects_unsafe_configuration_without_printing_values(self):
        for key, value in [
            ("AWS_REGION", "wrong-region"),
            ("AWS_DEV_APPLY_ROLE", "arn:aws:iam::123456789012:role/example"),
            ("EKS_PUBLIC_ACCESS_CIDRS_DEV", "0.0.0.0/0"),
            ("EKS_PUBLIC_ACCESS_CIDRS_DEV", "203.0.113.0/26"),
            ("EKS_PUBLIC_ACCESS_CIDRS_DEV", "1.1.1.1/32,"),
        ]:
            with self.subTest(key=key):
                messages = list(errors({**self.env, key: value}))
                self.assertEqual(len(messages), 1)
                self.assertNotIn(value, messages[0])


if __name__ == "__main__":
    unittest.main()
