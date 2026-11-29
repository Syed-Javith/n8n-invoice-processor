FROM docker.n8n.io/n8nio/n8n:latest

USER root

# Copy workflow definitions and database schema into the image
COPY workflows /home/node/workflows
COPY init-db /home/node/init-db

# Ensure node user owns the copied files
RUN chown -R node:node /home/node/workflows /home/node/init-db

USER node

EXPOSE 5678
