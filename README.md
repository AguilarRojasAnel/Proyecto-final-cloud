# Online Boutique | Arquitectura Cloud-Native sobre Kubernetes

![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.35.1-326CE5?logo=kubernetes&logoColor=white) ![Minikube](https://img.shields.io/badge/Minikube-Multinode-326CE5) ![Google Cloud](https://img.shields.io/badge/Google_Cloud-Cloud_Shell-4285F4?logo=googlecloud&logoColor=white) ![Calico](https://img.shields.io/badge/CNI-Calico-F58220) ![Online Boutique](https://img.shields.io/badge/Online_Boutique-v0.10.7-34A853)

**Proyecto final — Servicios Cloud**  
Diseño e implementación de una arquitectura distribuida de microservicios sobre Kubernetes multinodo en Google Cloud Platform.

## 1. Resumen ejecutivo

Este proyecto implementa Online Boutique, una aplicación demostrativa de comercio electrónico desarrollada por Google, sobre un clúster Kubernetes de tres nodos lógicos aprovisionado con Minikube en Google Cloud Shell. La solución permite demostrar contenerización, orquestación, descubrimiento de servicios, comunicación gRPC, gestión de recursos y recuperación automática de contenedores.

El alcance es una prueba de concepto (PoC) académica. No se utiliza GKE ni se garantiza alta disponibilidad física, persistencia de la infraestructura o acceso público permanente.

## 2. Objetivos

- Implementar un Control Plane y dos Workers Kubernetes.
- Desplegar los doce componentes de Online Boutique v0.10.7.
- Habilitar conectividad multinodo mediante Calico y descubrimiento mediante CoreDNS.
- Exponer el frontend mediante port-forward y Cloud Shell Web Preview.
- Validar el estado, distribución y recuperación de workloads.
- Documentar restricciones y una posible evolución hacia GKE.

### 2.1 Vista de la aplicación

Online Boutique permite consultar el catálogo, gestionar el carrito y simular compras sin realizar pagos reales.

| Página principal | Pantalla de checkout |
| :---: | :---: |
| ![Página principal](docs/img/online-boutique-frontend-1.png) | ![Checkout](https://raw.githubusercontent.com/GoogleCloudPlatform/microservices-demo/main/docs/img/online-boutique-frontend-2.png) |

*Fuente: Google Cloud, Online Boutique. La primera imagen se incorpora al repositorio a partir de la captura proporcionada; la segunda referencia la imagen oficial. Son vistas ilustrativas, no evidencias de pruebas propias.*

## 3. Arquitectura de infraestructura (HLD)

![Infraestructura](docs/arquitectura/01-infraestructura.png)

**Figura 1.** Vista de despliegue (HLD). Los nodos son contenedores de una misma VM; la distribución de Pods es referencial. Las líneas discontinuas representan relaciones de administración; los bloques de Workers muestran una distribución referencial. El acceso mediante port-forward selecciona un Pod del frontend y no constituye un balanceador. Calico y kube-proxy también se ejecutan en el Control Plane, aunque se omiten allí para simplificar la vista.

## 4. Arquitectura de aplicaciones

![Microservicios](docs/arquitectura/02-microservicios.png)

**Figura 2.** Vista lógica por dominios funcionales. Las flechas entre microservicios representan llamadas gRPC mediante Services y DNS interno. Cada microservicio se ejecuta como un Deployment independiente; el generador de carga no forma parte del flujo de negocio del usuario.

### 4.1 Componentes funcionales

| Componente | Responsabilidad | Puerto estándar del Service |
|---|---|---:|
| frontend | Interfaz web | 80 |
| adservice | Publicidad | 9555 |
| cartservice | Gestión del carrito | 7070 |
| checkoutservice | Orquestación de pedidos | 5050 |
| currencyservice | Conversión de monedas | 7000 |
| emailservice | Simulación de correo | 5000 |
| paymentservice | Simulación de pagos | 50051 |
| productcatalogservice | Catálogo de productos | 3550 |
| recommendationservice | Recomendaciones | 8080 |
| shippingservice | Cálculo y simulación de envíos | 50051 |
| redis-cart | Datos del carrito | 6379 |
| loadgenerator | Tráfico sintético | No requiere Service |

Los puertos se basan en los manifiestos estándar; confirmar los valores efectivos mediante `kubectl get svc -n default`. El puerto del Service de emailservice es distinto del puerto 8080 del contenedor.

## 5. Diseño técnico (LLD)

| Dominio | Implementación |
|---|---|
| Proveedor cloud | Google Cloud Platform |
| Infraestructura | Google Cloud Shell VM (temporal) |
| Orquestador | Kubernetes v1.35.1 |
| Aprovisionamiento | Minikube multinodo |
| Runtime | Docker |
| Control Plane | minikube |
| Workers | minikube-m02, minikube-m03 |
| CNI | Calico |
| DNS interno | CoreDNS |
| Red de servicios | kube-proxy / Services |
| Namespace de aplicación | default |
| Workloads | 12 Deployments de referencia |
| Health checks | Liveness y Readiness Probes |
| Identidad de workloads | ServiceAccounts |
| Acceso | Web Preview + port-forward TCP 8080 |
| Almacenamiento | Redis en memoria; almacenamiento efímero de laboratorio |

### 5.1 Vista de conectividad y descubrimiento de servicios

![Networking](docs/arquitectura/03-networking.png)

**Figura 3.** Flujo lógico de resolución DNS y comunicación interna. La red Calico permite conectividad entre nodos; no se presupone que existan políticas restrictivas implementadas.

### 5.2 Dimensionamiento de cómputo y almacenamiento (Unidad 1)

El laboratorio utiliza tres nodos lógicos sobre una sola VM. La configuración de referencia es 2 vCPU y 1800 MiB por nodo (6 vCPU y 5400 MiB nominales en conjunto). Estos valores no representan recursos físicos independientes ni garantizan capacidad reservada. El dimensionamiento efectivo se obtiene de `allocatable`, descontando los componentes del sistema y Calico. Se propone un margen operativo de 20% sobre los recursos asignables, sujeto a medición.

| Recurso | Criterio de diseño | Validación |
|---|---|---|
| CPU | Requests por contenedor y capacidad para picos; 2 vCPU nominales por nodo | `kubectl top nodes` y `kubectl top pods` |
| RAM | 1800 MiB nominales por nodo; revisar límites y reinicios | Métricas y eventos OOMKilled |
| Disco | Imágenes, logs y datos temporales; almacenamiento efímero de Redis | `df -h`, `kubectl get pv,pvc` |
| Red | Tráfico HTTP externo y gRPC interno; estimación inicial de laboratorio | Prueba de carga y métricas de red |

```bash
free -h
nproc
df -h
kubectl get nodes -o custom-columns='NODE:.metadata.name,CPU:.status.allocatable.cpu,MEMORY:.status.allocatable.memory'
kubectl get pods -n default -o custom-columns='POD:.metadata.name,CPU_REQ:.spec.containers[*].resources.requests.cpu,RAM_REQ:.spec.containers[*].resources.requests.memory,CPU_LIM:.spec.containers[*].resources.limits.cpu,RAM_LIM:.spec.containers[*].resources.limits.memory'
```

### 5.3 Estimación de tráfico de red

Se adopta un escenario académico de referencia, no una medición real: 10 usuarios simultáneos, 2 solicitudes HTTP por segundo por usuario y 50 KiB de respuesta media. Se excluyen inicialmente retransmisiones, TLS, recursos estáticos adicionales y llamadas gRPC internas.

| Escenario | Usuarios | Solicitudes/s | Tráfico de respuestas | Volumen en 1 hora |
|---|---:|---:|---:|---:|
| Normal | 5 | 10 | 4.096 Mbps | 1.72 GiB |
| Referencia | 10 | 20 | 8.192 Mbps | 3.43 GiB |
| Pico | 20 | 40 | 16.384 Mbps | 6.87 GiB |

Fórmula: Mbps = solicitudes/s × bytes por respuesta × 8 / 1 000 000. El tráfico interno puede superar al externo debido a las llamadas entre servicios. Los valores deben contrastarse con el generador de carga existente y, si se instala Prometheus, con los contadores de red de los contenedores. No se consideran resultados de pruebas ya realizadas.

### 5.4 Modelo de servicio cloud y estrategia de virtualización

Se adopta un modelo de laboratorio autogestionado sobre infraestructura cloud. Google Cloud Shell proporciona una VM Linux administrada por Google; sobre ella Docker crea los nodos lógicos de Minikube. Kubernetes y sus workloads son administrados por el equipo. Es una aproximación académica al modelo IaaS en la capa de infraestructura, no una instancia Compute Engine aprovisionada directamente ni un servicio Kubernetes administrado (PaaS). No constituye una nube híbrida: toda la ejecución se realiza dentro del entorno cloud de laboratorio.

Se elige Minikube por reproducibilidad, costo reducido (sin aprovisionar un clúster GKE ni contratar nodos Compute Engine dedicados para las pruebas) y capacidad de demostrar orquestación, networking y scheduling. La virtualización es a nivel de contenedores y los nodos comparten un único dominio de fallo físico. Para producción se evaluaría GKE y almacenamiento administrado.

### 5.5 Estado de la aplicación y estrategia de persistencia

Online Boutique es una aplicación distribuida **con estado funcional (stateful)**: el carrito conserva datos entre solicitudes. Sin embargo, no todos sus microservicios son stateful. Los servicios de presentación y procesamiento son principalmente stateless y delegan el estado del carrito a Redis. El componente `redis-cart` es stateful por su responsabilidad de almacenar datos; utilizar un Deployment no lo convierte en stateless, y no es obligatorio utilizar StatefulSet para demostrar una única instancia con almacenamiento persistente.

| Capa | Tipo | Estrategia |
|---|---|---|
| Frontend y servicios de negocio | Principalmente stateless | Réplicas independientes y Services |
| Redis Cart | Stateful | Una instancia; almacenamiento efímero, sin PVC requerido para la demo |
| Manifiestos y documentación | Configuración declarativa | GitHub y archivos en HOME |

El almacenamiento temporal de Redis no garantiza conservación tras reemplazar el Pod. Para comprobar el estado real:

```bash
kubectl get deployment redis-cart -o yaml
kubectl get storageclass,pv,pvc
kubectl exec deployment/redis-cart -- redis-cli CONFIG GET save
kubectl exec deployment/redis-cart -- redis-cli CONFIG GET appendonly
```

**Decisión de almacenamiento del laboratorio:** se prioriza Redis efímero porque el carrito contiene datos de demostración, no información financiera real ni registros de clientes que deban conservarse. Esto reduce el costo y la complejidad. El volumen `emptyDir`, cuando se utiliza en el manifiesto estándar, dura mientras exista el Pod; no garantiza la conservación de datos al reemplazarlo. Redis es un componente stateful, pero se ejecuta mediante Deployment, no StatefulSet. Los demás servicios son principalmente stateless.

En producción se evaluaría Redis con PVC, RDB/AOF, replicación y respaldos externos, o un servicio administrado compatible. Un StatefulSet por sí solo no configura replicación ni persistencia. La persistencia cloud no se implementa en este laboratorio; si la rúbrica exige una prueba práctica de almacenamiento duradero, queda fuera del alcance actual.

## 6. Prerrequisitos

- Cuenta de Google Cloud y acceso a Cloud Shell.
- Docker, kubectl, Minikube y curl disponibles.
- Recursos suficientes para tres nodos y los microservicios.

```bash
docker version
kubectl version --client
minikube version
free -h
nproc
df -h
```

Si Minikube no está instalado y la arquitectura es x86_64:

```bash
curl -fLO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
sudo install minikube-linux-amd64 /usr/local/bin/minikube
minikube version
```

Para reproducibilidad estricta, fijar también la versión de Minikube utilizada en el laboratorio.

## 7. Aprovisionamiento del clúster

```bash
minikube start \
  --driver=docker \
  --nodes=3 \
  --cpus=2 \
  --memory=1800 \
  --cni=calico \
  --kubernetes-version=v1.35.1
```

La configuración de CPU y memoria es una referencia por nodo, no una garantía de capacidad disponible en Cloud Shell. Los nodos comparten los recursos de una sola VM. Verificar y ajustar según el entorno.

```bash
kubectl config current-context
kubectl get nodes -o wide
kubectl label node minikube-m02 node-role.kubernetes.io/worker= --overwrite
kubectl label node minikube-m03 node-role.kubernetes.io/worker= --overwrite
kubectl taint node minikube node-role.kubernetes.io/control-plane=:NoSchedule --overwrite
kubectl get pods -n kube-system -o wide
kubectl get daemonsets -A
kubectl wait --for=condition=Ready node --all --timeout=300s
```

El taint evita nuevas asignaciones de aplicaciones sin toleration al Control Plane; no desaloja los Pods existentes.

## 8. Despliegue de Online Boutique

Desde la raíz del repositorio, utilizar el manifiesto local del proyecto. El archivo `release/deploy.yaml` debe contener los ajustes de salud de los servicios ya incorporados.

```bash
kubectl apply -n default -f release/deploy.yaml
kubectl get deployments,pods,svc -n default
```

## 9. Acceso a la aplicación

```bash
kubectl get svc frontend -n default
kubectl port-forward svc/frontend 8080:80 --address=127.0.0.1 -n default
```

Abrir **Vista previa web → Puerto 8080** en Google Cloud Shell. Si la vista previa no conecta al listener local, utilizar `--address=0.0.0.0` dentro de Cloud Shell, teniendo presente que amplía las interfaces de escucha.

Desde otra terminal:

```bash
curl -I http://127.0.0.1:8080
```

![Flujo acceso](docs/arquitectura/04-flujo-acceso.png)

**Figura 4.** Flujo horizontal de acceso y procesamiento de una solicitud de carrito. Las flechas representan el sentido de las solicitudes.

El acceso es temporal, autenticado por Cloud Shell y dependiente de la sesión. No es una publicación pública permanente. Detener el túnel con `Ctrl+C`.

## 10. Validación y pruebas

```bash
kubectl get nodes -o wide
kubectl get pods -A -o wide
kubectl get deployments -n default
kubectl get svc -n default
kubectl get ds -n kube-system
kubectl get events -A --sort-by='.lastTimestamp' | tail -30
```

| Prueba | Resultado esperado |
|---|---|
| Nodos | 3 Ready |
| Calico | 3 Pods calico-node operativos |
| Deployments | Réplicas disponibles según configuración |
| Aplicación | 12 componentes listos, sin reinicios recurrentes |
| Acceso web | Frontend responde por puerto 8080 |
| Catálogo | Productos visibles |
| Carrito | Agregar y retirar productos |
| Checkout | Pedido simulado exitoso |

### 10.1 Monitoreo y métricas de Kubernetes (Unidad 2)

Metrics Server es la alternativa ligera seleccionada para el laboratorio por las restricciones de CPU y RAM de Cloud Shell. Proporciona métricas recientes de CPU y memoria de nodos y contenedores, necesarias para HPA.

```bash
minikube addons enable metrics-server
kubectl rollout status deployment/metrics-server -n kube-system --timeout=180s
kubectl get apiservice v1beta1.metrics.k8s.io
kubectl top nodes
kubectl top pods -n default
kubectl top pods -A --containers
kubectl logs deployment/frontend --tail=100
kubectl logs deployment/checkoutservice --tail=100
kubectl get events -A --sort-by='.lastTimestamp'
df -h
```

Para evidenciar la operación, capturar las métricas en reposo y durante la prueba de carga. Metrics Server no almacena series históricas ni mide tráfico o disco; `df -h` muestra el disco del anfitrión. Prometheus y Grafana son una ampliación propuesta para series temporales y dashboards, no una instalación confirmada. Los comandos anteriores son un procedimiento de habilitación y validación, no resultados medidos.

### 10.2 Escalabilidad horizontal (Unidad 2)

Kubernetes permite aumentar o reducir réplicas de servicios stateless sin modificar el código. Se propone iniciar con frontend de 1 a 2 réplicas, validar disponibilidad y ubicación, y posteriormente usar HPA. No se replica Redis mediante un simple aumento de réplicas porque se generarían instancias independientes con datos inconsistentes.

```bash
minikube addons enable metrics-server
kubectl top nodes
kubectl top pods -n default
kubectl scale deployment frontend --replicas=2
kubectl rollout status deployment/frontend
kubectl get pods -l app=frontend -o wide
```

HPA propuesto: mínimo 2, máximo 4, objetivo CPU 70% de los requests. Ejecutar únicamente después de verificar métricas disponibles y requests de CPU definidos:

Guardar como `hpa.yaml`:

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: frontend
  namespace: default
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: frontend
  minReplicas: 2
  maxReplicas: 4
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
```

```bash
kubectl apply -f hpa.yaml
kubectl get hpa
kubectl describe hpa frontend
kubectl get hpa -w
```

La prueba consiste en aumentar gradualmente el tráfico con el generador de carga y registrar CPU, réplicas deseadas y disponibles. El HPA no agrega nodos y puede quedar limitado por la capacidad de la VM. Para volver al escenario inicial, eliminar el HPA antes de escalar manualmente a una réplica. El port-forward selecciona un Pod y no sirve como prueba de balanceo entre réplicas; usar el Service desde dentro del clúster.

### 10.3 Escalabilidad vertical

Consiste en ajustar CPU y memoria de un contenedor según métricas y eventos. Como ejemplo de laboratorio, aumentar frontend a requests de 100m CPU y 128 MiB RAM, límites de 500m CPU y 256 MiB RAM, previa comprobación de capacidad y configuración original. Es un valor propuesto, no una medición ni un ajuste ya aplicado.

```bash
kubectl get deployment frontend -o jsonpath='{.spec.template.spec.containers[*].resources}'
kubectl set resources deployment/frontend --containers=server --requests=cpu=100m,memory=128Mi --limits=cpu=500m,memory=256Mi
kubectl rollout status deployment/frontend
kubectl top pods -l app=frontend
```

Confirmar el nombre del contenedor antes de ejecutar. El cambio genera un rollout. No se ha instalado VPA; se demuestra escalabilidad vertical manual. Si se usa HPA por CPU, ajustar requests altera su referencia de utilización y se deben reevaluar sus umbrales.

### 10.4 Scheduling y distribución entre Workers

El scheduler asigna Pods según recursos solicitados, restricciones y disponibilidad. El Control Plane se reserva mediante taint NoSchedule; los Workers reciben las cargas de negocio. Para mejorar la distribución del frontend, incorporar en el manifiesto original del Deployment, bajo `spec.template.spec`:

```yaml
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: ScheduleAnyway
    labelSelector:
      matchLabels:
        app: frontend
```

Aplicar el manifiesto actualizado y verificar `kubectl get pods -l app=frontend -o wide`. ScheduleAnyway favorece la distribución, pero no la garantiza si faltan recursos. Una política estricta DoNotSchedule puede dejar Pods pendientes. El diseño no supone alta disponibilidad física: los dos Workers comparten la misma VM.

### 10.5 Evidencias de aceptación

| Capacidad | Evidencia requerida | Estado |
|---|---|---|
| Dimensionamiento | Allocatable, requests/limits, métricas | Diseño documentado; medición pendiente |
| Tráfico | Usuarios, RPS, volumen y latencia medidos | Estimación documentada; prueba pendiente |
| Modelo cloud | Justificación de Minikube y límites | Documentado |
| Monitoreo | Metrics Server y capturas de CPU/RAM | Procedimiento documentado; validar ejecución |
| Estado de aplicación | Redis y flujo del carrito | Componente desplegado; verificar datos |
| Almacenamiento | Redis y volumen temporal | Efímero por diseño; verificar manifiesto |
| Escalabilidad horizontal | Réplicas y HPA bajo carga | Procedimiento; prueba pendiente |
| Escalabilidad vertical | Recursos antes/después y métricas | Procedimiento; prueba pendiente |
| Scheduling | Pods por Worker y restricciones | Multinodo desplegado; distribución de réplicas pendiente |

## 11. Operación y resolución de incidencias

### Nodos NotReady / CNI uninitialized

```bash
kubectl describe node minikube-m02
kubectl get ds -A
kubectl get pods -n kube-system -o wide
minikube ssh -n minikube-m02 -- 'sudo ls -la /etc/cni/net.d/'
```

La incidencia inicial se observó al agregar Workers a un clúster de un nodo sin CNI multinodo adecuado. La recreación con `--nodes=3 --cni=calico` permitió desplegar Calico en los tres nodos. Recrear un clúster elimina sus recursos; guardar previamente manifiestos y datos necesarios.

### CrashLoopBackOff / probes

```bash
kubectl logs deployment/recommendationservice --previous -n default
kubectl describe pod -l app=recommendationservice -n default
kubectl get events -n default --sort-by='.lastTimestamp' | tail -30
free -h
docker stats --no-stream
```

Distinguir timeouts de probes, errores de aplicación y OOMKilled. Un código 137 por sí solo no demuestra falta de memoria. Si los timeouts continúan, revisar conectividad entre kubelet y Pod, CPU y saturación de la VM.

### Detener, iniciar y eliminar

```bash
minikube stop
minikube start
kubectl get nodes
kubectl get pods -A
```

Cloud Shell utiliza una VM temporal; no se garantiza conservar los contenedores ni el clúster al cerrar la sesión. Conservar manifiestos y documentación en `$HOME` o en un repositorio Git. Los manifiestos no son un respaldo de los datos de Redis.

Para eliminar el clúster definitivamente (destructivo):

```bash
minikube delete
```

## 12. Seguridad, disponibilidad y observabilidad

- ServiceAccounts por workload según los manifiestos de la aplicación.
- Acceso externo temporal a través de Cloud Shell, sin publicar directamente los servicios internos.
- Calico habilita la implementación de NetworkPolicies; no se afirma que existan políticas restrictivas desplegadas.
- Las probes permiten detectar fallos y retirar Pods no disponibles de los endpoints.
- Logs y eventos mediante kubectl; no se ha implementado una plataforma centralizada de observabilidad.
- No se afirma cifrado mTLS interno, gestión externa de secretos, respaldo de Redis o alta disponibilidad productiva.

## 13. Evolución propuesta (TO-BE)

| Capacidad | AS-IS: laboratorio | TO-BE: propuesta productiva |
|---|---|---|
| Orquestación | Minikube | GKE Autopilot o Standard regional |
| Disponibilidad | Una VM compartida | Distribución entre zonas y réplicas |
| Exposición | Port-forward | Gateway/Ingress y balanceador HTTPS |
| Seguridad | ServiceAccounts y CNI | Workload Identity Federation, políticas de red y Cloud Armor según diseño |
| Datos | Redis en Kubernetes | Memorystore compatible y estrategia de persistencia |
| Escalamiento | Manual | HPA y capacidad de infraestructura gestionada |
| Observabilidad | Logs y eventos locales | Cloud Logging y Cloud Monitoring |
| Secretos | Según manifiestos | Secret Manager e integración segura |
| IaC | Comandos y YAML | Terraform y GitOps |

![Arquitectura objetivo](docs/arquitectura/05-arquitectura-objetivo.png)

**Figura 5.** Vista conceptual TO-BE. Las zonas ilustran la distribución de cargas; el número efectivo de zonas, réplicas y servicios se determinará en el diseño productivo. Los componentes mostrados no han sido aprovisionados en el laboratorio.

La arquitectura objetivo es una propuesta, no una implementación realizada. Requiere evaluación de costos, seguridad, compatibilidad y requisitos de disponibilidad.

## 14. Estructura sugerida del repositorio

```text
online-boutique/
├── README.md
├── LICENSE
├── src/                       # Código fuente y Dockerfiles
├── release/
│   └── deploy.yaml
├── docs/
│   ├── arquitectura/          # Diagramas PNG y SVG
│   ├── img/                   # Vista de la aplicación
│   └── evidencias/
└── .gitignore
```

Agregar como evidencias capturas de los tres nodos Ready, Pods de Calico, Deployments disponibles, acceso al frontend, carrito y checkout. No incluir tokens, credenciales ni archivos kubeconfig en Git. Esta estructura es una recomendación; este paquete de documentación no reemplaza los manifiestos ni el código fuente del repositorio.

## 15. Referencias

- [Google Online Boutique v0.10.7](https://github.com/GoogleCloudPlatform/microservices-demo/tree/v0.10.7)
- [Minikube: clúster multinodo](https://minikube.sigs.k8s.io/docs/tutorials/multi_node/)
- [Kubernetes: sondas de salud](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/)
- [Kubernetes: port-forward](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_port-forward/)
- [Google Cloud Shell](https://cloud.google.com/shell/docs)
- [Calico](https://docs.tigera.io/calico/latest/about/)
- [Kubernetes: HPA](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- [Kubernetes: distribución topológica](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/)
- [Kubernetes: volúmenes persistentes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)
- [Redis: persistencia](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/)

## 16. Conclusión

La solución demuestra el despliegue y la operación de una aplicación cloud-native distribuida mediante Kubernetes multinodo, incluyendo conectividad, descubrimiento de servicios, acceso web y recuperación de contenedores. Su valor es académico y experimental; una implementación productiva requiere infraestructura persistente, dominios de fallo independientes, seguridad, observabilidad y continuidad operativa formalmente diseñadas.
