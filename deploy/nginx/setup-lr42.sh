#!/bin/bash
set -euo pipefail
cd /opt/cloud-application/deploy
mkdir -p nginx
D=/etc/nginx/tls/cloudapp
C=/etc/cloud-application/pki/ca
S=/etc/nginx/sites-available/cloudapp
install -d -m 700 "$D" "$C"
docker compose ps
nginx -v
cp -n .env .env.lr42.bak
sed -i 's/^APP_PUBLISH_IP=.*/APP_PUBLISH_IP=127.0.0.1/' .env
docker compose config -q
docker compose up -d --no-deps app
docker compose port app 8000 | grep '127.0.0.1:8080'
for i in {1..45}; do curl -fsS http://127.0.0.1:8080/status && break; sleep 1; done
cat > nginx/proxy.inc <<'PROXY'
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 5s;
        proxy_read_timeout 30s;
    }
PROXY
{ echo 'server {';
echo '    listen 80;
    server_name cloudapp.test;
    access_log /var/log/nginx/cloudapp.access.log;
    error_log /var/log/nginx/cloudapp.error.log;';
cat nginx/proxy.inc; echo '}'; } > "$S"
ln -sfn "$S" /etc/nginx/sites-enabled/cloudapp
nginx -t && systemctl reload nginx
sleep 1
curl -fsS -H 'Host: cloudapp.test' http://127.0.0.1/status
cp "$S" "$S.http.bak"
cat > nginx/cloudapp.ext <<'EXT'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:cloudapp.test
EXT
install -m 644 nginx/cloudapp.ext "$D/cloudapp.ext"
if [ ! -e "$C/ca.key" ]; then openssl genrsa -out "$C/ca.key" 3072; fi
if [ ! -e "$C/ca.crt" ]; then openssl req -x509 -new -key "$C/ca.key" -sha256 -days 365 -out "$C/ca.crt" -subj '/CN=Cloud Application Lab CA' -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign'; fi
if [ ! -e "$D/cloudapp.key" ]; then openssl genrsa -out "$D/cloudapp.key" 2048; fi
chmod 600 "$C/ca.key" "$D/cloudapp.key"
openssl req -new -key "$D/cloudapp.key" -out "$D/cloudapp.csr" -subj '/CN=cloudapp.test'
openssl x509 -req -in "$D/cloudapp.csr" -CA "$C/ca.crt" -CAkey "$C/ca.key" -CAcreateserial -out "$D/cloudapp.crt" -days 90 -sha256 -extfile nginx/cloudapp.ext
openssl verify -CAfile "$C/ca.crt" "$D/cloudapp.crt"
openssl x509 -in "$D/cloudapp.crt" -noout -dates -issuer -ext subjectAltName
{ cat <<'CONF'
server {
    listen 80;
    server_name cloudapp.test;
    access_log /var/log/nginx/cloudapp.access.log;
    return 301 https://cloudapp.test$request_uri;
}
server {
    listen 443 ssl;
    server_name cloudapp.test;
    ssl_certificate /etc/nginx/tls/cloudapp/cloudapp.crt;
    ssl_certificate_key /etc/nginx/tls/cloudapp/cloudapp.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:CloudApp:10m;
    ssl_session_timeout 10m;
    access_log /var/log/nginx/cloudapp.access.log;
    error_log /var/log/nginx/cloudapp.error.log;
CONF
cat nginx/proxy.inc; echo '}'; } > nginx/cloudapp.conf
install -m 644 nginx/cloudapp.conf "$S"
nginx -t && systemctl reload nginx
install -m 644 "$C/ca.crt" /home/student/cloudapp-lab-ca.crt
cat > nginx/check-cert.sh <<'CHECK'
#!/bin/bash
set -eu
cert=/etc/nginx/tls/cloudapp/cloudapp.crt
openssl x509 -in "$cert" -noout -enddate
if openssl x509 -in "$cert" -noout -checkend 2592000; then
    echo 'Certificate status: OK'
else
    echo 'WARNING: Certificate expires within 30 days'
    exit 1
fi
CHECK
chmod 755 nginx/check-cert.sh
nginx/check-cert.sh
