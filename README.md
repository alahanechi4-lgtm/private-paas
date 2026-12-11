# Mon projet PaaS (PFE GLSI)

C’est une petite plateforme que j’utilise pour mettre en ligne un site à partir d’un lien GitHub. Elle tourne sur Proxmox.

Je remplis un formulaire, Terraform crée un conteneur, puis des scripts installent ce qu’il faut et lancent le site.

## Fichiers
- `app.py` : le serveur Flask
- `templates/` : la page web
- `terraform/` : la création des machines
- `scripts/` : l’installation sur la machine

## Pour lancer (sur pve1)
```
bash setup.sh   # la première fois
bash start.sh
```
Puis ouvrir http://192.168.1.50:5000

## Ce que j’ai testé
Site statique, application Flask et suppression.
Je n’ai pas encore testé Django, Node.js, Laravel et les machines virtuelles.
