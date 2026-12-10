# Learning path

Do these in order after `make up`. Keep `make loop` running in a second terminal for
exercises marked 🔁. It shows which pod and version answer each request, and any failures.

## 1. Look around
```bash
kubectl get nodes -L workload                       # which node is which
kubectl describe node k3d-freshcart-agent-2 | grep -A2 Taints
kubectl get pods -n freshcart -o wide               # api/web/db on agent-0/1 only
kubectl get pods -n platform -o wide                # node-agent on EVERY node
kubectl logs -n platform -l app.kubernetes.io/name=node-agent --prefix --tail=2
helm get values freshcart -n freshcart --all | less # the merged values Helm used
```
**Question:** why is there no app pod on `agent-2` or the server node?

## 2. Self-healing 🔁
```bash
kubectl delete pod -n freshcart -l app.kubernetes.io/component=api --wait=false
kubectl get pods -n freshcart -w
```
The ReplicaSet notices the missing pod and creates a new one. Did the request loop fail? (The PDB doesn't
protect against `delete pod`. It only limits *voluntary evictions* such as a drain.)

## 3. Persistent data
```bash
curl -s localhost:8080/api/orders | head
kubectl delete pod freshcart-db-0 -n freshcart
kubectl scale statefulset freshcart-db -n freshcart --replicas=0
kubectl scale statefulset freshcart-db -n freshcart --replicas=1
curl -s localhost:8080/api/orders | head            # orders are still there
kubectl get pvc,pv -n freshcart
```

## 4. Zero-downtime release 🔁
```bash
make image-api API_VERSION=1.1.0
make app API_VERSION=1.1.0
```
Watch the loop switch from `version=1.0.0` to `1.1.0` with no failed requests. `maxUnavailable: 0`
means a new pod must be ready before an old one goes away.

## 5. Bad release and rollback 🔁
```bash
make image-api API_VERSION=1.2.0 BROKEN=true
make app API_VERSION=1.2.0                     # times out after 5 minutes; that's the lesson
kubectl get pods -n freshcart                  # one new pod, never Ready; old pods still serving
helm history freshcart -n freshcart
helm rollback freshcart -n freshcart           # back to the previous revision
```
**Question:** why is `kubectl rollout undo` risky on a Helm-managed release? (Hint: the next
`helm upgrade` won't know about it.)

## 6. Configuration changes
Edit `environments/local/values.yaml` and change `welcomeMessage`, then run `make app API_VERSION=1.1.0`.
The `checksum/config` annotation changes, so the pods roll and pick up the new value. Check with
`curl localhost:8080/api/info`.

## 7. Jobs and CronJobs
```bash
kubectl get cronjobs,jobs -n freshcart
kubectl create job manual-report --from=cronjob/freshcart-report -n freshcart
kubectl logs -n freshcart job/manual-report
kubectl get pods -n freshcart -o wide | grep -E 'report|backup'   # always on agent-2
```
To simulate the "silent failure", make the report fail on purpose
(`kubectl scale statefulset freshcart-db --replicas=0 -n freshcart`, then trigger the report).
The failed Job stays visible in `kubectl get jobs`. Scale the DB back to 1 afterwards.

## 8. Autoscaling
```bash
kubectl top nodes; kubectl top pods -n freshcart
kubectl create -f platform/tools/loadgen-job.yaml
kubectl get hpa -n freshcart -w                 # CPU rises, replicas go 2 -> 5
```
After 5 minutes the load stops. Scale-down is slow on purpose (stabilization window).
Then raise `maxReplicas` to 15 in local values and repeat. Some pods stay `Pending`.
**Question:** why doesn't the cluster add nodes? (There's no Cluster Autoscaler/Karpenter.)

## 9. Node maintenance 🔁
```bash
kubectl drain k3d-freshcart-agent-0 --ignore-daemonsets --delete-emptydir-data
kubectl get pods -n freshcart -o wide
kubectl uncordon k3d-freshcart-agent-0
```
The PDBs keep at least one api and one web pod running throughout. If the database is on that node, the drain
moves it. Watch what happens to its volume (`local-path` is node-local, so the pod can't follow
its data to another node). This is exactly why production uses EBS (and why EBS being tied to one
AZ matters).

## 10. Network policies
```bash
# A pod WITHOUT the db-access label can't reach postgres:
kubectl run netcheck -n freshcart --rm -it --image=busybox:1.37 --restart=Never \
  --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":65534,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"netcheck","image":"busybox:1.37","command":["nc","-zv","-w","3","freshcart-db","5432"],"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}]}}'
# -> times out.  The api (which HAS the label) works fine: curl localhost:8080/api/products
```
Also try DNS from a debug pod: `nslookup freshcart-api` (a ClusterIP) versus
`nslookup freshcart-db` (the pod IP, because the Service is headless).

## 11. Access control
```bash
make rbac-check
kubectl create token freshcart-deployer -n freshcart --duration=1h   # short-lived CI token
```

## 12. Bonus: talk to "AWS" from the cluster
Change `backup.sh` to also upload the dump to the `freshcart-backups-local` S3 bucket in Floci
(endpoint `http://floci:4566`, which works because the cluster and Floci share a Docker network).
You'll need an image with the AWS CLI and a NetworkPolicy egress rule. On EKS you'd grant access
with IRSA/Pod Identity instead of keys.
