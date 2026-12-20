# Kustomize lab for the color app

Practice changing a Kubernetes deployment without editing its upstream manifest.
Run these commands from the repository root. Rendering uses the Kustomize
version bundled with kubectl and makes no cluster requests.

```sh
kubectl kustomize labs/color-app/preview
kubectl kustomize labs/color-app/resilient
python3 labs/color-app/verify.py
```

The verification script requires Python 3 and PyYAML. It checks namespaces,
service selectors, pod labels, replica counts and disruption budgets.

| Profile | Namespace | Desired pods | Scheduling and eviction |
|---|---|---:|---|
| preview | colors-preview | 3 | One per color, no disruption budget |
| resilient | colors-resilient | 9 | Three per color, soft host spreading and one unavailable per color during voluntary eviction |

Both profiles remove the Ingress, keep ClusterIP services, disable automatic
service account tokens and enforce restricted pod security. With an enforcing
network plugin, the policy permits inbound TCP 8080 from the same namespace
and denies pod egress. The existing Helm deployment remains independent.

## Exercises

1. Trace a request to green-service. Match its selector to the pod labels and
   find how port 80 reaches container port 8080.
2. Change the preview replica patch to two. Render again and predict the
   desired pod count. Run the verifier to see the mismatch, then restore one.
3. Compare the resilient pod labels with the spread constraint. The profile
   label selects the lab and the app key separates colors. ScheduleAnyway
   permits scheduling when too few nodes exist. A disruption budget limits
   voluntary eviction and cannot prevent an unexpected node outage.
4. Break the red budget selector locally. Verify that the test catches the
   mismatch, then restore it and rerun the test.

These are render-only exercises. The source uses an image tag placeholder.
For a later deployment review, substitute a published commit SHA and confirm
the registry, image pull access and target context. Keep the lab out of the
production deployment workflow.
