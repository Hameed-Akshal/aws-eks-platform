# Feature specification · Local Argo Rollouts

## User story

As a platform learner, I can promote or abort a canary on Kind and verify
which version serves requests through the stable Service. I can complete
the exercise with local Docker images and the existing GitOps bootstrap.

## Functional requirements

- Keep green, red and yellow in one generated Argo CD Application.
- Enable a green canary only in the separate disposable Rollouts cluster.
- Pause the candidate for manual promotion or abort. Keep the existing
  red and yellow Deployments.
- Use local image tags tied to the Git revision and distinguish the
  candidate HTML from the stable HTML.

## Acceptance criteria

1. Initial Git sync is healthy and all three original pages respond.
2. The first candidate serves its own page through the canary Service
   while the stable Service serves the original page.
3. Promotion moves the stable Service to the first candidate.
4. A separate candidate pauses and serves through the canary Service.
   Aborting it keeps the promoted version serving through the stable Service.
5. Restoring the promoted tag through the parent returns the app to a
   healthy synced state. CI verifies the sequence with no AWS credentials.
