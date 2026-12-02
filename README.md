# Online Boutique | Arquitectura Cloud-Native sobre Kubernetes

![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.35.1-326CE5?logo=kubernetes&logoColor=white) ![Minikube](https://img.shields.io/badge/Minikube-Multinode-326CE5) ![Google Cloud](https://img.shields.io/badge/Google_Cloud-Cloud_Shell-4285F4?logo=googlecloud&logoColor=white) ![Calico](https://img.shields.io/badge/CNI-Calico-F58220) ![Online Boutique](https://img.shields.io/badge/Online_Boutique-v0.10.7-34A853)

**Proyecto final — Servicios Cloud**  
Diseño e implementación de una arquitectura distribuida de microservicios sobre Kubernetes multinodo en Google Cloud Platform.

## 1. Descripción del proyecto

Para el proyecto final del curso de Servicios Cloud elegimos Online Boutique, una tienda virtual de código abierto desarrollada por Google. La aplicación permite consultar productos, agregarlos al carrito y simular una compra. Nos interesó trabajar con ella porque sus funciones están separadas en microservicios y podemos observar cómo se comunican dentro de Kubernetes.

El despliegue se realizó con Minikube en Google Cloud Shell. Trabajamos con tres nodos para distribuir los servicios y realizar pruebas sin tener que contratar un clúster GKE. Se trata de un ambiente de laboratorio, no de una tienda en producción.

## 2. Objetivos

- Crear un clúster Kubernetes con un nodo de control y dos Workers.
- Desplegar los 12 componentes de Online Boutique v0.10.7.
- Configurar la comunicación entre nodos con Calico y la resolución de nombres con CoreDNS.
- Acceder a la tienda desde el navegador mediante port-forward.
- Evaluar el consumo de recursos, la distribución de Pods y la recuperación de los servicios ante fallos.

### 2.1 Vista de la aplicación

| Página principal | Pantalla de checkout |
| :---: | :---: |
| ![Página principal](docs/img/online-boutique-frontend-1.png) | ![Checkout](https://raw.githubusercontent.com/GoogleCloudPlatform/microservices-demo/main/docs/img/online-boutique-frontend-2.png) |

*Imágenes de referencia de Online Boutique, proyecto de Google Cloud.*

## 3. Arquitectura de infraestructura (HLD)

![Infraestructura](docs/arquitectura/01-infraestructura.png)

**Figura 1.** Los tres nodos de Minikube se ejecutan como contenedores en una misma VM. El nodo de control administra el clúster y los Workers alojan las aplicaciones. La ubicación de los Pods en el diagrama es referencial. El port-forward conecta con un Pod del frontend; no funciona como balanceador de carga.

## 4. Arquitectura de aplicaciones

![Microservicios](docs/arquitectura/02-microservicios.png)

**Figura 2.** Los servicios se comunican principalmente mediante gRPC. El frontend recibe las solicitudes de los usuarios y el generador de carga permite simular visitas a la tienda.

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

Los puertos de la tabla corresponden a la configuración estándar de Online Boutique. Se pueden comprobar con `kubectl get svc -n default`. Emailservice recibe las solicitudes del Service en el puerto 5000 y escucha en el 8080 dentro del contenedor.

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

**Figura 3.** Calico permite la comunicación entre Pods de distintos nodos y CoreDNS resuelve los nombres de los Services. Las políticas de red restrictivas no forman parte de la configuración comprobada.

### 5.2 Dimensionamiento de cómputo y almacenamiento (Unidad 1)

Para dimensionar el laboratorio tomamos como referencia 2 vCPU y 1800 MiB de RAM por nodo, lo que da un total nominal de 6 vCPU y 5400 MiB. Como los tres nodos comparten la VM de Cloud Shell, estos recursos no son independientes. Antes de aumentar las réplicas debemos revisar la capacidad disponible y el consumo de los Pods. Consideramos un margen de 20 % como referencia para las pruebas.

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

Para estimar el tráfico tomamos como ejemplo 10 usuarios conectados al mismo tiempo, con dos solicitudes HTTP por segundo y una respuesta promedio de 50 KiB. No incluimos el tráfico gRPC interno ni la sobrecarga de TLS en este cálculo.

| Escenario | Usuarios | Solicitudes/s | Tráfico de respuestas | Volumen en 1 hora |
|---|---:|---:|---:|---:|
| Normal | 5 | 10 | 4.096 Mbps | 1.72 GiB |
| Referencia | 10 | 20 | 8.192 Mbps | 3.43 GiB |
| Pico | 20 | 40 | 16.384 Mbps | 6.87 GiB |

Fórmula: Mbps = solicitudes/s × bytes por respuesta × 8 / 1 000 000. Estos valores son estimados; para conocer el tráfico real podemos realizar una prueba con el generador de carga y comparar los resultados con métricas de red.

### 5.4 Modelo de servicio cloud y estrategia de virtualización

Elegimos Google Cloud Shell porque nos permite trabajar con Kubernetes sin contratar máquinas virtuales dedicadas ni pagar por un clúster GKE para las pruebas del curso. Google administra la VM y nosotros configuramos Minikube, Docker y los servicios de la aplicación. El modelo se aproxima a IaaS autogestionado para fines académicos, aunque Cloud Shell no es una VM IaaS contratada directamente. Tampoco estamos utilizando una nube híbrida.

Minikube nos permite practicar con los mismos tipos de recursos de Kubernetes que podríamos usar en GKE. La principal limitación es que los tres nodos dependen de una sola VM, por lo que una falla de esa máquina afectaría a todo el clúster.

### 5.5 Estado de la aplicación y estrategia de persistencia

La tienda necesita recordar los productos que el usuario agrega al carrito. Para ello utiliza Redis, que mantiene el estado de la compra entre solicitudes. Por otro lado, los microservicios de negocio son principalmente stateless y pueden recrearse o aumentar sus réplicas sin guardar los datos del carrito dentro de sus propios contenedores.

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

Para este proyecto decidimos mantener Redis con almacenamiento efímero porque solo manejamos datos de prueba. El volumen `emptyDir` del manifiesto estándar existe mientras exista el Pod, por lo que al recrearlo se pueden perder los productos del carrito. Redis es stateful por los datos que administra, aunque se despliegue mediante un Deployment y no un StatefulSet.

Si la tienda tuviera clientes reales, sería necesario evaluar un PVC, persistencia RDB/AOF, replicación y respaldos externos. Para las pruebas actuales no hemos implementado almacenamiento cloud permanente. Un StatefulSet por sí solo tampoco asegura la persistencia ni replica los datos.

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

**Figura 4.** Recorrido de una solicitud desde el navegador hasta los servicios que gestionan el carrito.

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

Para revisar el uso de CPU y memoria utilizaremos Metrics Server. Lo elegimos porque es un complemento ligero de Minikube y nos permite trabajar con HPA sin agregar inicialmente una plataforma de monitoreo más pesada.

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

Durante las pruebas podemos comparar el consumo antes y después de generar tráfico. Metrics Server muestra métricas recientes de CPU y memoria, pero no almacena un historial ni mide el tráfico de red o el disco. Para ello se podría complementar con Prometheus y Grafana. `df -h` permite revisar el disco de la VM.

### 10.2 Escalabilidad horizontal (Unidad 2)

Empezaremos aumentando el frontend de una a dos réplicas y revisando en qué nodos se ejecutan. Después podemos probar el escalamiento automático con HPA. Redis no se debe escalar de la misma manera, porque crear instancias independientes no replica los datos del carrito.

```bash
minikube addons enable metrics-server
kubectl top nodes
kubectl top pods -n default
kubectl scale deployment frontend --replicas=2
kubectl rollout status deployment/frontend
kubectl get pods -l app=frontend -o wide
```

Para la prueba automática usaremos un mínimo de 2 réplicas, un máximo de 4 y un objetivo de CPU del 70 % respecto a los requests. Primero debemos comprobar que Metrics Server responde y que el Deployment tiene requests de CPU definidos.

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

Para probar el HPA aumentaremos el tráfico con el generador de carga y revisaremos el consumo de CPU y el número de réplicas. El máximo depende de los recursos de Cloud Shell. Si queremos regresar a una réplica, primero eliminamos el HPA. Para probar el balanceo debemos acceder al Service desde el clúster, ya que port-forward selecciona un solo Pod.

### 10.3 Escalabilidad vertical

También podemos aumentar los recursos de un contenedor en lugar de crear más réplicas. Como ejemplo, planteamos configurar el frontend con 100m de CPU y 128 MiB de memoria como requests, y 500m de CPU y 256 MiB como límites. Antes de aplicar el cambio revisaremos los valores actuales y la capacidad del clúster.

```bash
kubectl get deployment frontend -o jsonpath='{.spec.template.spec.containers[*].resources}'
kubectl set resources deployment/frontend --containers=server --requests=cpu=100m,memory=128Mi --limits=cpu=500m,memory=256Mi
kubectl rollout status deployment/frontend
kubectl top pods -l app=frontend
```

Antes de ejecutar el comando, comprobar que el contenedor se llama `server`. El cambio recrea los Pods. Para este laboratorio planteamos un ajuste manual, sin instalar VPA. Si el HPA está activo, cambiar los requests de CPU también modifica la referencia que utiliza para calcular el porcentaje de consumo.

### 10.4 Scheduling y distribución entre Workers

Kubernetes decide dónde ejecutar cada Pod según los recursos solicitados y las restricciones de los nodos. Reservamos el nodo de control para la administración mediante un taint NoSchedule. Para favorecer que las réplicas del frontend queden en distintos Workers podemos añadir lo siguiente en `spec.template.spec` del Deployment:

```yaml
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: ScheduleAnyway
    labelSelector:
      matchLabels:
        app: frontend
```

Después de aplicar el manifiesto, podemos revisar la ubicación de las réplicas con `kubectl get pods -l app=frontend -o wide`. La opción ScheduleAnyway favorece la distribución, pero permite ejecutar Pods en el mismo nodo si no hay recursos suficientes en el otro.

### 10.5 Evidencias de las pruebas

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

Al agregar los Workers al primer clúster encontramos el error `NetworkPluginNotReady`. El problema se resolvió al recrear Minikube con tres nodos y Calico. Si se necesita repetir este procedimiento, primero se deben guardar los manifiestos y los datos necesarios, porque eliminar el clúster borra sus recursos.

### CrashLoopBackOff / probes

```bash
kubectl logs deployment/recommendationservice --previous -n default
kubectl describe pod -l app=recommendationservice -n default
kubectl get events -n default --sort-by='.lastTimestamp' | tail -30
free -h
docker stats --no-stream
```

Durante el despliegue, emailservice y recommendationservice presentaron reinicios debido a que las sondas gRPC agotaban el tiempo de espera de un segundo. Para revisar un problema similar podemos consultar los eventos y los logs anteriores. El código 137 no siempre indica falta de memoria; en este caso los eventos mostraron fallos de livenessProbe.

### Detener, iniciar y eliminar

```bash
minikube stop
minikube start
kubectl get nodes
kubectl get pods -A
```

Podemos detener Minikube y volver a iniciarlo mientras la VM siga disponible. Cloud Shell puede eliminar esa VM al terminar la sesión, por eso guardamos los manifiestos y la documentación en GitHub. Estos archivos permiten reconstruir el entorno, pero no recuperan los datos del carrito.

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

## 13. Posible implementación en GKE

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

**Figura 5.** Propuesta de una futura implementación en GKE con distribución entre zonas. Los componentes del diagrama no forman parte del laboratorio actual.

Antes de llevar la aplicación a producción sería necesario revisar los costos, la seguridad y los requisitos de disponibilidad.

## 14. Organización del repositorio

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

En `docs/evidencias` podemos guardar las capturas de los nodos, los Pods, Calico y las pruebas de compra. No debemos subir credenciales, tokens ni kubeconfig al repositorio.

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

Con este proyecto pudimos trabajar con una aplicación distribuida en Kubernetes y conocer cómo se conectan sus servicios. Minikube nos permitió realizar las pruebas sin contratar infraestructura dedicada. También identificamos problemas de red y de sondas de salud durante el despliegue. Las pruebas de monitoreo y escalabilidad descritas permiten continuar la evaluación del laboratorio. Para una tienda en producción necesitaríamos una infraestructura independiente por nodo, almacenamiento persistente y medidas adicionales de seguridad y recuperación.
