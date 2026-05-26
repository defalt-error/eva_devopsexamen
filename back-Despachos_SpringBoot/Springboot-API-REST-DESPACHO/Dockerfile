# Etapa 1: Compilación (Build)
FROM maven:3.9.9-eclipse-temurin-17 AS build
WORKDIR /app

# Copiamos archivos de configuración de Maven para aprovechar la caché de Docker
COPY pom.xml .
COPY .mvn .mvn
COPY mvnw .
RUN chmod +x mvnw
RUN ./mvnw dependency:go-offline

# Copiamos el código fuente y compilamos
COPY src src
RUN ./mvnw clean package -DskipTests

# Etapa 2: Imagen de ejecución ligera
FROM eclipse-temurin:17-jre
WORKDIR /app

# 🌟 EXIGENCIA PAUTA DUOC: Crear usuario sin privilegios (No correr como root)
RUN groupadd -r springgroup && useradd -r -g springgroup springuser
USER springuser

# Copiamos el JAR compilado desde la etapa anterior
COPY --from=build /app/target/*.jar app.jar

# El puerto interno que usa tu aplicación de despachos
EXPOSE 8081

ENTRYPOINT ["java","-jar","app.jar"]