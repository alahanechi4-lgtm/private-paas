#!/bin/bash
set -e
FW="$1"; REPO="$2"; BRANCH="$3"; DIR=/opt/app
id appuser >/dev/null 2>&1 || useradd -r -m appuser
rm -rf $DIR
git clone --depth 1 -b "$BRANCH" "$REPO" $DIR
cd $DIR
PROXY='location / { proxy_pass http://127.0.0.1:8000; proxy_set_header Host $host; }'
START=""
case "$FW" in
  static) LOC="root $DIR; index index.html;" ;;
  flask|django)
    python3 -m venv venv
    venv/bin/pip install gunicorn
    if [ -f requirements.txt ]; then venv/bin/pip install -r requirements.txt; else venv/bin/pip install "$FW"; fi
    if [ "$FW" = django ]; then
      MOD=$(find . -name wsgi.py -not -path './venv/*' | head -1 | sed 's|^\./||; s|\.py$||; s|/|.|g')
      venv/bin/python manage.py migrate --noinput
      START="$DIR/venv/bin/gunicorn -b 127.0.0.1:8000 $MOD:application"
    else
      START="$DIR/venv/bin/gunicorn -b 127.0.0.1:8000 app:app"
    fi
    LOC="$PROXY" ;;
  nodejs) npm install; START="/usr/bin/npm start"; LOC="$PROXY" ;;
  laravel)
    COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --no-interaction
    [ -f .env ] || cp .env.example .env
    php artisan key:generate --force
    SOCK=$(ls /run/php/php*-fpm.sock | head -1)
    LOC="root $DIR/public; index index.php; location / { try_files \$uri \$uri/ /index.php?\$query_string; } location ~ \.php\$ { include snippets/fastcgi-php.conf; fastcgi_pass unix:$SOCK; }" ;;
esac
chown -R appuser:appuser $DIR
[ "$FW" = laravel ] && chown -R www-data $DIR/storage $DIR/bootstrap/cache
if [ -n "$START" ]; then
  cat > /etc/systemd/system/app.service <<UNIT
[Unit]
After=network.target
[Service]
User=appuser
WorkingDirectory=$DIR
Environment=PORT=8000
ExecStart=$START
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload
  systemctl enable --now app
fi
echo "server { listen 80 default_server; $LOC }" > /etc/nginx/sites-available/default
nginx -t && systemctl restart nginx
