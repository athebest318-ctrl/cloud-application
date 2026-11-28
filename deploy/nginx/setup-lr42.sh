#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="${CLOUDAPP_DEPLOY_DIR:-/opt/cloud-application/deploy}"
cd "$DEPLOY_DIR"
D=/etc/nginx/tls/cloudapp
C=/etc/cloud-application/pki/ca
S=/etc/nginx/sites-available/cloudapp
install -d -m 700 "$D" "$C"
command -v nginx
nginx -v
docker compose ps
test -e .env.lr42.bak || cp .env .env.lr42.bak
grep -q '^APP_PUBLISH_IP=' .env
sed -i 's/^APP_PUBLISH_IP=.*/APP_PUBLISH_IP=127.0.0.1/' .env
docker compose config -q
docker compose up -d --no-deps --wait --wait-timeout 90 app
docker compose port app 8000 | grep '127.0.0.1:8080'
curl --noproxy '*' -fsS http://127.0.0.1:8080/status
# Confirm plain HTTP proxying before enabling the HTTPS redirect.
if [ ! -e "$S" ]; then
    cat > "$S" <<'HTTP'
server {
    listen 80;
    server_name cloudapp.test;
    access_log /var/log/nginx/cloudapp.access.log;
    error_log /var/log/nginx/cloudapp.error.log;
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
HTTP
    ln -sfn "$S" /etc/nginx/sites-enabled/cloudapp
    nginx -t
    systemctl enable --now nginx
    systemctl reload nginx
    curl --noproxy '*' -fsS -H 'Host: cloudapp.test' http://127.0.0.1/status
    cp "$S" "$S.http.bak"
fi
install -m 644 "$SOURCE_DIR/cloudapp.ext" "$D/cloudapp.ext"
if [ ! -e "$C/ca.key" ] && [ ! -e "$C/ca.crt" ]; then
    openssl genrsa -out "$C/ca.key" 3072
    openssl req -x509 -new -key "$C/ca.key" -sha256 -days 365 -out "$C/ca.crt" \
        -subj '/CN=Cloud Application Lab CA' \
        -addext 'basicConstraints=critical,CA:TRUE' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign'
fi
test -s "$C/ca.key" && test -s "$C/ca.crt"
if [ ! -e "$D/cloudapp.key" ] && [ ! -e "$D/cloudapp.crt" ]; then
    openssl genrsa -out "$D/cloudapp.key" 2048
    openssl req -new -key "$D/cloudapp.key" -out "$D/cloudapp.csr" -subj '/CN=cloudapp.test'
    openssl x509 -req -in "$D/cloudapp.csr" -CA "$C/ca.crt" -CAkey "$C/ca.key" \
        -CAcreateserial -out "$D/cloudapp.crt" -days 90 -sha256 -extfile "$D/cloudapp.ext"
fi
test -s "$D/cloudapp.key" && test -s "$D/cloudapp.crt"
chmod 600 "$C/ca.key" "$D/cloudapp.key"
openssl verify -CAfile "$C/ca.crt" -verify_hostname cloudapp.test "$D/cloudapp.crt"
openssl x509 -in "$D/cloudapp.crt" -noout -dates -issuer -ext subjectAltName
openssl x509 -in "$D/cloudapp.crt" -noout -checkend 2592000
install -m 644 "$SOURCE_DIR/cloudapp.conf" "$S"
ln -sfn "$S" /etc/nginx/sites-enabled/cloudapp
nginx -t
systemctl enable --now nginx
systemctl reload nginx
install -m 644 "$C/ca.crt" /root/cloudapp-lab-ca.crt
sha256sum /root/cloudapp-lab-ca.crt
bash "$SOURCE_DIR/check-cert.sh"
curl --noproxy '*' --cacert "$C/ca.crt" --resolve cloudapp.test:443:127.0.0.1 \
    -fsS https://cloudapp.test/status
