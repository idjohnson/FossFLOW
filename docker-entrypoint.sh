#!/bin/sh

# Normalize ROOTPATH (default to '/')
ROOTPATH=${ROOTPATH:-/}
if [ "$ROOTPATH" != "/" ]; then
  # remove trailing slash if present
  ROOTPATH="${ROOTPATH%/}"
fi

# Start Node.js backend if server storage is enabled
if [ "$ENABLE_SERVER_STORAGE" = "true" ]; then
    echo "Starting FossFLOW backend server..."
    cd /app/packages/fossflow-backend
    npm install --production
    node server.js &
    echo "Backend server started"
else
    echo "Server storage disabled, backend not started"
fi

# Generate nginx config at runtime so it can honour ROOTPATH
echo "Writing nginx config using ROOTPATH='$ROOTPATH'"

if [ "$ROOTPATH" = "/" ]; then
  cat > /etc/nginx/http.d/default.conf <<-NGINXCONF
server {
    listen 80;
    server_name localhost;

    # Allow larger request bodies (up to 10MB)
    client_max_body_size 10M;

    # Serve static files at root for SPA
    location / {
        root /usr/share/nginx/html;
        try_files \$uri \$uri/ /index.html;
    }

    # Proxy API requests to Node.js backend
    location /api/ {
        proxy_pass http://localhost:3001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_cache_bypass \$http_upgrade;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        client_max_body_size 10M;
        proxy_read_timeout 300s;
        proxy_connect_timeout 75s;
    }
}
NGINXCONF
else
  # When serving under a subpath (e.g. /fossflow), create a location for that prefix
  cat > /etc/nginx/http.d/default.conf <<-NGINXCONF
server {
    listen 80;
    server_name localhost;

    # Allow larger request bodies (up to 10MB)
    client_max_body_size 10M;

    # Proxy API requests to Node.js backend
    location /api/ {
        proxy_pass http://localhost:3001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_cache_bypass \$http_upgrade;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        client_max_body_size 10M;
        proxy_read_timeout 300s;
        proxy_connect_timeout 75s;
    }

    # Redirect exact path without trailing slash to trailing-slash form
    location = ${ROOTPATH} {
        return 301 ${ROOTPATH}/;
    }

    # Serve the SPA under the configured prefix
    location ${ROOTPATH}/ {
        root /usr/share/nginx/html;
        try_files \$uri \$uri/ /index.html;
    }

    # Redirect bare root to the configured app path
    location / {
        return 302 ${ROOTPATH}/;
    }
}
NGINXCONF
fi

echo "Debug"
echo "====================================================="
cat /etc/nginx/http.d/default.conf
echo "====================================================="

echo "Starting nginx..."
nginx -g "daemon off;"
