# Etapa 1: Compilación (Build)
FROM maven:3.9.9-eclipse-temurin-17 AS build
WORKDIR /app

# Copiamos la configuración de Maven para aprovechar la caché de capas de Docker
COPY pom.xml .
COPY .mvn .mvn
COPY mvnw .
RUN chmod +x mvnw
RUN ./mvnw dependency:go-offline

# Copiamos el código fuente y compilamos el archivo JAR
COPY src src
RUN ./mvnw clean package -DskipTests

# Etapa 2: Imagen de ejecución ligera
FROM eclipse-temurin:17-jre
WORKDIR /app

# 🌟 EXIGENCIA PAUTA: Crear usuario del sistema sin privilegios (No correr como root)
RUN groupadd -r springgroup && useradd -r -g springgroup springuser
USER springuser

# Copiamos el JAR compilado desde la etapa anterior
COPY --from=build /app/target/*.jar app.jar

# El puerto interno que usa tu aplicación de ventas
EXPOSE 8080

ENTRYPOINT ["java","-jar","app.jar"]