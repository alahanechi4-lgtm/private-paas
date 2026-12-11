#!/bin/bash
# Run once on pve1:  bash setup.sh
set -e
cd "$(dirname "$0")"
pvecm expected 1 >/dev/null 2>&1 || true
apt-get update || true
apt-get install -y python3-flask
[ -f ~/.ssh/id_ed25519 ] || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
pveam update
T=$(pveam available --section system | awk '/ubuntu-24.04-standard/{print $2}' | tail -1)
pveam download local "$T"
pveum user token remove root@pam paas >/dev/null 2>&1 || true
TOKEN=$(pveum user token add root@pam paas --privsep 0 --output-format json | python3 -c 'import sys,json;print(json.load(sys.stdin)["value"])')
mkdir -p /root/.tfcache
cat > env.sh <<E
export PROXMOX_VE_API_TOKEN='root@pam!paas=$TOKEN'
export LXC_TEMPLATE='local:vztmpl/$T'
export TF_PLUGIN_CACHE_DIR=/root/.tfcache
E
chmod 600 env.sh
echo "SETUP OK. Now run:  bash start.sh"
