# Implementation plan · Local Backstage portal

Use the Specify CLI 1.5.1 spec, plan and tasks templates initialized in a
temporary workspace.

Build a focused Backstage 1.58 frontend and backend inside the lab. Use
Catalog, Scaffolder and local guest authentication with SQLite in memory.
Load the catalog component, owner group and template from this checkout.

Use the built-in fetch:template action and a dependency-free Node HTTP
skeleton. The verifier obtains a guest identity, queries the running
catalog, then sends the template and skeleton to the Scaffolder dry-run
API. Run the returned server in a temporary directory and check its
response on a loopback port. Use a locked Yarn dependency graph.
