# Private PaaS (Proxmox, Terraform, Flask)
Deploy a web app from a GitHub repository into an LXC container or VM.

    bash setup.sh   # once, on the Proxmox node pve1
    bash start.sh   # then open http://192.168.1.50:5000

Frameworks: static, Flask, Django, Node.js, Laravel. VM mode needs a cloud-init template (set VM_TEMPLATE_ID).
