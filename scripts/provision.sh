#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
trap 'echo "Error en la línea $LINENO. Revisa los eventos y recursos del clúster." >&2' ERR
for cmd in docker minikube kubectl helm; do
  command -v "$cmd" >/dev/null || { echo "Falta instalar $cmd" >&2; exit 1; }
done
docker info >/dev/null
test -f release/deploy.yaml || { echo 'No existe release/deploy.yaml' >&2; exit 1; }
test -f monitoring/values.yaml || { echo 'No existe monitoring/values.yaml' >&2; exit 1; }
free -h || true
df -h

echo '1. Iniciando Minikube'
minikube start -p minikube --driver=docker --nodes=3 --cpus="${NODE_CPUS:-2}" --memory="${NODE_MEMORY:-1800}" --cni=calico --kubernetes-version=v1.35.1
k() { kubectl --context=minikube "$@"; }
k wait --for=condition=Ready node --all --timeout=300s
k label node minikube-m02 minikube-m03 node-role.kubernetes.io/worker= --overwrite
k taint node minikube node-role.kubernetes.io/control-plane=:NoSchedule --overwrite

echo '2. Desplegando Online Boutique'
k apply -n default -f release/deploy.yaml
k wait -n default --for=condition=Available deployment --all --timeout=600s

echo '3. Habilitando Metrics Server'
minikube -p minikube addons enable metrics-server
k rollout status deployment/metrics-server -n kube-system --timeout=300s
k wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=300s

echo '4. Instalando Prometheus y Grafana'
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --kube-context minikube --namespace monitoring --create-namespace \
  --version "${MONITORING_CHART_VERSION:-94.4.0}" \
  -f monitoring/values.yaml --wait --timeout 15m
k rollout status deployment/monitoring-grafana -n monitoring --timeout=300s
k wait -n monitoring --for=condition=Ready pod -l app.kubernetes.io/name=prometheus --timeout=600s

echo '5. Validación final'
k get nodes -o wide
k get pods -A -o wide
k get svc -n default
k get svc -n monitoring
k top nodes || true
cat <<'ACCESS'
Ejecutar en terminales separadas:
  kubectl --context=minikube -n default port-forward svc/frontend 8080:80
  kubectl --context=minikube -n monitoring port-forward svc/monitoring-grafana 3000:80
  kubectl --context=minikube -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
Abrir los puertos correspondientes en Vista previa web de Cloud Shell.
ACCESS
