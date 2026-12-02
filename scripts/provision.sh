
#!/usr/bin/env bash

set -Eeuo pipefail

cd "$(dirname "$0")/.."

trap 'echo "ERROR en la línea $LINENO. Revisar logs y eventos del clúster." >&2' ERR

# ==================================================
# CONFIGURACIÓN GENERAL
# ==================================================

PROFILE="minikube"
NODE_COUNT=2
NODE_CPUS="${NODE_CPUS:-2}"
NODE_MEMORY="${NODE_MEMORY:-1800}"
K8S_VERSION="v1.35.1"
MONITORING_CHART_VERSION="${MONITORING_CHART_VERSION:-94.4.0}"
MIN_DISK_MB="${MIN_DISK_MB:-5120}"

LOG_DIR="logs"

mkdir -p "$LOG_DIR"

k() {
    kubectl --context="$PROFILE" "$@"
}

section() {
    echo ""
    echo "=================================================="
    echo "$1"
    echo "Fecha: $(date)"
    echo "=================================================="
}

check_disk() {

    local available

    available=$(df -Pm / | awk 'NR==2 {print $4}')

    df -h /

    if [ "$available" -lt "$MIN_DISK_MB" ]; then
        echo "ERROR: Espacio insuficiente en disco."
        echo "Disponible: ${available} MiB"
        echo "Mínimo configurado: ${MIN_DISK_MB} MiB"
        return 1
    fi
}

# ==================================================
# 1. VALIDACIÓN DE PRERREQUISITOS
# ==================================================

section "1. VALIDANDO PRERREQUISITOS"

for cmd in docker minikube kubectl helm curl; do

    command -v "$cmd" >/dev/null || {
        echo "ERROR: Falta instalar $cmd"
        exit 1
    }

    echo "$cmd disponible"

done

docker info >/dev/null

test -f release/deploy.yaml || {
    echo "ERROR: No existe release/deploy.yaml"
    exit 1
}

test -f monitoring/values.yaml || {
    echo "ERROR: No existe monitoring/values.yaml"
    exit 1
}

echo "Memoria disponible:"
free -h || true

echo "Procesadores disponibles:"
nproc

echo "Almacenamiento disponible:"
check_disk

# ==================================================
# 2. CREACIÓN DEL CLÚSTER MINIKUBE
# ==================================================

section "2. APROVISIONANDO MINIKUBE - DOS NODOS"

minikube start \
    -p "$PROFILE" \
    --driver=docker \
    --container-runtime=docker \
    --nodes="$NODE_COUNT" \
    --cpus="$NODE_CPUS" \
    --memory="$NODE_MEMORY" \
    --cni=calico \
    --kubernetes-version="$K8S_VERSION"

echo "Esperando disponibilidad de los nodos:"

k wait \
    --for=condition=Ready \
    node --all \
    --timeout=600s

CURRENT_NODES=$(k get nodes --no-headers | wc -l)

if [ "$CURRENT_NODES" -ne "$NODE_COUNT" ]; then

    echo "ERROR: Se esperaban exactamente dos nodos."
    echo "Nodos encontrados: $CURRENT_NODES"

    k get nodes -o wide

    exit 1

fi

# ==================================================
# 3. CONFIGURACIÓN DE LOS NODOS
# ==================================================

section "3. CONFIGURANDO CONTROL PLANE Y UN WORKER"

k label node minikube-m02 \
    node-role.kubernetes.io/worker= \
    --overwrite

# Permitir aplicaciones en el Control Plane

k taint node minikube \
    node-role.kubernetes.io/control-plane:NoSchedule- \
    2>/dev/null || true

k taint node minikube \
    node-role.kubernetes.io/master:NoSchedule- \
    2>/dev/null || true

# Habilitar scheduling en ambos nodos

k uncordon minikube
k uncordon minikube-m02

echo "Validando nodos:"

k get nodes -o wide

echo "Validando Calico:"

k rollout status daemonset/calico-node \
    -n kube-system \
    --timeout=600s

echo "Validando CoreDNS:"

k rollout status deployment/coredns \
    -n kube-system \
    --timeout=300s

k get pods -n kube-system -o wide

# ==================================================
# 4. FUNCIÓN PARA PORT-FORWARD
# ==================================================

start_forward() {

    local name="$1"
    local namespace="$2"
    local service="$3"
    local ports="$4"

    local pid_file="$LOG_DIR/${name}.pid"
    local log_file="$LOG_DIR/${name}.log"

    echo ""
    echo "Configurando acceso a $name"

    # Detener port-forward anterior

    if [ -f "$pid_file" ]; then

        local old_pid

        old_pid=$(cat "$pid_file")

        if [[ "$old_pid" =~ ^[0-9]+$ ]] &&
           ps -p "$old_pid" -o args= 2>/dev/null |
           grep -F 'kubectl' |
           grep -F 'port-forward' |
           grep -Fq "svc/$service"; then

            echo "Deteniendo proceso anterior: $old_pid"

            kill "$old_pid" 2>/dev/null || true

            sleep 2

        fi

        rm -f "$pid_file"

    fi

    # Iniciar port-forward en segundo plano

    nohup kubectl \
        --context="$PROFILE" \
        -n "$namespace" \
        port-forward \
        "svc/$service" \
        "$ports" \
        --address=127.0.0.1 \
        > "$log_file" 2>&1 < /dev/null &

    local new_pid=$!

    echo "$new_pid" > "$pid_file"

    sleep 3

    if kill -0 "$new_pid" 2>/dev/null; then

        echo "$name iniciado correctamente"
        echo "PID: $new_pid"
        echo "Puerto: $ports"
        echo "Log: $log_file"

    else

        echo "ERROR: No se pudo iniciar $name"

        cat "$log_file"

        return 1

    fi
}

