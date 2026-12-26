FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400
WORKDIR /app
COPY server.mjs ./
USER node
# Nginx shares this container namespace and binds port 80; Node binds 8080.
EXPOSE 8080 80
CMD ["node", "server.mjs"]
