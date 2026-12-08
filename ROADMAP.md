# Inception of Things — Rebuild Roadmap (GitHub only)

Learn by rebuilding. Build in `p1/`, `p2/`, `p3/` at the repo root; `iot/` is the old
solution, keep it in `.gitignore` and use it only to compare after yours works.

No bonus: the subject's extra is GitLab, so the three parts must be flawless.

Replace `mhrima` with your 42 login everywhere; replace `pix3l-p33p3r` with your GitHub user.

---

## Big picture

```
 PART 1            PART 2             PART 3
 ───────           ──────             ──────
 Vagrant           Vagrant            Docker (rootful)
    │                 │                  │
 VirtualBox        VirtualBox          k3d  ── nodes are containers
    │                 │                  │
 K3s               K3s + Traefik      K3s + Argo CD
 server+agent      3 apps by Host     app from GitHub
    │                 │                  │
 kubectl get nodes curl -H Host:       curl :8888 → v1 → v2

 192.168.56.110/111  192.168.56.110    localhost:8888
```

```
 Why p1 and p2 cannot run at the same time: same IP 192.168.56.110.
   make p2  ──► destroys the p1 VMs first
```

---

## Host gate (once)

```sh
ls -l /dev/vboxdrv /dev/kvm     # both must exist for parts 1-2
VBoxManage list vms             # no warning
docker info | grep -i rootless  # must print nothing for part 3
free -g; df -h /                # ≥ 6 GB RAM, ≥ 15 GB free
```

Fix:

```
 /dev/vboxdrv missing ──► sudo /sbin/vboxconfig
 rootless docker      ──► run part 3 on a host with rootful Docker
 no /dev/kvm + no VT-x ─► enable nested virtualization
```

---

## Phase 1 — K3s + Vagrant

Goal: two VMs, `.110` server, `.111` agent, `kubectl get nodes` → 2 ready.

### Concept

```
 vagrant up
   ├─ box download (once)         cloud-image/ubuntu-24.04
   ├─ VBoxManage clone → VM "mhrimaS"
   ├─ NIC1 NAT            10.0.2.15    → internet, ssh
   ├─ NIC2 host-only      192.168.56.110
   ├─ provisioner "file"  confs/server.yaml → /tmp/k3s.yaml
   └─ provisioner "shell" scripts/server.sh
                             └─ curl get.k3s.io | K3S_TOKEN=… sh -s - server
                                  └─ systemd unit k3s → API :6443
```

```
 mhrimaS (server)                    mhrimaSW (agent)
 ┌────────────────────────┐          ┌──────────────────────┐
 │ kube-apiserver :6443   │◄─ join ──│ k3s-agent (kubelet)  │
 │ scheduler/controller   │  token   │ containerd           │
 │ sqlite + kubelet       │          │ pods only            │
 └────────────────────────┘          └──────────────────────┘
   kubectl only here
```

### Files

```
 p1/
 ├── Vagrantfile
 ├── confs/{server.yaml,worker.yaml,cluster-token}
 └── scripts/{server.sh,worker.sh}
```

### Do (in this order, validate between each)

**1. One VM, no K3s.** `p1/Vagrantfile`:

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "cloud-image/ubuntu-24.04"
  config.vm.boot_timeout = 900
  config.vm.define "mhrimaS" do |s|
    s.vm.hostname = "mhrimaS"
    s.vm.network "private_network", ip: "192.168.56.110"
    s.vm.provider "virtualbox" do |vb|
      vb.name = "mhrimaS"; vb.memory = 1024; vb.cpus = 1; vb.linked_clone = true
    end
  end
