FROM n8nio/n8n:latest

USER root

# Install psql client so Render can auto-initialize the invoice schema on startup
RUN apk add --no-cache postgresql16-client

# Copy workflow definitions, database schema, and startup wrapper
COPY workflows /home/node/workflows
COPY init-db /home/node/init-db
COPY render-entrypoint.sh /render-entrypoint.sh

# Normalize line endings and permissions
RUN sed -i 's/\r$//' /render-entrypoint.sh \
    && chmod +x /render-entrypoint.sh \
    && chown -R node:node /home/node/workflows /home/node/init-db

USER node

EXPOSE 5678
ENTRYPOINT ["/render-entrypoint.sh"]
