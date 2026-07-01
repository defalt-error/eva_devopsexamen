# Proyecto DevOps – Sistema de Ventas y Despachos 

Este proyecto implementa una arquitectura moderna basada en microservicios contenerizados para la empresa Innovatech Chile, utilizando herramientas DevOps, contenerización con Docker, pruebas unitarias automatizadas y despliegue continuo en **AWS ECS Fargate** a través de **GitHub Actions**.

---

# Integrantes 

* José Quiero 
* Damián Sandoval

# Asignatura
Introducción a Herramientas DevOps 304D

# Institución
Duoc UC

# Docente
Miguel David Acuña Narváez

---

# Descripción General del Proyecto 

La solución está basada en una arquitectura desacoplada de microservicios, permitiendo una administración y escalabilidad independiente de cada componente del sistema.

El sistema utiliza:
* **Backend** desarrollado con Java 17 y Spring Boot 3.
* **Frontend** moderno construido con React + Vite.
* **Base de datos** relacional MySQL.
* **Nginx** como Reverse Proxy y servidor estático del Frontend.
* **Docker y Docker Compose** para la contenerización y el desarrollo local con redes aisladas.
* **GitHub Actions** para el pipeline de CI/CD (Compilación, Pruebas Unitarias Automatizadas, Push a ECR y Despliegue en ECS).
* **AWS ECS Fargate** como orquestador serverless en la nube, con una arquitectura de red segura (VPC, Subredes públicas y privadas, ALB y Grupos de Seguridad).

El objetivo principal es administrar procesos de ventas y despachos mediante una plataforma altamente disponible, automatizada y escalable.

---

# Componentes Principales de la Solución 

## 1. Frontend Web (`front_despacho`) 

### Tecnologías
* React, Vite, Axios, Nginx

### Puerto de ejecución
* Local: `5173`
* Producción/Docker: Mapeo interno del puerto `8080` de Nginx expuesto al puerto `80` externo.

### Responsabilidades
* Mostrar la interfaz gráfica interactiva y responsiva del sistema.
* Consumir las APIs del backend mediante llamadas REST (Axios).

---

## 2. Microservicio de Ventas (`back-Ventas_SpringBoot`) 

### Tecnologías
* Java 17, Spring Boot 3, Spring Data JPA, Hibernate, Maven

### Configuración
* Puerto: `8080`
* Endpoint Base: `/api/v1/ventas`

### Responsabilidades
* CRUD de ventas, lógica comercial y persistencia de transacciones en la base de datos relacional.
* Pruebas Unitarias de servicios e integraciones mockeadas.

---

## 3. Microservicio de Despachos (`back-Despachos_SpringBoot`) 

### Tecnologías
* Java 17, Spring Boot 3, Spring Data JPA, Hibernate, Maven

### Configuración
* Puerto: `8081`
* Endpoint Base: `/api/v1/despachos`

### Responsabilidades
* CRUD de despachos, control de estados de logística y asignación de despachos a ventas.

---

## 4. Base de Datos 

### Motor
* MySQL 8.4 (Puerto `3306`)

---

# Arquitectura General del Sistema 

La arquitectura en la nube está diseñada sobre una infraestructura segura y redundante en **Amazon Web Services (AWS)**:

```text
       [ Navegador del Cliente ]
                  │
                  ▼ (Puerto HTTP 80)
       [ Application Load Balancer (ALB) ]
                  │
        ┌─────────┴─────────┐
        ▼                   ▼
[ Task: Frontend ]   [ Task: Backend ]
    (Nginx:8080)       (Ventas:8080 / Despachos:8081)
        │                   │
        │                   ▼
        └───────────────► [ MySQL Database ]
                            (Puerto 3306)
```

