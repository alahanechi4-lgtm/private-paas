#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
for n in 1 2 3 4 5; do apt-get update && break; sleep 5; done
apt-get install -y nginx git curl
case "$1" in
  flask|django) apt-get install -y python3-venv python3-pip ;;
  nodejs) curl -fsSL https://deb.nodesource.com/setup_20.x | bash - && apt-get install -y nodejs ;;
  laravel) apt-get install -y php-fpm php-cli php-mbstring php-xml php-curl php-sqlite3 php-zip unzip composer ;;
esac
