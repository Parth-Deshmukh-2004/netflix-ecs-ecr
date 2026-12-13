# Nginx-Verse Lab 3 — Netflix landing page on ECS + ECR
# Base image: small Nginx on Alpine Linux
FROM nginx:alpine

# Copy the static site into the folder Nginx serves from
COPY index.html /usr/share/nginx/html/index.html
COPY css /usr/share/nginx/html/css
COPY js /usr/share/nginx/html/js

# Nginx listens on port 80 inside the container.
# ECS maps traffic to this port (see ecs/task-definition.json).
EXPOSE 80

# Base image already starts Nginx in the foreground; no CMD needed.