### Detalles de la infraestructura en AWS:
1. **VPC Personalizada:** Segmentada en 4 subredes (2 públicas para el ALB y el NAT Gateway, y 2 privadas para las tareas de ECS y la Base de Datos).
2. **AWS ECS Fargate:** Ejecución serverless de los contenedores para evitar la administración de servidores EC2, mejorando la escalabilidad y disponibilidad.
3. **Application Load Balancer (ALB):** Recibe las peticiones HTTP del exterior en el puerto 80 y las enruta a las tareas correspondientes mediante reglas de ruta (`/` al Frontend, y `/api/v1/*` al Backend).
4. **Mínimo Privilegio (Security Groups):** El ALB solo acepta tráfico en el puerto 80 desde internet. Las tareas de ECS solo aceptan tráfico en sus respectivos puertos desde el grupo de seguridad del ALB. La base de datos MySQL solo acepta conexiones entrantes en el puerto 3306 desde el grupo de seguridad de las tareas de ECS.

---

# Tecnologías Utilizadas 

| Área | Tecnologías |
| --- | --- |
| **Backend** | Java 17, Spring Boot 3, Spring Data JPA, Hibernate, Maven, H2 (Pruebas) |
| **Frontend** | React, Vite, Axios, Nginx |
| **DevOps** | Docker, Docker Compose (con Redes y Volúmenes), GitHub Actions |
| **Cloud** | AWS ECS (Fargate), AWS ECR, AWS ALB, VPC, CloudWatch |
| **Database** | MySQL 8.4 |

---

# Gestión del Stack en Desarrollo Local 

Para levantar el entorno completo localmente se utiliza Docker Compose, configurado con un volumen persistente para la base de datos y una red bridge interna aislada (`despachos_net`).

## Levantar todos los servicios:
```bash
docker compose up -d
```

## Detener y limpiar contenedores, redes y volúmenes:
```bash
docker compose down -v
```

## Verificar contenedores activos:
```bash
docker ps
```

---

# Automatización CI/CD con GitHub Actions 

El ciclo de vida del desarrollo se automatiza mediante dos pipelines gatillados al hacer push a la rama `deploy`:

```text
Código → Checkout → Configurar AWS → Setup Java → Run Tests (Maven/H2) → Build Docker Images → Push a ECR → Deploy a ECS Fargate
```

## Etapas del Pipeline de Backend:
1. **Checkout Code:** Descarga del código fuente del repositorio.
2. **Configure AWS Credentials:** Autenticación segura mediante secretos guardados en el repositorio (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`).
3. **Setup Java & Cache:** Configuración del JDK 17 y caché de dependencias Maven.
4. **Run Unit Tests (Pruebas Automatizadas):** 
   - Ejecuta `./mvnw test` en Ventas y Despachos.
   - Utiliza el perfil de pruebas de Spring Boot con **H2 en memoria** (`application-test.properties`) garantizando la ejecución exitosa de pruebas de manera aislada sin requerir la base de datos de producción externa.
5. **Build & Push a Amazon ECR:** Generación de imágenes optimizadas a partir de los Dockerfiles y publicación en el registro privado ECR.
6. **Deploy to Amazon ECS Fargate:** Actualización de las definiciones de tarea y despliegue progresivo (Rolling Update) en el clúster ECS, minimizando el downtime.

---

# Endpoints Disponibles 

El ALB expone los servicios a través del DNS público:
`http://despachos-alb-1140680746.us-east-1.elb.amazonaws.com`

## Módulo Ventas
* **Obtener ventas:** `GET /api/v1/ventas`
* **Crear venta:** `POST /api/v1/ventas`
* **Actualizar venta:** `PUT /api/v1/ventas/{id}`
* **Eliminar venta:** `DELETE /api/v1/ventas/{id}`

## Módulo Despachos
* **Obtener despachos:** `GET /api/v1/despachos`
* **Crear despacho:** `POST /api/v1/despachos`
* **Actualizar despacho:** `PUT /api/v1/despachos/{id}`
* **Eliminar despacho:** `DELETE /api/v1/despachos/{id}`

---

# Conclusión 

El proyecto logra implementar una arquitectura moderna alineada con las prácticas DevOps. 

La contenerización mediante Docker resuelve problemas de compatibilidad y dependencias entre entornos. El pipeline de GitHub Actions automatiza el proceso de validación e integración continua al ejecutar pruebas unitarias con bases de datos H2 dedicadas. Finalmente, el despliegue serverless en AWS ECS Fargate y la arquitectura de red VPC garantizan una plataforma escalable, segura y de alta disponibilidad, eliminando la necesidad de gestionar servidores tradicionales.
