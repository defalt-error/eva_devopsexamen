# Etapa 1: Build
FROM node:22-alpine AS build
WORKDIR /app

# Dependencias
COPY package*.json ./
RUN npm install

# Código fuente
COPY . .

# Build Vite/React
RUN npm run build


# Etapa 2: Nginx (usuario no root)
FROM nginxinc/nginx-unprivileged:alpine

# Config personalizada de nginx
COPY nginx.conf /etc/nginx/conf.d/default.conf

# Archivos estáticos compilados
COPY --from=build /app/dist /usr/share/nginx/html

# Puerto interno nginx-unprivileged
EXPOSE 8080

CMD ["nginx", "-g", "daemon off;"]
