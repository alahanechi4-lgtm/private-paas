import json, os, re, shutil, subprocess, threading, uuid
from flask import Flask, request, jsonify, render_template, Response

BASE = os.path.dirname(os.path.abspath(__file__))
DEPLOY = os.path.join(BASE, "deployments"); DB = os.path.join(BASE, "db.json")
os.makedirs(DEPLOY, exist_ok=True)
FRAMEWORKS = ["static", "flask", "django", "nodejs", "laravel"]
SIZES = {"small": (1, 512, 4), "medium": (1, 768, 6), "large": (2, 1024, 8)}
IPS = [f"192.168.1.{i}" for i in range(60, 71)]
GATEWAY = os.getenv("GATEWAY", "192.168.1.1")
lock = threading.Lock()
app = Flask(__name__)

def load():
    return json.load(open(DB)) if os.path.exists(DB) else {}

def update(i, **kw):
    with lock:
        db = load(); db.setdefault(i, {}).update(kw)
        json.dump(db, open(DB, "w"), indent=2)

@app.before_request
def auth():
    pwd = os.getenv("UI_PASSWORD")
    a = request.authorization
    if pwd and not (a and a.password == pwd):
        return Response("Login required", 401, {"WWW-Authenticate": 'Basic realm="PaaS"'})

def tf(i, *args):
    d = os.path.join(DEPLOY, i)
    with open(os.path.join(d, "deploy.log"), "a") as log:
        return subprocess.run(["terraform", *args, "-no-color", "-input=false"],
                              cwd=d, stdout=log, stderr=subprocess.STDOUT).returncode == 0

def run_deploy(i):
    update(i, status="deploying")
    ok = tf(i, "init") and tf(i, "apply", "-auto-approve")
    update(i, status="online" if ok else "failed")

def run_destroy(i):
    update(i, status="deleting")
    if tf(i, "destroy", "-auto-approve"):
        with lock:
            db = load(); db.pop(i, None); json.dump(db, open(DB, "w"), indent=2)
        shutil.rmtree(os.path.join(DEPLOY, i))
    else:
        update(i, status="failed")

@app.get("/")
def index():
    return render_template("index.html")

@app.post("/api/deploy")
def deploy():
    p = request.get_json(silent=True) or {}
    name, repo = str(p.get("name", "")), str(p.get("repo", ""))
    branch, fw = str(p.get("branch") or "main"), p.get("framework")
    mtype, size = p.get("machine_type"), p.get("size", "small")
    if not re.fullmatch(r"[a-z][a-z0-9-]{1,30}", name): return jsonify(error="Invalid name (a-z, 0-9, -)"), 400
    if not re.fullmatch(r"https://github\.com/[\w.-]+/[\w.-]+/?", repo): return jsonify(error="Invalid GitHub URL"), 400
    if not re.fullmatch(r"[A-Za-z0-9_][\w./-]{0,60}", branch): return jsonify(error="Invalid branch"), 400
    if fw not in FRAMEWORKS or size not in SIZES or mtype not in ("lxc", "vm"): return jsonify(error="Invalid choice"), 400
    if mtype == "vm" and not os.getenv("VM_TEMPLATE_ID"): return jsonify(error="No VM template configured yet"), 400
    i = uuid.uuid4().hex[:8]
    with lock:
        db = load()
        used = {d["ip"] for d in db.values()}
        ip = next((x for x in IPS if x not in used), None)
        if not ip: return jsonify(error="No free IP address"), 400
        db[i] = dict(id=i, name=name, framework=fw, machine_type=mtype, ip=ip, status="pending")
        json.dump(db, open(DB, "w"), indent=2)
    d = os.path.join(DEPLOY, i); os.makedirs(d)
    shutil.copy(os.path.join(BASE, "terraform", "main.tf"), d)
    cpu, ram, disk = SIZES[size]
    json.dump(dict(name=name, machine_type=mtype, framework=fw, repo=repo.rstrip("/"), branch=branch,
                   ip=ip, gateway=GATEWAY, cores=cpu, memory=ram, disk=disk,
                   lxc_template=os.getenv("LXC_TEMPLATE"), vm_template_id=int(os.getenv("VM_TEMPLATE_ID") or 0),
                   ssh_public_key=open(os.path.expanduser("~/.ssh/id_ed25519.pub")).read().strip(),
                   ssh_private_key_file=os.path.expanduser("~/.ssh/id_ed25519"),
                   scripts_dir=os.path.join(BASE, "scripts")),
              open(os.path.join(d, "terraform.tfvars.json"), "w"))
    threading.Thread(target=run_deploy, args=(i,)).start()
    return jsonify(id=i), 202

@app.get("/api/deployments")
def deployments():
    return jsonify(list(load().values()))

@app.get("/api/deployments/<i>")
def one(i):
    d = load().get(i)
    return jsonify(d) if d else (jsonify(error="Not found"), 404)

@app.get("/api/deployments/<i>/logs")
def logs(i):
    if i not in load(): return jsonify(error="Not found"), 404
    f = os.path.join(DEPLOY, i, "deploy.log")
    return jsonify(log="".join(open(f).readlines()[-60:]) if os.path.exists(f) else "")

@app.delete("/api/deployments/<i>")
def delete(i):
    d = load().get(i)
    if not d: return jsonify(error="Not found"), 404
    if d["status"] in ("pending", "deploying", "deleting"): return jsonify(error="Busy, wait"), 409
    threading.Thread(target=run_destroy, args=(i,)).start()
    return jsonify(ok=True), 202

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