end
```

```sh
cd p1 && vagrant up && vagrant status
```

**2. Add the server.** `confs/server.yaml`:

```yaml
node-ip: 192.168.56.110
advertise-address: 192.168.56.110
write-kubeconfig-mode: "0644"
tls-san: [192.168.56.110]
disable: [traefik, servicelb, metrics-server, local-storage]
disable-helm-controller: true
disable-network-policy: true
```

`scripts/server.sh` — the parts that matter:

```bash
IFACE="$(ip -o -4 addr show to 192.168.56.110 | awk '{print $2}')"
install -D -m 0644 /tmp/k3s.yaml /etc/rancher/k3s/config.yaml
curl -sfL https://get.k3s.io | K3S_TOKEN="$TOKEN" sh -s - server --flannel-iface "$IFACE"
kubectl wait --for=condition=Ready node --all --timeout=180s
```

Add the `file` provisioner for `confs/server.yaml`, then:

```sh
vagrant reload --provision
vagrant ssh mhrimaS -c 'kubectl get nodes -o wide'
```

**3. Add the worker.** `confs/worker.yaml`:

```yaml
server: https://192.168.56.110:6443
node-ip: 192.168.56.111
```

`scripts/worker.sh` is the same script with `agent` instead of `server`, no config
`disable:` list, then `systemctl is-active k3s-agent`.

Token: `SecureRandom.hex(32)` in the Vagrantfile → `confs/cluster-token` (git-ignored) →
passed as an argument to both scripts.

### Validate

```sh
cd p1
vagrant status
vagrant ssh mhrimaS  -c 'hostname; ip -4 a show enp0s8; kubectl get nodes -o wide'
vagrant ssh mhrimaSW -c 'hostname; ip -4 a show enp0s8; systemctl is-active k3s-agent'
curl -k https://192.168.56.110:6443/readyz; echo
```

| Check | Expect |
|---|---|
| `vagrant status` | both `running` |
| nodes | 2 rows, both `Ready` |
| role of server | `control-plane` |
| INTERNAL-IP | `.110`, `.111` |
| node names | lowercase, hostnames keep capitals |
| `/readyz` from host | `ok` |
| ssh to `.110` | no password |

### Pitfalls

```
 agent never joins ──► token mismatch | wrong server IP | clock skew
 NotReady          ──► flannel on NAT IP → --flannel-iface enp0s8
 OOM / slow        ──► keep the disable: list, 1 GB swap
 name exists       ──► vagrant destroy -f; VBoxManage list vms
```

---

## Phase 2 — Three apps + Ingress

Goal: `curl -H "Host: app1.com" http://192.168.56.110` → `app1`, default → `app3`.

### Concept

```
 request
   │  Host: app1.com
   ▼
 Traefik (Ingress controller, :80 inside VM)
   │  reads Ingress rules
   ├── app1.com ──► Service app1 ──► 1 pod (nginx)
   ├── app2.com ──► Service app2 ──► 3 pods (nginx)
   └── anything ──► Service app3 ──► 1 pod  (rule with no host)

 object chain per app:
 ConfigMap (index.html) ──► Deployment (pods mount it) ──► Service (stable VIP)
                                                              ▲
                                                         Ingress routes here
```

```
 Layer            Beginner meaning
 ───────────────────────────────────────────────
 Pod              one container + its network address
 Deployment       keeps N pods alive, replaces dead ones
 Service          fixed DNS name/IP in front of pods
 Ingress          list of Host/path → Service rules
 IngressClass     which controller serves those rules (traefik)
```

### Files

```
 p2/
 ├── Vagrantfile                # 1 VM, .110, K3s WITH Traefik
 ├── confs/
 │   ├── app1.yaml  app2.yaml  app3.yaml
 │   └── ingress.yaml
 └── scripts/
     ├── server.sh              # like p1, but do NOT disable traefik
     └── deploy.sh              # apply + wait + curl checks
```

### Do

1. Copy `p1` → `p2`, delete the worker block, and in `confs/server.yaml` keep Traefik:
   `disable: [metrics-server, local-storage]`.
2. `confs/app1.yaml` (3 documents in one file):

```yaml
apiVersion: v1
kind: ConfigMap
metadata: {name: app1-html}
data:
  index.html: "<h1>app1</h1>"
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: app1}
spec:
  replicas: 1
  selector: {matchLabels: {app: app1}}
  template:
    metadata: {labels: {app: app1}}
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports: [{containerPort: 80}]
          volumeMounts: [{name: html, mountPath: /usr/share/nginx/html}]
      volumes: [{name: html, configMap: {name: app1-html}}]
---
apiVersion: v1
kind: Service
metadata: {name: app1}
spec:
  selector: {app: app1}
  ports: [{port: 80, targetPort: 80}]
```

3. `app2.yaml` and `app3.yaml` are copies; differences:

