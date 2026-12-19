from collections import Counter
from datetime import timedelta
from unittest import TestCase

from checkov_gate import DEFERRALS, EXPIRES_AT, blocking_findings


class DeferralTests(TestCase):
    def test_exact_matches_only(self):
        approved = ("terraform", "/modules/05-addons/main.tf", "aws_s3_bucket.velero", "CKV_AWS_18")
        extra = Counter({approved: 1})
        for index in range(len(approved)):
            changed = list(approved)
            changed[index] += "_other"
            extra[tuple(changed)] = 1
        self.assertEqual(len(DEFERRALS), 14)
        self.assertEqual(DEFERRALS[approved], 1)
        before = EXPIRES_AT - timedelta(seconds=1)
        self.assertEqual(blocking_findings(DEFERRALS + extra, before), extra)

    def test_expiration(self):
        self.assertEqual(blocking_findings(DEFERRALS, EXPIRES_AT), DEFERRALS)
