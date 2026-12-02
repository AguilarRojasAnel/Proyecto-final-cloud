# Online Boutique | Arquitectura Cloud-Native sobre Kubernetes

![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.35.1-326CE5?logo=kubernetes&logoColor=white) ![Minikube](https://img.shields.io/badge/Minikube-Multinode-326CE5) ![Google Cloud](https://img.shields.io/badge/Google_Cloud-Cloud_Shell-4285F4?logo=googlecloud&logoColor=white) ![Calico](https://img.shields.io/badge/CNI-Calico-F58220) ![Online Boutique](https://img.shields.io/badge/Online_Boutique-v0.10.7-34A853)

**Proyecto final — Servicios Cloud**  
Diseño e implementación de una arquitectura distribuida de microservicios sobre Kubernetes multinodo en Google Cloud Platform.

## 1. Descripción del proyecto

Elegimos Online Boutique, una tienda virtual de código abierto desarrollada por Google. La aplicación permite consultar productos, agregarlos al carrito y simular una compra. Cada función de la tienda está separada en un microservicio, lo que nos permite trabajar con varios servicios dentro de Kubernetes y revisar cómo se comunican entre ellos.

Desplegamos la aplicación en Minikube desde Google Cloud Shell. Creamos un nodo de control y dos Workers para distribuir los servicios y hacer pruebas sin asumir el costo de un clúster GKE.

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

**Figura 1.** Los tres nodos se ejecutan como contenedores Docker dentro de la misma máquina virtual de Cloud Shell. El Control Plane administra el clúster y los Workers ejecutan los microservicios. La distribución de Pods puede cambiar según el scheduler. Para acceder al frontend usamos port-forward, que conecta con un solo Pod.

## 4. Arquitectura de aplicaciones

![Microservicios](docs/arquitectura/02-microservicios.png)

**Figura 2.** El usuario ingresa por el frontend, que consulta los demás microservicios mediante gRPC. El loadgenerator simula visitas y operaciones dentro de la tienda.

### 4.1 Componentes funcionales

Los microservicios se comunican mediante gRPC. Las definiciones de Protocol Buffers (`.proto`), que describen los mensajes y las operaciones de cada servicio, se encuentran en el [directorio `./protos` del proyecto original](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/protos).

| Servicio | Lenguaje | Descripción | Puerto del Service |
|---|---|---|---:|
| [frontend](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/frontend) | Go | Expone un servidor HTTP que muestra la tienda. No requiere registro ni inicio de sesión y genera automáticamente un identificador de sesión para cada usuario. | 80 |
| [cartservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/cartservice) | C# | Guarda los productos del carrito de compras del usuario en Redis y permite recuperarlos cuando se necesitan. | 7070 |
| [productcatalogservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/productcatalogservice) | Go | Obtiene la lista de productos desde un archivo JSON. Permite buscar productos y consultar la información individual de cada uno. | 3550 |
| [currencyservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/currencyservice) | Node.js | Convierte importes entre distintas monedas utilizando tasas del Banco Central Europeo. Es el servicio que recibe más solicitudes por segundo según la descripción original. | 7000 |
| [paymentservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/paymentservice) | Node.js | Simula el cobro con tarjeta por el importe indicado y devuelve un identificador de transacción. | 50051 |
| [shippingservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/shippingservice) | Go | Calcula el costo de envío según los productos del carrito y simula el despacho a la dirección indicada. | 50051 |
| [emailservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/emailservice) | Python | Simula el envío de un correo electrónico al usuario para confirmar su pedido. | 5000 |
| [checkoutservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/checkoutservice) | Go | Recupera los productos del carrito, prepara el pedido y coordina el pago, el envío y la notificación por correo. | 5050 |
| [recommendationservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/recommendationservice) | Python | Recomienda otros productos teniendo en cuenta los artículos que el usuario tiene en su carrito. | 8080 |
| [adservice](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/adservice) | Java | Muestra anuncios de texto relacionados con las palabras de contexto que recibe. | 9555 |
| [loadgenerator](https://github.com/GoogleCloudPlatform/microservices-demo/blob/main/src/loadgenerator) | Python / Locust | Envía solicitudes continuamente al frontend para simular el comportamiento de usuarios que navegan y realizan compras en la tienda. | No requiere Service |
| redis-cart | Redis | Almacena en memoria los datos del carrito de compras. | 6379 |

*Fuente: descripción de los servicios de Online Boutique, adaptada al español.*

Los puertos se pueden consultar con `kubectl get svc -n default`. En emailservice, el Service utiliza el puerto 5000 y dirige las solicitudes al puerto 8080 del contenedor.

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
| Workloads | 12 Deployments |
| Health checks | Liveness y Readiness Probes |
| Identidad de workloads | ServiceAccounts |
| Acceso | Web Preview + port-forward TCP 8080 |
| Almacenamiento | Redis en memoria con almacenamiento efímero |

### 5.1 Vista de conectividad y descubrimiento de servicios

![Networking](docs/arquitectura/03-networking.png)

**Figura 3.** Usamos Calico para conectar los Pods de los distintos nodos y CoreDNS para que los servicios puedan comunicarse por nombre. No hemos validado reglas de NetworkPolicy que restrinjan estas conexiones.

### 5.2 Recursos de CPU, memoria y almacenamiento

La configuración que usamos como referencia para crear Minikube es de 2 vCPU y 1800 MiB de RAM por nodo. En total son 6 vCPU y 5400 MiB configurados, pero los tres nodos comparten los recursos de Cloud Shell. Por eso, antes de aumentar las réplicas revisamos la memoria y CPU disponibles en la máquina. Para las pruebas consideramos dejar un 20 % de recursos libres.

| Recurso | Criterio de diseño | Validación |
|---|---|---|
| CPU | Requests por contenedor y capacidad para picos; 2 vCPU por nodo como referencia | `kubectl top nodes` y `kubectl top pods` |
| RAM | 1800 MiB por nodo como referencia; revisar límites y reinicios | Métricas y eventos OOMKilled |
| Disco | Imágenes, logs y datos temporales; almacenamiento efímero de Redis | `df -h`, `kubectl get pv,pvc` |
| Red | Tráfico HTTP externo y gRPC interno; estimación de tráfico | Prueba de carga y métricas de red |

```bash
free -h
nproc
df -h
kubectl get nodes -o custom-columns='NODE:.metadata.name,CPU:.status.allocatable.cpu,MEMORY:.status.allocatable.memory'
kubectl get pods -n default -o custom-columns='POD:.metadata.name,CPU_REQ:.spec.containers[*].resources.requests.cpu,RAM_REQ:.spec.containers[*].resources.requests.memory,CPU_LIM:.spec.containers[*].resources.limits.cpu,RAM_LIM:.spec.containers[*].resources.limits.memory'
```

### 5.3 Estimación de tráfico de red

Para calcular el tráfico usamos tres escenarios de 5, 10 y 20 usuarios. Suponemos que cada usuario realiza dos solicitudes HTTP por segundo y que cada respuesta pesa 50 KiB en promedio. El cálculo solo considera las respuestas HTTP, sin sumar el tráfico gRPC interno ni TLS.

| Escenario | Usuarios | Solicitudes/s | Tráfico de respuestas | Volumen en 1 hora |
|---|---:|---:|---:|---:|
| Normal | 5 | 10 | 4.096 Mbps | 1.72 GiB |
| Referencia | 10 | 20 | 8.192 Mbps | 3.43 GiB |
| Pico | 20 | 40 | 16.384 Mbps | 6.87 GiB |

Fórmula: Mbps = solicitudes/s × bytes por respuesta × 8 / 1 000 000. Los resultados son estimaciones. Para comprobarlos podemos generar tráfico con loadgenerator y medir el uso de la red.

### 5.4 Modelo de servicio cloud y estrategia de virtualización

Elegimos Minikube en Google Cloud Shell principalmente por el costo y la facilidad para levantar el clúster. Google administra la máquina virtual de Cloud Shell, mientras que nosotros configuramos Docker, Kubernetes y el despliegue de la aplicación. La forma de administrar Kubernetes es similar a un modelo IaaS, aunque no contratamos una VM de Compute Engine ni un servicio administrado como GKE. No utilizamos una nube híbrida.

Con Minikube podemos utilizar los mismos manifiestos de Kubernetes que usaríamos en GKE. La diferencia es que los tres nodos dependen de una sola máquina virtual. Si esa máquina falla, se afecta todo el clúster.

### 5.5 Estado de la aplicación y estrategia de persistencia

Redis guarda los productos que el usuario agrega al carrito. Los demás microservicios son principalmente stateless, ya que no necesitan guardar los datos del carrito en sus propios contenedores. Esto permite recrear los Pods o aumentar sus réplicas sin depender de los datos locales de cada instancia.

| Capa | Tipo | Estrategia |
|---|---|---|
| Frontend y servicios de negocio | Principalmente stateless | Réplicas independientes y Services |
| Redis Cart | Stateful | Una instancia con almacenamiento efímero, sin PVC |
| Manifiestos y documentación | Configuración declarativa | GitHub y archivos en HOME |

Para revisar cómo está configurado el almacenamiento de Redis:

```bash
kubectl get deployment redis-cart -o yaml
kubectl get storageclass,pv,pvc
kubectl exec deployment/redis-cart -- redis-cli CONFIG GET save
kubectl exec deployment/redis-cart -- redis-cli CONFIG GET appendonly
```

Mantenemos Redis con almacenamiento efímero porque los datos del carrito son temporales y no necesitamos conservarlos después de las pruebas. El volumen `emptyDir` del manifiesto estándar se elimina junto con el Pod, por lo que podemos perder los productos guardados si Kubernetes lo reemplaza. Redis es un servicio stateful, aunque está desplegado como Deployment y no como StatefulSet.

Por ahora no utilizamos almacenamiento cloud permanente. Si necesitáramos conservar los carritos, tendríamos que configurar un PVC y la persistencia de Redis mediante RDB o AOF, además de evaluar la replicación y los backups. Cambiar a StatefulSet no sería suficiente por sí solo.

## 6. Prerrequisitos

- Cuenta de Google Cloud y acceso a Cloud Shell.
- Docker, kubectl, Minikube, Helm y curl disponibles.
- Recursos suficientes para tres nodos y los microservicios.

```bash
docker version
kubectl version --client
minikube version
helm version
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

Podemos guardar la versión de Minikube utilizada para repetir el despliegue con la misma configuración.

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

Ajustamos la CPU y memoria según los recursos disponibles en Cloud Shell, ya que los tres nodos comparten la misma máquina virtual.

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

Con el taint `NoSchedule` evitamos que se asignen nuevos Pods de aplicación al Control Plane si no tienen la toleration correspondiente. Los Pods que ya se están ejecutando no se eliminan.

### 7.1 Script de aprovisionamiento

Para no repetir los comandos cada vez que levantamos el ambiente, incluimos [`scripts/provision.sh`](scripts/provision.sh). El script comprueba las herramientas, inicia Minikube con tres nodos y Calico, configura los roles, despliega Online Boutique, habilita Metrics Server e instala Prometheus y Grafana con Helm. Al finalizar revisa los recursos del clúster.

```bash
bash scripts/provision.sh
```

Debe ejecutarse desde el repositorio en Cloud Shell. Requiere que Docker, Minikube, kubectl y Helm estén instalados y que exista `release/deploy.yaml`. Está pensado para un ambiente nuevo o un perfil Minikube compatible; no elimina clústeres ni datos. Si el perfil existente tiene otra configuración, debemos revisarlo antes de ejecutarlo.

## 8. Despliegue de Online Boutique

### 8.1 Contenedorización y Dockerfiles

El código fuente y los Dockerfiles de los microservicios se encuentran en el directorio [`src/`](./src/). Cada servicio tiene su propia carpeta, donde se puede consultar su código y la configuración del contenedor.

Para listar las rutas de los Dockerfiles desde la raíz del repositorio:

```bash
find src -type f -name Dockerfile
```

### 8.2 Aplicación del manifiesto

Desde la raíz del repositorio desplegamos los microservicios con `release/deploy.yaml`. En este archivo deben estar incluidos los tiempos de las probes de emailservice y recommendationservice para evitar los reinicios que encontramos durante el despliegue.

```bash
kubectl apply -n default -f release/deploy.yaml
kubectl get deployments,pods,svc -n default
```

## 9. Acceso a la aplicación

```bash
kubectl get svc frontend -n default
kubectl port-forward svc/frontend 8080:80 --address=127.0.0.1 -n default
```

En Google Cloud Shell seleccionamos **Vista previa web → Puerto 8080**. Si no podemos acceder, usamos `--address=0.0.0.0` para que el port-forward escuche en todas las interfaces de Cloud Shell.

Desde otra terminal:

```bash
curl -I http://127.0.0.1:8080
```

![Flujo acceso](docs/arquitectura/04-flujo-acceso.png)

**Figura 4.** Recorrido de una solicitud desde el navegador hasta los servicios que gestionan el carrito.

La tienda estará disponible mientras se mantenga el port-forward activo y la sesión de Cloud Shell. No cuenta con una IP pública permanente. Para cerrar el acceso usamos `Ctrl+C`.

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

### 10.1 Monitoreo y métricas de Kubernetes

Para revisar el consumo de CPU y memoria podemos habilitar Metrics Server desde Minikube. Elegimos esta opción porque también permite utilizar HPA y consume menos recursos que instalar una plataforma completa de monitoreo.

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

Con `kubectl top` podemos comparar el consumo de los Pods antes y después de generar tráfico. Metrics Server muestra el uso reciente de CPU y memoria. Para consultar el espacio en disco usamos `df -h`. Para guardar métricas históricas y revisar el tráfico de red, el script instala Prometheus y Grafana.

#### Dashboard con Prometheus y Grafana

Usamos Metrics Server para consultar CPU y memoria con `kubectl top` y para el HPA. Prometheus recoge métricas de los nodos, contenedores y objetos de Kubernetes, mientras que Grafana permite verlas en gráficos. Así podemos comparar el consumo de recursos antes y después de una prueba de carga y revisar los reinicios de los Pods. Los logs se consultan con `kubectl logs`.

El script de aprovisionamiento incluye la instalación del monitoreo. Si queremos instalarlo por separado, desde la raíz del repositorio ejecutamos:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --kube-context minikube -n monitoring --create-namespace \
  --version 94.4.0 -f monitoring/values.yaml --wait --timeout 15m
kubectl --context=minikube get pods,svc -n monitoring
```

En `monitoring/values.yaml` limitamos la retención de Prometheus a 24 horas y 500 MB, desactivamos Alertmanager y algunos recolectores del plano de control que no necesitamos para estas pruebas. Grafana no utiliza un volumen persistente. Las métricas y los cambios locales de los dashboards pueden perderse al recrear sus Pods. Los límites de recursos son valores iniciales que debemos revisar según el consumo de la VM.

Para acceder a Grafana:

```bash
kubectl --context=minikube -n monitoring port-forward svc/monitoring-grafana 3000:80
```

Abrimos Vista previa web en el puerto 3000. El usuario predeterminado es `admin`; podemos consultar la contraseña generada desde otra terminal:

```bash
kubectl --context=minikube -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

No guardamos la contraseña en GitHub. En Grafana podemos buscar los dashboards Kubernetes / Compute Resources para revisar CPU, memoria y red por nodo, namespace o Pod. También podemos consultar el uso de disco desde los dashboards de nodos.

Para acceder a Prometheus desde otra terminal:

```bash
kubectl --context=minikube -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
```

Abrimos Vista previa web en el puerto 9090 y revisamos los targets y la consulta `up` para comprobar qué componentes entregan métricas. Algunos endpoints del plano de control pueden no estar disponibles en Minikube.

La instalación está incluida en el script, pero todavía debemos comprobar su funcionamiento en Cloud Shell. Si faltan recursos, revisamos `kubectl describe pod`, `kubectl top nodes` y la capacidad de la VM antes de aumentar los límites.

### 10.2 Escalabilidad horizontal

Para probar la escalabilidad horizontal podemos aumentar el frontend de una a dos réplicas y revisar en qué Worker se ejecuta cada una. También podemos configurar HPA para que Kubernetes ajuste la cantidad de réplicas según el uso de CPU. En Redis no aplicamos el mismo procedimiento, porque dos instancias independientes no comparten los datos del carrito.

```bash
minikube addons enable metrics-server
kubectl top nodes
kubectl top pods -n default
kubectl scale deployment frontend --replicas=2
kubectl rollout status deployment/frontend
kubectl get pods -l app=frontend -o wide
```

La configuración propuesta para HPA tiene un mínimo de 2 réplicas, un máximo de 4 y un objetivo de CPU del 70 % respecto al request. Antes de aplicarla debemos comprobar que Metrics Server funciona y que el frontend tiene un request de CPU configurado.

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

La prueba consiste en aumentar el tráfico con loadgenerator y revisar si HPA crea más réplicas. La cantidad de Pods que pueden ejecutarse depende de los recursos disponibles. Si queremos volver a una sola réplica, primero eliminamos el HPA. Para comprobar el balanceo ingresamos al Service desde el clúster, porque el port-forward solo conecta con un Pod.

### 10.3 Escalabilidad vertical

Otra forma de escalar es aumentar la CPU y memoria de los contenedores. Para el frontend proponemos probar con requests de 100m de CPU y 128 MiB de memoria, y límites de 500m y 256 MiB. Antes del cambio revisamos cuánto consume el servicio y qué recursos tiene asignados.

```bash
kubectl get deployment frontend -o jsonpath='{.spec.template.spec.containers[*].resources}'
kubectl set resources deployment/frontend --containers=server --requests=cpu=100m,memory=128Mi --limits=cpu=500m,memory=256Mi
kubectl rollout status deployment/frontend
kubectl top pods -l app=frontend
```

Antes de ejecutar el comando verificamos que el contenedor se llama `server`. Kubernetes reemplazará los Pods con los nuevos recursos. Haremos este ajuste de forma manual, sin instalar VPA. Si HPA está activo, debemos tener en cuenta que el nuevo request de CPU cambia el cálculo del porcentaje de utilización.

### 10.4 Scheduling y distribución entre Workers

Kube-scheduler decide en qué nodo ejecutar cada Pod según los recursos disponibles y las restricciones configuradas. Con el taint `NoSchedule` reservamos el Control Plane para la administración. Para distribuir mejor las réplicas del frontend entre ambos Workers podemos agregar esta configuración en `spec.template.spec` del Deployment:

```yaml
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: kubernetes.io/hostname
    whenUnsatisfiable: ScheduleAnyway
    labelSelector:
      matchLabels:
        app: frontend
```

Después de aplicar el manifiesto revisamos la ubicación de las réplicas con `kubectl get pods -l app=frontend -o wide`. Con `ScheduleAnyway`, Kubernetes intenta repartir los Pods entre los nodos, pero puede colocarlos en el mismo Worker si no hay capacidad suficiente en el otro.


## 11. Seguridad, disponibilidad y observabilidad

- ServiceAccounts por workload según los manifiestos de la aplicación.
- Acceso externo temporal a través de Cloud Shell, sin publicar directamente los servicios internos.
- Calico proporciona la conectividad entre Pods y permite aplicar NetworkPolicies. Actualmente no hemos implementado ni probado políticas restrictivas.
- Las probes permiten detectar fallos y retirar Pods no disponibles de los endpoints.
- Consultamos los logs y eventos mediante kubectl, sin una plataforma centralizada.
- El despliegue no contempla mTLS interno, gestión externa de secretos ni backups de Redis. La disponibilidad depende de una sola VM.

### 11.1 Firewall y seguridad de red por capas

En este despliegue no configuramos un firewall independiente para cada contenedor ni reglas de firewall de una VPC propia. Minikube se ejecuta dentro de Cloud Shell, cuya infraestructura administra Google. El acceso a la tienda se realiza mediante port-forward y los servicios internos no se publican directamente en Internet.

Como buena práctica, la seguridad puede distribuirse entre diferentes capas. Las NetworkPolicies controlan la comunicación entre Pods dentro de Kubernetes, mientras que las reglas de firewall en la red superior (por ejemplo, una VPC de Google Cloud) restringen el tráfico hacia la infraestructura. Ambos mecanismos son complementarios; uno no reemplaza al otro.

| Capa | Control de seguridad | Estado |
|---|---|---|
| Contenedores | Puertos de aplicación y configuración de los workloads | Según los manifiestos |
| Kubernetes | Services y NetworkPolicies mediante Calico | Services desplegados; políticas propuestas |
| Infraestructura cloud | Firewall de VPC y segmentación de subredes | Propuesta para una infraestructura dedicada |
| Acceso web | Web Preview y port-forward | Utilizado en Cloud Shell |

Por ejemplo, una política de red podría permitir que solamente `cartservice` acceda a `redis-cart` por TCP 6379. En una futura implementación con VPC propia, complementaríamos este control con subredes privadas para los workloads y reglas de firewall que permitan únicamente el tráfico necesario. Estas medidas son propuestas de seguridad, no configuraciones que ya hayamos aplicado.

### 11.2 Plan de recuperación ante desastres (DRP)

Si Cloud Shell pierde la máquina virtual o el clúster deja de funcionar, podemos volver a levantar la tienda utilizando los archivos que tenemos en GitHub. El objetivo es recuperar el acceso a la aplicación, no conservar los carritos de las pruebas anteriores.

| Situación | Cómo recuperamos el servicio |
|---|---|
| Un contenedor falla | Kubernetes intenta reiniciarlo automáticamente. |
| Un Pod se elimina | El Deployment crea otro Pod. |
| Un Worker falla | Kubernetes puede reubicar los Pods si el otro nodo dispone de recursos. |
| Se pierde toda la VM | Volvemos a clonar el repositorio y ejecutamos el script de aprovisionamiento. |
| Se elimina Redis | Se crea una nueva instancia; los datos temporales del carrito pueden perderse. |

El script también recupera Prometheus y Grafana, pero no conserva las métricas anteriores. Para comprobar el plan, podemos utilizar una sesión nueva de Cloud Shell con Docker, Minikube, kubectl y Helm disponibles:

```bash
git clone https://github.com/AguilarRojasAnel/Proyecto-final-cloud.git
cd Proyecto-final-cloud
bash scripts/provision.sh
kubectl --context=minikube get pods -n default
kubectl --context=minikube port-forward svc/frontend 8080:80
```

Después ingresamos a la tienda, consultamos el catálogo y realizamos una compra de prueba. Registramos cuánto demora la recuperación (RTO) desde que iniciamos el procedimiento hasta que la tienda vuelve a funcionar. Aceptamos perder los datos temporales del carrito (RPO); no estamos ofreciendo recuperación de esos datos. No es necesario eliminar el clúster actual para documentar el procedimiento. La prueba completa de reconstrucción aún debe realizarse.

### 11.3 Prueba de recuperación de un Pod

Con dos réplicas del frontend listas, podemos eliminar una y comprobar que Kubernetes crea otra:

```bash
kubectl scale deployment frontend --replicas=2
kubectl rollout status deployment/frontend
kubectl get pods -l app=frontend -o wide
kubectl delete pod $(kubectl get pods -l app=frontend -o jsonpath='{.items[0].metadata.name}')
kubectl get pods -l app=frontend -w
```

Para comprobar continuidad debemos enviar solicitudes al Service dentro del clúster, porque el port-forward puede cerrarse si apunta al Pod eliminado. Esta prueba demuestra recuperación de aplicaciones, no alta disponibilidad de toda la VM.

## 12. Posible implementación en GKE

| Capacidad | Minikube (actual) | GKE (propuesta) |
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

**Figura 5.** Así podría quedar la aplicación si más adelante la migramos a GKE y distribuimos los recursos entre distintas zonas. Esta arquitectura es una propuesta.

Para realizar esta migración tendríamos que revisar los costos, la seguridad y la disponibilidad que necesita la aplicación.

## 13. Organización del repositorio

```text
Proyecto-final-cloud/
├── README.md
├── LICENSE
├── src/                       # Código fuente y Dockerfiles
├── release/
│   └── deploy.yaml
├── scripts/
│   └── provision.sh
├── monitoring/
│   └── values.yaml
├── docs/
│   ├── arquitectura/          # Diagramas PNG y SVG
│   ├── img/                   # Vista de la aplicación
│   └── evidencias/
└── .gitignore
```

La carpeta `docs/evidencias` está destinada a las capturas de los nodos, los Pods, Calico y las pruebas de compra. Los tokens, credenciales y archivos kubeconfig deben mantenerse fuera del repositorio.

## 14. Referencias

- [Prometheus y Grafana para Kubernetes](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack)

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

## 15. Conclusión

Durante el despliegue aprendimos cómo se distribuyen los microservicios entre los nodos y cómo se comunican dentro de Kubernetes. Tuvimos problemas con la red al agregar los Workers y con las probes de dos servicios, por lo que fue necesario configurar Calico y ajustar los tiempos de respuesta de las sondas. Minikube nos permitió trabajar con tres nodos sin contratar GKE. Con las pruebas de monitoreo y escalabilidad que hemos planteado podremos revisar cómo se comporta la tienda cuando aumenta el tráfico. Si más adelante necesitamos mantener la aplicación disponible de forma permanente, tendremos que considerar nodos independientes, persistencia de Redis y mecanismos de seguridad y recuperación.