```
        app1        app2        app3
 name   app1        app2        app3
 html   <h1>app1</h1>  app2     app3
 replicas 1          3          1
```

4. `confs/ingress.yaml` — two host rules plus a catch-all with **no** `host:`:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata: {name: iot-ingress}
spec:
  ingressClassName: traefik
  rules:
    - host: app1.com   # → app1
    - host: app2.com   # → app2
    -                  # → app3 (default)
```

Full form of each rule:

```yaml
    host: app1.com
    http:
      paths:
        - {path: /, pathType: Prefix,
           backend: {service: {name: app1, port: {number: 80}}}}
```

5. `scripts/deploy.sh`: wait for `deploy/traefik` in `kube-system`, apply the 4 files,
   `kubectl rollout status`, then the 3 curl checks. Set `KUBECONFIG=/etc/rancher/k3s/k3s.yaml`.

### Validate

Inside the VM:

```sh
vagrant ssh mhrimaS
kubectl get all
kubectl get all -n kube-system | head
kubectl get ingress
kubectl get deploy app2 -o jsonpath='{.spec.replicas}{"\n"}'
```

From the host:

```sh
curl -H "Host: app1.com"    http://192.168.56.110   # <h1>app1</h1>
curl -H "Host: app2.com"    http://192.168.56.110   # <h1>app2</h1>
curl                        http://192.168.56.110   # <h1>app3</h1>
curl -H "Host: nope.com"    http://192.168.56.110   # <h1>app3</h1>
```

| Check | Expect |
|---|---|
| `kubectl get ingress` | `iot-ingress`, `ADDRESS` filled |
| `app2` deploy | `3/3` |
| `kubectl get svc` | 3 ClusterIP services |
| kill a pod | `kubectl delete pod <app2-pod>` → new pod appears |
| all 4 curls | app1, app2, app3, app3 |
| browser | add `192.168.56.110 app1.com app2.com` to `/etc/hosts` |

### Pitfalls

```
 404 from Traefik ──► ingressClassName typo, or Ingress never applied
 everything → app3 ──► catch-all rule is ABOVE the host rules (order matters)
 connection refused ─► Traefik disabled in server.yaml
 Host header lost  ──► curl needs -H "Host: …"; bare IP has no host → default rule
 502 ───────────────► Service selector ≠ pod labels, or targetPort wrong
```

---

## Phase 3 — K3d + Argo CD + GitHub

Goal: push `v2` to GitHub, cluster updates itself, `curl :8888` says `v2`.

### Concept

```
 K3s vs K3d
   K3s: node = virtual machine      (or bare metal)
   K3d: node = Docker container     (k3s inside Docker, seconds to start)

 cluster "iot" (k3d)
   ┌──────────────────────────────────────────────┐
   │ docker containers: server-0 (+ serverlb)     │
   │  ├── ns argocd  → Argo CD watches GitHub     │
   │  └── ns dev     → deployment "playground"    │
   └──────────────────────────────────────────────┘
        ▲                       │
        │ git pull every 3 min  │ kubectl apply (inside Argo)
   github.com/<you>/mhrima-iot ─┘
        ▲
        └── git push (tag v2)  ← you, never kubectl apply by hand

 traffic: localhost:8888 ─► k3d loadbalancer ─► svc ─► pod wil42/playground:8888
```

```
 submit flows

  git push      Argo CD (3 min)      Kubernetes          you
  ────────►     detects diff   ──►   rolling update ──►  curl :8888 = v2
                OutOfSync → Synced
```

### Files

```
 p3/
 ├── confs/
 │   ├── k3d.yaml            cluster iot, hostPort 8888 → loadbalancer
 │   ├── cluster.env         names: iot, argocd, dev, 8888
 │   ├── application.yaml    Argo CD Application (repoURL filled at runtime)
 │   └── gitops/             ← what lives in the GitHub repo
 │       ├── deployment.yaml  wil42/playground:v1
 │       └── README.md
 └── scripts/
     ├── install.sh          docker, kubectl, k3d
     └── setup.sh            cluster + ns + Argo CD + Application
```

### Do

1. `confs/k3d.yaml`:

```yaml
apiVersion: k3d.io/v1alpha5
kind: Simple
metadata: {name: iot}
servers: 1
agents: 0
ports:
  - port: 8888:8888
    nodeFilters: [loadbalancer]
