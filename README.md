# Proyecto DevOps - Sistema de Ventas y Despachos

Este proyecto implementa una arquitectura moderna basada en microservicios para la empresa Innovatech Chile, utilizando herramientas DevOps, contenerizacion con Docker y despliegue automatizado en AWS EC2.

---

# Integrantes

* Jose tomas Quiero
* Damian Sandoval

# Asignatura
 Introduccion a Herramientas DevOps 304D

# Institucion
 Duoc UC

# Docente
 Miguel David Acuna Narvaez

---

# Descripcion General del Proyecto

La solucion esta basada en una arquitectura desacoplada de microservicios, permitiendo una administracion independiente de cada componente del sistema.

El sistema utiliza:

* Backend desarrollado con Java y Spring Boot.
* Frontend moderno construido con React + Vite.
* Base de datos relacional MySQL.
* Nginx como Reverse Proxy.
* Docker y Docker Compose para contenerizacion.
* GitHub Actions para integracion y despliegue continuo.
* AWS EC2 como infraestructura cloud.

El objetivo principal es administrar procesos de ventas y despachos mediante una plataforma escalable, automatizada y preparada para entornos productivos.

---

# Componentes Principales de la Solucion

## 1. Frontend Web (front_despacho)

### Tecnologias

* React, Vite, Axios, Nginx

### Puerto de ejecucion

* Local: 5173  |  Produccion (Nginx): 80

---

## 2. Microservicio de Ventas (back-Ventas_SpringBoot)

* Java 17, Spring Boot 3, Spring Data JPA, Hibernate, Maven
* Puerto: 8080  |  Endpoint: /api/v1/ventas

---

## 3. Microservicio de Despachos (back-Despachos_SpringBoot)

* Java 17, Spring Boot 3
* Puerto: 8081  |  Endpoint: /api/v1/despachos

---

## 4. Base de Datos

* MySQL 8.4  |  Puerto: 3306  |  Contenedor: mysql-citt

---

# Arquitectura General del Sistema

La arquitectura sigue una estructura basada en microservicios desacoplados:

```text
Cliente Web
   |
   v
Nginx Reverse Proxy (puerto 80)
   |
   +---> Microservicio Ventas   (8080) ---> MySQL
   |
   +---> Microservicio Despachos (8081) ---> MySQL
```

---

# Tecnologias Utilizadas

| Area          | Tecnologias                              |
| ------------- | ---------------------------------------- |
| Backend       | Java 17, Spring Boot 3, Maven, Hibernate |
| Frontend      | React, Vite, Axios, Nginx                |
| Base de Datos | MySQL 8.4                                |
| Contenedores  | Docker, Docker Compose                   |
| CI/CD         | GitHub Actions                           |
| Cloud         | AWS EC2                                  |

---

# Secrets de GitHub Actions requeridos

Configurar en: GitHub > Settings > Secrets and variables > Actions

| Secret           | Descripcion                             |
| ---------------- | --------------------------------------- |
| DOCKER_USERNAME  | Usuario de Docker Hub                   |
| DOCKER_PASSWORD  | Contrasena o Access Token de Docker Hub |
| EC2_HOST         | IP publica de la instancia EC2          |
| EC2_USER         | Usuario SSH de EC2 (ej. ubuntu)         |
| EC2_SSH_KEY      | Clave privada SSH para conectar a EC2   |
