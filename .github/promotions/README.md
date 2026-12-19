# Protected promotion

Pushes to main can apply dev infrastructure and publish/deploy dev application
images. A push does not apply stage or production. Push and PR static checks do
not require AWS credentials.

1. Enable the main ruleset: require PRs and code-owner review, dismiss stale
   approvals, require passing applicable CI, and do not configure a bypass.
   Protect the stage and production deployment environments and AWS role trust.
2. Open a promotion PR from an identity other than Hameed-Akshal. Update
   `.github/promotions/infra-stage.txt` or `infra-prod.txt` with a change reference;
   for apps, update `app-stage.txt` or `app-prod.txt` with the exact release SHA.
3. Hameed-Akshal approves the final PR revision. After merge, dispatch from main
   with the PR number and environment, plus the release SHA for Helm. Dispatch
   must target the merge commit while it is the tip of main. A stale or mismatched
   promotion fails before the AWS job starts.
4. Review the GitHub Environment deployment request when required. Stage/prod
   verification and emergency workflows are separately managed; none should be
   exposed to public PRs or grant access outside the trusted branch.

This repository declares ownership; that does not itself enable GitHub branch
protection. GitHub does not allow a PR author to approve their own PR.

## Lab promotion boundary

The [planned dev exercises](../../ROADMAP.md#cloud-native-learning-path) are outside release promotion. A k6 report
can inform review, but it cannot approve a release. Keep network migrations
and fault experiments out of the automatic promotion path.
