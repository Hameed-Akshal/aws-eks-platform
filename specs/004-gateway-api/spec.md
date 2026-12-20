# Feature specification · Local Gateway API

## User story

As a platform learner, I can reach all three color pages through a single
Gateway on Kind and verify the routing without an AWS account.

## Requirements

- Keep all colors, Services, the Gateway and the HTTPRoute in one generated
  Argo CD Application.
- Use the existing color URLs and preserve their path when forwarding.
- Enable the Gateway resources only for the disposable Gateway lab.
- Restrict the HTTP listener to the local hostname and route attachments
  from the app namespace.

## Acceptance criteria

1. Argo CD syncs the parent and exactly one color Application.
2. The Gateway reports Programmed. The route reports Accepted and ResolvedRefs.
3. Requests to colors.local return HTTP 200 and the original page bytes
   for green, red and yellow through one gateway listener.
4. An unmatched path and a hostname outside the route both return HTTP 404.
5. The proxy Service is ClusterIP and the drill runs without AWS credentials.
