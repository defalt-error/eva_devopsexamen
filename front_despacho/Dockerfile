# Etapa 1: Construcción del estático (Build)
FROM node:22-alpine AS build
WORKDIR /app

# Copiamos los archivos de dependencias
COPY package*.json ./
RUN npm install

# Copiamos el resto del código y generamos la carpeta /dist
COPY . .
RUN npm run build

# Etapa 2: Servidor Web Seguro (🌟 Mínimo Privilegio)
FROM nginxinc/nginx-unprivileged:alpine

# Copiamos los archivos compilados a la ruta por defecto de Nginx
COPY --from=build /app/dist /usr/share/nginx/html

# Al no ser root, la imagen unprivileged escucha internamente en el 8080
EXPOSE 8080

CMD ["nginx", "-g", "daemon off;"]