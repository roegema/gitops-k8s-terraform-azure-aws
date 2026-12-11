### Create local kind cluster

```
CLUSTER="gitops-lab"
cat > kind-${CLUSTER}.yaml <<'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4

nodes:
  - role: control-plane
  - role: worker
EOF

kind create cluster \
  --name ${CLUSTER} \
  --config kind-${CLUSTER}.yaml

kind get clusters
kubectl config use-context kind-${CLUSTER}
```