# ==================================================
# 5. DESPLIEGUE DE ONLINE BOUTIQUE
# ==================================================

section "5. DESPLEGANDO ONLINE BOUTIQUE"

k apply -n default -f release/deploy.yaml

echo "Esperando disponibilidad de los microservicios:"

k wait \
    -n default \
    --for=condition=Available \
    deployment --all \
    --timeout=900s

echo "Validando deployments:"

k get deployments -n default

echo "Validando pods:"

k get pods -n default -o wide

echo "Validando servicios:"

k get svc -n default

# Habilitar acceso al frontend

start_forward \
    frontend \
    default \
    frontend \
    8080:80

# ==================================================
# 6. INSTALACIÓN DE METRICS SERVER
# ==================================================

section "6. HABILITANDO METRICS SERVER"

minikube -p "$PROFILE" addons enable metrics-server

k rollout status deployment/metrics-server \
    -n kube-system \
    --timeout=300s

k wait \
    --for=condition=Available \
    apiservice/v1beta1.metrics.k8s.io \
    --timeout=300s

echo "Metrics Server instalado correctamente"

k get apiservice v1beta1.metrics.k8s.io

k top nodes || true

# ==================================================
# 7. INSTALACIÓN DE PROMETHEUS Y GRAFANA
# ==================================================

section "7. INSTALANDO PROMETHEUS Y GRAFANA"

echo "Validando almacenamiento disponible:"

check_disk

helm repo add prometheus-community \
    https://prometheus-community.github.io/helm-charts \
    --force-update

helm repo update

helm upgrade --install monitoring \
    prometheus-community/kube-prometheus-stack \
    --kube-context "$PROFILE" \
    --namespace monitoring \
    --create-namespace \
    --version "$MONITORING_CHART_VERSION" \
    -f monitoring/values.yaml \
    --wait \
    --timeout 20m

echo "Validando Grafana:"

k rollout status deployment/monitoring-grafana \
    -n monitoring \
    --timeout=600s

echo "Validando Prometheus:"

k wait \
    -n monitoring \
    --for=condition=Ready \
    pod \
    -l app.kubernetes.io/name=prometheus \
    --timeout=600s

k get pods -n monitoring -o wide

k get svc -n monitoring

# ==================================================
# 8. EXPOSICIÓN DEL MONITOREO
# ==================================================

section "8. HABILITANDO ACCESO AL MONITOREO"

# Grafana

start_forward \
    grafana \
    monitoring \
    monitoring-grafana \
    3000:80

# Prometheus

start_forward \
    prometheus \
    monitoring \
    monitoring-kube-prometheus-prometheus \
    9090:9090

# ==================================================
# 9. VALIDACIÓN HTTP
# ==================================================

section "9. VALIDANDO ACCESO A LAS APLICACIONES"

for port in 8080 3000 9090; do

    curl \
        --fail \
        --silent \
        --show-error \
        --output /dev/null \
        --retry 5 \
        --retry-delay 3 \
        --retry-connrefused \
        --max-time 15 \
        --write-out "Puerto $port - HTTP %{http_code}\n" \
        "http://127.0.0.1:$port"

done

# ==================================================
# 10. VALIDACIÓN FINAL
# ==================================================

section "10. ESTADO FINAL DE LA INFRAESTRUCTURA"

echo ""
echo "ESTADO DE MINIKUBE:"

minikube status -p "$PROFILE"

echo ""
echo "NODOS:"

k get nodes -o wide

echo ""
echo "PODS:"

k get pods -A -o wide

echo ""
echo "DEPLOYMENTS:"

k get deployments -A

echo ""
echo "SERVICES:"

k get svc -A

echo ""
echo "CONSUMO DE NODOS:"

k top nodes || true

echo ""
echo "CONSUMO DE PODS:"

k top pods -A || true

echo ""
echo "MEMORIA DISPONIBLE:"

free -h || true

echo ""
echo "ALMACENAMIENTO DISPONIBLE:"

df -h /

echo ""
echo "ALMACENAMIENTO DOCKER:"

docker system df

echo ""
echo "RELEASES HELM:"

helm list \
    --kube-context "$PROFILE" \
    -n monitoring

echo ""
echo "PORT-FORWARD ACTIVOS:"

ps aux | grep '[k]ubectl.*port-forward' || true

# ==================================================
# 11. RESUMEN
# ==================================================

section "APROVISIONAMIENTO FINALIZADO"

cat <<'ACCESS'

INFRAESTRUCTURA
-----------------------------------------------
Total de nodos : 2
Control Plane  : minikube
Worker         : minikube-m02
CNI            : Calico
Runtime        : Docker
Scheduling     : Habilitado en ambos nodos

APLICACIONES
-----------------------------------------------
Online Boutique : http://localhost:8080
Grafana         : http://localhost:3000
Prometheus      : http://localhost:9090

ACCESO
-----------------------------------------------
Abrir Vista previa web de Google Cloud Shell
y seleccionar el puerto correspondiente.

GRAFANA
-----------------------------------------------
Usuario: admin

Consultar contraseña:

kubectl --context=minikube get secret monitoring-grafana \
-n monitoring \
-o jsonpath='{.data.admin-password}' | base64 -d

echo

LOGS
-----------------------------------------------
logs/provision.log
logs/frontend.log
logs/grafana.log
logs/prometheus.log

ACCESS

echo "Fecha de finalización: $(date)"
