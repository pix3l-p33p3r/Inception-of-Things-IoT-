_This project has been created as part of the 42 curriculum by elel-yak._

# Inception-of-Things

42 IoT subject v4.0. Login **elel-yak** (not wil). Hostnames **elel-yakS** / **elel-yakSW**.

## Build

Host needs Vagrant + VirtualBox for p1/p2. p3/bonus run on the host (or the bonus VM) and need Docker.

```sh
make p1            # p1/Vagrantfile → two VMs, K3s server + agent
make p2            # p2/Vagrantfile → one VM, three apps + Ingress
make p3-install    # docker, k3d, kubectl, helm, argocd
make p3            # k3d cluster, namespaces argocd + dev, Argo CD
make p3-sync       # copy p3/confs/gitops → https://github.com/pix3l-p33p3r/elel-yak-iot
make bonus         # official GitLab chart in namespace gitlab, then point Argo at it
```

Equivalent without the Makefile:

```sh
cd p1 && vagrant up
cd p2 && vagrant up
./p3/scripts/install.sh && ./p3/scripts/setup.sh
./p3/scripts/push-gitops.sh
./bonus/scripts/install.sh && ./bonus/scripts/setup.sh
```

p1/p2 boxes: Ubuntu 22.04 (`ubuntu/jammy64`), **1 CPU**, **1024 MB** each. SSH is the Vagrant key (`vagrant ssh elel-yakS`, no password).

## Subject example

Subject Vagrantfile (broken nesting — `config.vm.provision` inside `define` applies to every machine). Do not copy it. Ours puts each `provision` on the machine object.

Expected p2:

```sh
curl -H "Host: app1.com" http://192.168.56.110
curl -H "Host: app2.com" http://192.168.56.110
curl http://192.168.56.110
```

`app1` / `app2` / `app3`. app2 is 3 replicas. The Ingress is required; the subject screenshots hide it on purpose.

