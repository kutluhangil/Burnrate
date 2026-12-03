# UsageAI Bar site: static Vite build + nginx-unprivileged (port 8080).
FROM nginxinc/nginx-unprivileged:1.30.1-alpine
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf
COPY dist/ /usr/share/nginx/html/
