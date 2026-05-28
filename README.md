# Proyecto DevOps – Sistema de Ventas y Despachos 🚀

Este proyecto implementa una arquitectura moderna basada en microservicios para la empresa Innovatech Chile, utilizando herramientas DevOps, contenerización con Docker y despliegue automatizado en AWS EC2.

---

# Integrantes 👥

* José Tomás Quiero Escobar
* Damián (`dvmsndvl`)
* Docente: Miguel David Acuña Narváez
* Asignatura: Introducción a Herramientas DevOps 304D
* Institución: Duoc UC

---

# Descripción General del Proyecto 📝

La solución está basada en una arquitectura desacoplada de microservicios, permitiendo una administración independiente de cada componente del sistema.

El sistema utiliza:

* Backend desarrollado con Java y Spring Boot.
* Frontend moderno construido con React + Vite.
* Base de datos relacional MySQL.
* Nginx como Reverse Proxy.
* Docker y Docker Compose para contenerización.
* GitHub Actions para integración y despliegue continuo.
* AWS EC2 como infraestructura cloud.

El objetivo principal es administrar procesos de ventas y despachos mediante una plataforma escalable, automatizada y preparada para entornos productivos.

---

# Componentes Principales de la Solución 🔩

## 1. Frontend Web (`front_despacho`) 💻

### Tecnologías

* React
* Vite
* Axios
* Nginx

### Puerto de ejecución

* Local: `5173`
* Producción mediante Nginx: `80`

### Responsabilidades

* Mostrar la interfaz gráfica del sistema.
* Visualizar ventas y despachos.
* Consumir APIs REST.
* Gestionar interacción dinámica del usuario.

---

## 2. Microservicio de Ventas (`back-Ventas_SpringBoot`) ☕

### Tecnologías

* Java 17
* Spring Boot 3
* Spring Data JPA
* Hibernate
* Maven

### Configuración

* Puerto: `8080`
* Endpoint Base: `/api/v1/ventas`

### Responsabilidades

* CRUD de ventas.
* Gestión del núcleo comercial.
* Persistencia de datos en MySQL.

---

## 3. Microservicio de Despachos (`back-Despachos_SpringBoot`) ☕

### Tecnologías

* Java 17
* Spring Boot 3

### Configuración

* Puerto: `8081`
* Endpoint Base: `/api/v1/despachos`

### Responsabilidades

* CRUD de despachos.
* Gestión logística.
* Actualización de estados de envío.
* Administración de rutas y entregas.

---

## 4. Base de Datos 🗄️

### Motor

* MySQL 8.4

### Configuración

* Puerto: `3306`
* Nombre del contenedor: `mysql-citt`

### Función

* Almacenamiento centralizado de la información.
* Persistencia relacional de ventas y despachos.

---

# Arquitectura General del Sistema 🏗️

La arquitectura sigue una estructura basada en microservicios desacoplados:

```text
Cliente Web
   ↓
Nginx Reverse Proxy
   ↓
Microservicio Ventas ─── MySQL
Microservicio Despachos ─ MySQL
```

El usuario accede al frontend desde el navegador. Nginx recibe las solicitudes y las redirige internamente a los microservicios correspondientes.

---

# Tecnologías Utilizadas 🛠️

| Área     | Tecnologías                                               |
| -------- | --------------------------------------------------------- |
| Backend  | Java 17, Spring Boot 3, Spring Data JPA, Hibernate, Maven |
| Frontend | React, Vite, Axios, Nginx                                 |
| DevOps   | Docker, Docker Compose, GitHub Actions                    |
| Cloud    | AWS EC2 Ubuntu Server                                     |
| Database | MySQL 8.4                                                 |

---

# Estructura del Repositorio 📁

```text
/
├── back-Ventas_SpringBoot/
├── back-Despachos_SpringBoot/
├── front_despacho/
├── docker-compose.yml
└── .github/workflows/
```

---

# Variables de Entorno ⚙️

Los servicios utilizan variables de entorno para conectarse a la base de datos:

```yaml
environment:
  DB_ENDPOINT: mysql
  DB_PORT: 3306
  DB_NAME: cittdb
  DB_USERNAME: root
  DB_PASSWORD: root
```

---

# Gestión del Stack con Docker Compose 🐋

