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
- Documentar decisiones, restricciones y una posible evolución hacia GKE.

## 3. Arquitectura de infraestructura (HLD)

![Infraestructura](docs/arquitectura/01-infraestructura.svg)

**Figura 1.** Vista de despliegue (HLD). Los nodos son contenedores de una misma VM; la distribución de Pods es referencial. Las líneas discontinuas representan relaciones de administración; los bloques de Workers muestran una distribución referencial. El acceso mediante port-forward selecciona un Pod del frontend y no constituye un balanceador. Calico y kube-proxy también se ejecutan en el Control Plane, aunque se omiten allí para simplificar la vista.

## 4. Arquitectura de aplicaciones

![Microservicios](docs/arquitectura/02-microservicios.svg)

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
| Almacenamiento | Redis; persistencia duradera no confirmada |

### 5.1 Vista de conectividad y descubrimiento de servicios

![Networking](docs/arquitectura/03-networking.svg)

**Figura 3.** Flujo lógico de resolución DNS y comunicación interna. La red Calico permite conectividad entre nodos; no se presupone que existan políticas restrictivas implementadas.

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

Guardar los manifiestos en el directorio persistente del usuario:

```bash
mkdir -p ~/online-boutique/k8s
cd ~/online-boutique
curl -fL https://raw.githubusercontent.com/GoogleCloudPlatform/microservices-demo/v0.10.7/release/kubernetes-manifests.yaml \
  -o k8s/kubernetes-manifests.yaml
kubectl apply -n default -f k8s/kubernetes-manifests.yaml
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

![Flujo acceso](docs/arquitectura/04-flujo-acceso.svg)

**Figura 4.** Flujo horizontal de acceso y procesamiento de una solicitud de carrito. Las líneas discontinuas representan respuestas.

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

### 10.1 Escalabilidad y recuperación

Prueba opcional de escalamiento, sujeta a capacidad del laboratorio:

```bash
kubectl scale deployment frontend --replicas=2 -n default
kubectl rollout status deployment/frontend -n default
kubectl get pods -l app=frontend -o wide
kubectl scale deployment frontend --replicas=1 -n default
```

La distribución entre Workers no está garantizada sin reglas de afinidad o topology spread. Si el Pod seleccionado por port-forward se elimina, volver a iniciar el túnel.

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

## 13. Decisiones arquitectónicas (ADR)

| ID | Decisión | Justificación | Compromiso |
|---|---|---|---|
| ADR-001 | Microservicios | Separación de responsabilidades | Mayor complejidad operativa |
| ADR-002 | Kubernetes | Orquestación declarativa | Requiere administración de plataforma |
| ADR-003 | Minikube multinodo | Laboratorio reproducible | Una sola VM física/lógica subyacente |
| ADR-004 | Calico | Red multinodo y soporte de políticas | Consumo adicional de recursos |
| ADR-005 | gRPC | Contratos de comunicación internos | Depuración especializada |
| ADR-006 | Redis | Gestión rápida del carrito | Durabilidad no confirmada |
| ADR-007 | Port-forward | Acceso sin balanceador externo | Temporal, sin balanceo permanente |

## 14. Evolución propuesta (TO-BE)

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

![Arquitectura objetivo](docs/arquitectura/05-arquitectura-objetivo.svg)

**Figura 5.** Vista conceptual TO-BE. Las dos zonas ilustran la distribución de cargas; el número efectivo de zonas, réplicas y servicios se determinará en el diseño productivo. Los componentes mostrados no han sido aprovisionados en el laboratorio.

La arquitectura objetivo es una propuesta, no una implementación realizada. Requiere evaluación de costos, seguridad, compatibilidad y requisitos de disponibilidad.

## 15. Estructura sugerida del repositorio

```text
online-boutique/
├── README.md
├── k8s/
│   └── kubernetes-manifests.yaml
├── docs/
│   ├── arquitectura/          # Diagramas SVG
│   └── evidencias/
└── .gitignore
```

Agregar como evidencias capturas de los tres nodos Ready, Pods de Calico, Deployments disponibles, acceso al frontend, carrito y checkout. No incluir tokens, credenciales ni archivos kubeconfig en Git. Esta estructura es una recomendación; este README no incluye los manifiestos descargados ni capturas reales.

## 16. Referencias

- [Google Online Boutique v0.10.7](https://github.com/GoogleCloudPlatform/microservices-demo/tree/v0.10.7)
- [Minikube: clúster multinodo](https://minikube.sigs.k8s.io/docs/tutorials/multi_node/)
- [Kubernetes: sondas de salud](https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/)
- [Kubernetes: port-forward](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_port-forward/)
- [Google Cloud Shell](https://cloud.google.com/shell/docs)
- [Calico](https://docs.tigera.io/calico/latest/about/)

## 17. Conclusión

La solución demuestra el despliegue y la operación de una aplicación cloud-native distribuida mediante Kubernetes multinodo, incluyendo conectividad, descubrimiento de servicios, acceso web y recuperación de contenedores. Su valor es académico y experimental; una implementación productiva requiere infraestructura persistente, dominios de fallo independientes, seguridad, observabilidad y continuidad operativa formalmente diseñadas.
