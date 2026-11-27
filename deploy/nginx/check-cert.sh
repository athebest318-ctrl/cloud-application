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
