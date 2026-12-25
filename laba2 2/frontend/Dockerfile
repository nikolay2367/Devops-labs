FROM nginx:1.30.9-alpine
RUN apk add --no-cache netcat-openbsd
COPY default.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html
COPY static/ /usr/share/nginx/html/static/
