# Backstage on a local workstation

Explore a single **Color App** catalog Component with tags for green,
red and yellow. Its links point to the Kind, GitOps and availability labs.
The **Starter HTTP Service** template renders a dependency-free Node.js
application and a catalog descriptor for the chosen name.

## Start the portal

Use Node.js 24.15+ on the 24 line or Node.js 26.13+ on the 26 line, Corepack,
and a network connection to the npm registry. A platform without a
prebuilt SQLite dependency may also need Python and a compiler toolchain.

From the repository root run

```sh
cd labs/backstage
corepack yarn install --immutable
corepack yarn start
```

Open [the portal](http://localhost:3000), select the guest sign-in option,
and open the Color App component. Find **Starter HTTP Service** on the
**Create** page. The template's scaffolding step only renders files in its
workspace. Use the verifier below to preview and exercise the output.

The backend listens on 127.0.0.1 port 7007. The portal uses a development
guest identity and an in-memory SQLite database. Catalog entries load from
this checkout after each restart. Use this setup on a local workstation.
It requires no Kubernetes cluster, AWS account or GitHub credentials.

## Test the starter template

With the portal running, open a second terminal from the repository root.

```sh
cd labs/backstage
corepack yarn verify
```

The verifier uses the running Backstage API to check that exactly one
Component represents the three colors. It submits a Scaffolder dry run
for `starter-check`, verifies the rendered catalog descriptor and starts
the generated Node service on a temporary loopback port. It requires
HTTP 200 and the expected JSON from `/healthz`. The files are cleaned up
when verification ends. The test creates no remote repository.

For a backend-only test, run `corepack yarn start:backend` in the first
terminal. Run `corepack yarn build:app` to check the frontend build.
Stop the development processes with Ctrl+C.

[Spec](../../specs/009-backstage/spec.md) ·
[Plan](../../specs/009-backstage/plan.md) ·
[Tasks](../../specs/009-backstage/tasks.md)