## Levantar todos los servicios

```bash
docker compose up -d
```

## Detener y eliminar contenedores

```bash
docker compose down
```

## Verificar contenedores activos

```bash
docker ps
```

## Contenedores esperados

1. mysql-citt
2. ventas-api
3. despachos-api
4. despacho-front

---

# Configuración de Nginx como Reverse Proxy 🔀

Nginx centraliza el acceso al sistema y evita problemas de CORS.

```nginx
server {
    listen 80;

    location / {
        root /usr/share/nginx/html;
        index index.html;
        try_files $uri /index.html;
    }

    location /api/ventas {
        proxy_pass http://10.0.6.83:8080/api/v1/ventas;
    }

    location /api/despachos {
        proxy_pass http://10.0.6.83:8081/api/v1/despachos;
    }
}
```

---

# Automatización CI/CD con GitHub Actions 🔄

El pipeline automatiza:

## 1. Build Automático

* Compilación del código.
* Validación de microservicios.

## 2. Containerización

* Construcción automática de imágenes Docker.

## 3. Docker Registry

* Publicación de imágenes en Docker Hub.

## 4. Despliegue Continuo

* Actualización automática de la infraestructura AWS EC2.

---

# Operaciones en AWS EC2 ☁️

## Conexión SSH

```bash
ssh -i clave.pem ubuntu@IP_PUBLICA_AWS
```

## Despliegue del Proyecto

```bash
cd /home/ubuntu/app
sudo docker compose up -d
```

## Ver Logs de Backend

```bash
sudo docker logs -f ventas-api
```

## Verificar APIs Localmente

```bash
curl localhost:8080/api/v1/ventas
curl localhost:8081/api/v1/despachos
```

---

# Troubleshooting 🛠️

## 1. Error 502 Bad Gateway en Nginx

### Problema

Nginx iniciaba antes que los microservicios estuvieran disponibles.

### Solución

* Validación de puertos.
* Ajuste de `proxy_pass`.
* Reinicio correcto de contenedores.
* Configuración del orden de inicio.

---

## 2. Error de conexión MySQL

### Error

```text
Host is not allowed to connect to this MySQL server
```

### Solución

```sql
ALTER USER 'root'@'%' IDENTIFIED BY 'root';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
```

---

## 3. Variables de Entorno no Interpoladas

### Problema

Las variables `${DB_ENDPOINT}` y `${DB_PORT}` no eran reconocidas correctamente.

### Solución

* Corrección de sintaxis en `docker-compose.yml`.
* Limpieza de caché Docker.
* Reinicio completo del stack.

---

# Funcionamiento General del Sistema 📈

1. El usuario ingresa mediante la IP pública del servidor.
2. Nginx recibe las solicitudes HTTP.
3. Las rutas API son redirigidas a los microservicios.
4. Spring Boot procesa la lógica del negocio.
5. MySQL almacena y recupera información.
6. Los datos regresan en formato JSON al frontend.
7. React actualiza dinámicamente la interfaz.

---

# Endpoints Disponibles 📌

## Módulo Ventas 🛒

### Obtener ventas

```http
GET /api/v1/ventas
```

### Crear venta

```http
POST /api/v1/ventas
```

### Actualizar venta

```http
PUT /api/v1/ventas/{id}
```

### Eliminar venta

```http
DELETE /api/v1/ventas/{id}
```

---

## Módulo Despachos 📦

### Obtener despachos

```http
GET /api/v1/despachos
```

### Crear despacho

```http
POST /api/v1/despachos
```

### Actualizar despacho

```http
PUT /api/v1/despachos/{id}
```

### Eliminar despacho

```http
DELETE /api/v1/despachos/{id}
```

---

# Conclusión 🏁

El proyecto logra implementar exitosamente una arquitectura moderna basada en prácticas DevOps.

La contenerización mediante Docker permite resolver problemas de compatibilidad entre entornos, mientras que GitHub Actions automatiza la integración y despliegue continuo.

La infraestructura desplegada en AWS EC2 entrega escalabilidad, disponibilidad y separación adecuada de responsabilidades entre frontend, backend y base de datos.

Además, el uso de microservicios mejora la mantenibilidad del sistema, facilita futuras ampliaciones y permite una administración independiente de cada componente del proyecto.