Expected p3 (Wil's image, not a homemade Docker Hub repo):

```sh
kubectl get ns          # argocd, dev
kubectl get pods -n dev
curl http://localhost:8888/
# {"status":"ok", "message": "v1"}
```

Then change the tag in git and wait for Argo:

```sh
make p3-v2
# or: sed + git push on https://github.com/pix3l-p33p3r/elel-yak-iot
curl http://localhost:8888/
# {"status":"ok", "message": "v2"}
```

## Options

```
make p1 | p2 | p3-install | p3 | p3-sync | p3-v1 | p3-v2
make bonus-install | bonus
make check
make clean-p1 | clean-p2 | clean-p3 | clean-bonus
```

- `p3-sync` — one command: copy `p3/confs/gitops/` into `elel-yak-iot` and push. Argo has automated sync.
- `p3-v1` / `p3-v2` — rewrite `wil42/playground:v*` in that copy and push.
- Bonus GitLab is optional and **RAM-heavy**. Values are already small. Do not run it on the 1 GB p1/p2 VMs. `bonus/Vagrantfile` is 8 GB / 4 CPU if you want an isolated box.

Passwordless SSH from the host:

```sh
cd p1 && vagrant ssh elel-yakS
cd p1 && vagrant ssh elel-yakSW
ssh -i p1/.vagrant/machines/elel-yakS/virtualbox/private_key vagrant@192.168.56.110
```

## Tests

```sh
make check
```

`scripts/check` verifies the folder layout, the README first line, hostnames/IPs, `wil42/playground`, the GitOps URL, no terraform/AWS, no committed tokens. If `ruby` is installed it runs `ruby -c` on every Vagrantfile and parses YAML. If `kubectl` is installed it `apply --dry-run=client` the p2/p3 manifests.

Vagrant is not started in CI. After `make p1` / `make p2` / `make p3` on a real host:

```sh
# p1
vagrant ssh elel-yakS -c "kubectl get nodes -o wide"

# p2
curl -s -H "Host: app1.com" http://192.168.56.110
kubectl get ingress,deploy

# p3
curl -s http://localhost:8888/
make p3-v2
curl -s http://localhost:8888/
```

## What this is

Subject v4.0, three mandatory parts plus the GitLab bonus, nothing else.

- **p1** — two Vagrant VMs, K3s controller + agent, kubectl, token sharing so the worker joins.
- **p2** — one Vagrant VM, K3s server, three tiny nginx apps selected by `Host` on `192.168.56.110`.
- **p3** — no Vagrant. Install script for the defense. k3d + Argo CD. App in `dev` comes from the public repo whose name contains the login: [pix3l-p33p3r/elel-yak-iot](https://github.com/pix3l-p33p3r/elel-yak-iot). Image is `wil42/playground` on port 8888, tags `v1` / `v2`.
- **bonus** — latest official GitLab Helm chart in namespace `gitlab`. Same p3 flow, but Argo reads GitLab instead of GitHub.

No paid cloud, no terraform, no AWS. Manifests live in `confs/`. Scripts live in `scripts/`.

## Pipeline

p1: host → Vagrant → `elel-yakS` (server) + `elel-yakSW` (agent), token from the Vagrantfile into both provisioners.

p2: host → Vagrant → `elel-yakS` → Traefik Ingress → app1 / app2 (×3) / app3 (default).

p3: `install.sh` → docker + k3d + kubectl → cluster `iot` → Argo CD → GitHub `elel-yak-iot` → `wil42/playground` on `:8888`.

```mermaid
flowchart LR
  subgraph p1 [p1]
    H1[host] --> V1[Vagrant]
    V1 --> S["elel-yakS 192.168.56.110"]
    V1 --> W["elel-yakSW 192.168.56.111"]
    S -->|token| W
  end
  subgraph p2 [p2]
    H2[host] --> V2[Vagrant]
    V2 --> S2["elel-yakS 192.168.56.110"]
    S2 --> I[Ingress]
    I -->|Host app1.com| A1[app1]
    I -->|Host app2.com| A2["app2 x3"]
    I -->|else| A3[app3]
  end
  subgraph p3 [p3 and bonus]
    Inst[install.sh] --> D[docker k3d kubectl]
    D --> C[k3d cluster iot]
    C --> NS[ns argocd + dev]
    NS --> Argo[Argo CD]
    GH["github.com/pix3l-p33p3r/elel-yak-iot"] --> Argo
    GL["GitLab ns gitlab"] -.-> Argo
    Argo --> Dev["dev / wil42/playground :8888"]
  end
```

| path | job |
| --- | --- |
| `p1/scripts/server.sh` | K3s server, kubectl, write node-token |
| `p1/scripts/worker.sh` | K3s agent, join with the shared token |
| `p2/scripts/deploy.sh` | apply apps + Ingress |
| `p3/scripts/install.sh` | docker, k3d, kubectl, helm, argocd CLI |
| `p3/scripts/setup.sh` | k3d cluster, Argo, Application |
| `p3/scripts/push-gitops.sh` | one-command copy + push to `elel-yak-iot` |
| `p3/scripts/switch-version.sh` | `v1` ↔ `v2` then push |
| `bonus/scripts/install.sh` | `helm` GitLab chart, small values |
| `bonus/scripts/setup.sh` | public GitLab project + retarget Argo |

## Layout

```
p1/Vagrantfile  p1/scripts  p1/confs
p2/Vagrantfile  p2/scripts  p2/confs
p3/scripts      p3/confs    p3/confs/gitops
bonus/Vagrantfile  bonus/scripts  bonus/confs
Makefile  README.md  scripts/check
Inception-of-Things.(IoT).en.subject.pdf
```

`p3/confs/gitops/deployment.yaml` is the copy you push to [pix3l-p33p3r/elel-yak-iot](https://github.com/pix3l-p33p3r/elel-yak-iot). Argo's `repoURL` is that public repo, path `.`.

## What works

Works: p1 two-node K3s, passwordless `vagrant ssh`, p2 Host routing + default app3 + Ingress + 3 replicas on app2, p3 install script, k3d, `argocd` / `dev`, Wil's `v1`/`v2`, `curl localhost:8888`, tag flip via git, bonus GitLab in `gitlab` with the same app.

K3s vs K3d: K3s is the cluster. K3d is K3s inside Docker. p1/p2 use K3s on VMs. p3 uses K3d and does not use Vagrant.

Does not: custom Docker Hub images, cloud VMs, extra ingress controllers, committed tokens.

GitLab warning: the official chart is large even with the reduced `bonus/confs/gitlab-values.yaml`. Expect several minutes and multiple gigabytes. If the host is small, use `bonus/Vagrantfile` or skip the bonus.

## Defense notes

- Show the **Ingress** (`kubectl get ingress -o yaml`). The subject leaves it out of the screenshots on purpose.
- p1: `kubectl get nodes -o wide` from `elel-yakS`. Worker must be Ready. Token is generated by the Vagrantfile (`p1/confs/cluster-token`, gitignored) and also copied from `/var/lib/rancher/k3s/server/node-token`.
- Interfaces are not `eth0`. Use `ip a`. Scripts pick the NIC that has `192.168.56.110` / `.111` for `--flannel-iface`.
- p2 Host tests from the **host** OS, not from inside the VM.
- p3 install script is `p3/scripts/install.sh`. Run it during the defense if the machine is clean.
- Argo UI: `kubectl -n argocd port-forward svc/argocd-server 8080:443` — user `admin`, password from `argocd-initial-admin-secret`.
- One-command GitOps push: `make p3-sync`. Version change: `make p3-v2` then `curl http://localhost:8888/`.
- Bonus: `kubectl get ns` shows `gitlab`. Same curl after Argo's `repoURL` is the in-cluster GitLab HTTP URL. Root password is the `gitlab-gitlab-initial-root-password` secret.
- Do not run p1, p2, and the bonus VM at the same time (same hostname/IP).