options: {k3d: {wait: true}}
```

2. `k3d cluster create --config confs/k3d.yaml` → `kubectl get nodes` → 1 Ready.

3. Namespaces: `argocd`, `dev`.

4. Argo CD (server-side apply, the CRD is too big for client-side):

```sh
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd wait --for=condition=Available deploy --all --timeout=600s
```

5. GitHub repo, **public**, name contains your login: `mhrima-iot`, holding
   `deployment.yaml` (Deployment + Service, namespace `dev`, image `wil42/playground:v1`,
   port 8888) and a README. Push it.

6. `confs/application.yaml`:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata: {name: mhrima-playground, namespace: argocd}
spec:
  project: default
  source:
    repoURL: https://github.com/pix3l-p33p3r/mhrima-iot.git
    targetRevision: HEAD
    path: .
  destination: {server: https://kubernetes.default.svc, namespace: dev}
  syncPolicy:
    automated: {prune: true, selfHeal: true}
    syncOptions: [CreateNamespace=true]
```

7. `kubectl apply -f confs/application.yaml`, wait, then `curl http://localhost:8888/`
   → `{"status":"ok","message":"v1"}`.

### Validate

```sh
kubectl get ns                       # argocd, dev, kube-system…
kubectl get pods -n dev              # playground 1/1 Running
kubectl get application -n argocd    # SYNC STATUS Synced, HEALTH Healthy
curl http://localhost:8888/          # v1
```

Version change (do it by hand, it is the defense demo):

```sh
git clone https://github.com/pix3l-p33p3r/mhrima-iot.git /tmp/gitops
cd /tmp/gitops
sed -i 's/playground:v1/playground:v2/' deployment.yaml
git commit -am v2 && git push
```

Then, within 3 minutes (or click Refresh in the UI):

```sh
kubectl get pods -n dev              # new pod, old one terminated
curl http://localhost:8888/          # v2
```

Argo CD UI:

```sh
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n argocd port-forward svc/argocd-server 8080:443
# https://localhost:8080  user admin
```

| Check | Expect |
|---|---|
| `kubectl get nodes` | 1 node, k3d container |
| namespaces | `argocd` + `dev` |
| app state | `Synced` / `Healthy` |
| `curl :8888` | v1, then v2 after push |
| `kubectl get deploy -n dev -o wide` | image tag follows git |
| repoURL | `kubectl get app -n argocd -o yaml \| grep repoURL` → your public repo |

### Pitfalls

```
 port 8888 busy        ──► stop the process; k3d cluster delete iot
 Argo stuck OutOfSync  ──► repo private | wrong path | wrong branch
 "Unknown" health      ──► pod ImagePullBackOff: check tag on Docker Hub
 selfHeal surprises    ──► manual kubectl edit is reverted by design
 rootless Docker       ──► k3d hangs; needs rootful Docker
 app not reachable     ──► Service type LoadBalancer + k3d port mapping
```

---

## Hardening before defense

```
 1  git clone <repo> /tmp/clean && cd /tmp/clean    # empty-machine test
 2  make clean && make p1 && make p2 && make p3     # full run, note timings
 3  p1 → p2 → p3 in that order                       # same IP conflict
 4  demo v1 → v2 → v1 through git only
 5  answer in one sentence each: K3s, Vagrant, K3d, GitOps, Ingress, namespace, pod
```

| Question | 1-line answer |
|---|---|
| K3s | certified Kubernetes in one binary; server = control plane, agent = workloads |
| Vagrant | creates VMs from a text file: box → provider → provisioners |
| K3d | K3s nodes as Docker containers, no VM |
| GitOps | git is the desired state; Argo CD diffs it against the cluster and syncs |
| Ingress | HTTP routing rules; controller (Traefik) executes them |
| namespace | named isolation group inside a cluster |
| pod | smallest unit: container(s) + one network identity |

---

## Time plan

```
 day 1  phase 1  (2-3 h: box download, networking, join debugging)
 day 2  phase 2  (2-3 h: manifests, Traefik, curls)
 day 3  phase 3  (3-4 h: k3d, Argo CD, GitHub repo, v1→v2)
 day 4  clean rebuild from an empty clone + defense drill
```
