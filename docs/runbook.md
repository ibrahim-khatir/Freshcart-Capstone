# Troubleshooting runbook

Start with these three commands almost every time:
```bash
kubectl get pods -n freshcart -o wide
kubectl describe pod <pod> -n freshcart        # read the Events at the bottom
kubectl logs <pod> -n freshcart [--previous]   # --previous = the crashed container
```

| Symptom | Investigate | Likely causes |
|---|---|---|
| Pod `Pending` | `describe pod` → Events (`FailedScheduling`) | not enough CPU/memory requests left; affinity/taint mismatch (no `workload=general` node); PVC not bound |
| `CrashLoopBackOff` | `logs --previous` | bad config/env var; can't write to a read-only filesystem (missing emptyDir); DB secret missing |
| `ImagePullBackOff` | `describe pod` → pull error | wrong tag; image not pushed (`aws ecr list-images --repository-name freshcart/api`); registry mirror failed → `make import` |
| `CreateContainerConfigError` | `describe pod` | the Secret/ConfigMap it references doesn't exist (`make secret`) |
| `Error: container has runAsNonRoot and image has non-numeric user` | `describe pod` | the image uses `USER name`; use a numeric UID |
| Pod rejected: `violates PodSecurity "restricted"` | `kubectl get events -n freshcart` | missing securityContext field (seccomp, drop ALL, allowPrivilegeEscalation) |
| PVC `Pending` | `describe pvc` | normal with WaitForFirstConsumer until a pod uses it; otherwise wrong StorageClass name |
| Pod Running but not Ready | `describe pod` → readiness failures; `curl` the probe from inside | API can't reach the DB (NetworkPolicy? DB down?); broken release |
| 404 / 502 / 503 at `localhost:8080` | `kubectl get ingress,endpoints -n freshcart` | no ready endpoints behind the Service; NetworkPolicy blocking Traefik; wrong ingressClassName |
| App works, but calls between pods time out | `kubectl get netpol -n freshcart`; test with a debug pod | missing allow rule; missing `freshcart.io/db-access` label; DNS egress not allowed |
| `helm upgrade` times out | `kubectl get pods`, `helm history` | new pods never became Ready → `helm rollback freshcart -n freshcart` |
| Migrate hook failed | `kubectl logs job/freshcart-migrate -n freshcart` | DB not ready / wrong password; the failed Job is kept on purpose for debugging |
