# Feature specification · Local Backstage portal

As a platform learner, I can open a local Backstage portal, find one catalog
component for the three colors, and preview a starter service without AWS.

## Acceptance criteria

1. The catalog contains one color-app Component with green, red and yellow
   tags and links to the Kind, GitOps and availability runbooks.
2. The starter template renders a catalog entry and an HTTP service through
   Backstage Scaffolder. The generated service returns HTTP 200 and the
   selected name at /healthz.
3. The portal uses a local development identity and an in-memory database.
   Trying the template requires no AWS credentials or GitHub token.
