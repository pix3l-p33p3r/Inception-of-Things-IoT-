_This project has been created as part of the 42 curriculum by elel-yak._

# Inception-of-Things

Subject **v4.1**. Login **elel-yak**. The subject file in this repo is `iot-en.subject.pdf`.

The 42 host has no sudo. One headless Ubuntu VM, the lab, is the machine you defend from. Part 1 and part 2 are Vagrant VMs started inside it. Part 3 and the bonus run on the lab itself.

![A person working inside a glass room that holds the machines](docs/lab-room.jpg)

## Where you sit

```mermaid
flowchart TB
  host["42 host — no sudo<br/>make lab / make lab-ssh"]
  lab["Lab VM elel-yak<br/>192.168.57.10<br/>sudo, Docker, Vagrant"]

  host -->|SSH| lab

  subgraph inner ["Started inside the lab VM"]
    p1s["p1 elel-yakS<br/>192.168.56.110<br/>K3s server"]
    p1w["p1 elel-yakSW<br/>192.168.56.111<br/>K3s agent"]
    p2["p2 elel-yakS<br/>192.168.56.110<br/>app1, app2 x3, app3"]
  end

  lab --> p1s
  lab --> p1w
  lab --> p2

  k3d["k3d on the lab VM<br/>no Vagrant"]
  lab --> k3d
  k3d --> argocd["namespace argocd"]
  k3d --> dev["namespace dev<br/>wil42/playground :8888"]
  k3d --> gitlab["namespace gitlab<br/>bonus"]
  gh["GitHub pix3l-p33p3r/elel-yak-iot"] --> argocd
  gitlab --> argocd
  argocd --> dev
```

Part 1 and part 2 are never up together. Both use the name `elel-yakS` and `192.168.56.110`. Destroy one before starting the other. Leave part 3 up for the bonus.

`192.168.56.110` answers only inside the lab. On the 42 host that address is not the part 2 app. The lab is `192.168.57.10`, a different subnet, so the inner host-only network can exist.

| Where | Prompt | Commands |
| --- | --- | --- |
| 42 host | your normal terminal | `make lab`, `make lab-ssh`, `make fclean` |
| Lab VM | `vagrant@elel-yak` | `vagrant`, `kubectl`, `curl`, the part 3 and bonus scripts |

There is no desktop. Checks are `curl` in the SSH session. Ports `8080` and `8888` are forwarded to the 42 host, so the Argo CD UI and the part 3 curl also work as `localhost` on the host once part 3 is up.

## How each part works

```mermaid
flowchart LR
  subgraph p1 [p1]
    H1[lab VM] --> V1[Vagrant]
    V1 --> S["elel-yakS 192.168.56.110"]
    V1 --> W["elel-yakSW 192.168.56.111"]
    S -->|token| W
  end
  subgraph p2 [p2]
    H2[lab VM] --> V2[Vagrant]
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

![Three identical cups, one server, one unbothered cat](docs/three-cups.jpg)

Part 1 is two machines and one token. Part 2 is one address and three answers, and app2 is three copies of the same page. Part 3 is GitHub to Argo CD to a pod. The bonus swaps GitHub for a GitLab that runs in the same cluster. The solid arrow is part 3. The dashed arrow is the bonus.

## 1. Start the lab

From the repo on the 42 host. First boot installs VirtualBox, Vagrant, Docker, k3d, kubectl, helm, the Argo CD CLI, and the tools below. About 15 minutes the first time, about 1 minute after that.

```sh
make lab
make lab-ssh
```

`make lab` is `cd bonus && ../scripts/vg up`. On this workstation `scripts/vg` runs Vagrant outside the nix chroot, because VirtualBox setuid does not work inside it. On a machine where `vagrant` already works, the same command uses that `vagrant`.

The box is Ubuntu 22.04 from Canonical, `config.vm.box_url` set, about 650 MB. Do not run `do-release-upgrade`. The login banner that offers 24.04 is an advertisement.

`make fclean` destroys the lab and any part 1 or part 2 VM started on the host. `make clean` does not touch the lab. Type `exit` before either one if you are still inside SSH.

```sh
make fclean
```

### Tools inside the lab

These are not installed on the 42 host. A lab built before they were added gets them with `sudo bash /iot/bonus/scripts/lab-provision.sh`.

| Command | Use |
| --- | --- |
| `jq` | Format JSON. `curl -s http://localhost:8888/ \| jq` |
| `k9s` | Cluster view. `0` is every namespace. `l` logs, `y` YAML, `q` quits. It opens on `default`, which has no pods. |
| `lazykube` | Same cluster, one screen. `Tab` changes panel. `Ctrl-c` quits. Needs a real terminal. |
| `lazydocker` | Docker containers, including the K3d nodes. |
| `lazygit` | Git, from a repo directory such as `/iot`. |

## 2. Part 1

Inside the lab. About 10 minutes the first time.

```sh
cd /iot/p1
vagrant up
vagrant ssh elel-yakS -c 'hostname; ip -4 -o addr; kubectl get nodes -o wide'
vagrant ssh elel-yakSW -c 'hostname; ip -4 -o addr; systemctl is-active k3s-agent'
```

`elel-yakS` is `192.168.56.110` on `enp0s8`, `k3s` active. `elel-yakSW` is `192.168.56.111`, `k3s-agent` active. `vagrant ssh` asks for no password. `Waiting for machine to boot` can sit still for a few minutes. Leave it.

`kubectl get nodes -o wide`:

| Column | `elel-yaks` | `elel-yaksw` |
| --- | --- | --- |
| NAME | Kubernetes lowercases the hostname. `elel-yakS` becomes `elel-yaks`. | `elel-yakSW` becomes `elel-yaksw`. |
| STATUS | `Ready` means it can run pods. | `Ready`. |
| ROLES | `control-plane` is the server. It runs the API. | empty means agent. It only runs workloads. |
| AGE | How long this node has been up. | The agent joins after the server. |
| VERSION | Same K3s build on both. | same |
| INTERNAL-IP | `192.168.56.110` on `enp0s8`. | `192.168.56.111` |
| EXTERNAL-IP | `<none>`. These VMs are not on a public network. | `<none>` |
| OS-IMAGE | Ubuntu 22.04. | same |
| KERNEL-VERSION | The guest kernel. | same |
| CONTAINER-RUNTIME | `containerd` shipped with K3s, not Docker. | same |

Destroy it before part 2: `vagrant destroy -f`.

## 3. Part 2

Inside the lab, only after part 1 is destroyed. About 10 minutes. The box is already cached.

```sh
cd /iot/p2
vagrant up
curl -s -H "Host: app1.com" http://192.168.56.110
curl -s -H "Host: app2.com" http://192.168.56.110
curl -s http://192.168.56.110
vagrant ssh elel-yakS -c 'kubectl get deploy,ingress'
```

Run one `curl` per line. Pasting them as a single line runs only the first. You want `<h1>app1`, `<h1>app2`, `<h1>app3`. Deployments are `1/1`, `3/3`, `1/1`. The Ingress hosts are `app1.com,app2.com` at `192.168.56.110`. app3 is not in that host list. It is the catch-all, which is why a curl with no `Host` still returns app3. The subject hides the Ingress in the screenshots. Show it.

`vagrant destroy -f` before part 3, so the 1 GB VM is not sitting under GitLab.

## 4. Part 3

Still inside the lab. No Vagrant. Docker and k3d are already installed. About 5 minutes, then up to 3 minutes after a git push.

```sh
cd /iot
./p3/scripts/setup.sh
kubectl get ns
kubectl get pods -n dev
curl -s http://localhost:8888/
```

Namespaces `argocd` and `dev` exist. One pod is running. The body is `{"status":"ok", "message": "v1"}`. The script prints the Argo CD admin password.

The public repo is https://github.com/pix3l-p33p3r/elel-yak-iot. It must stay public. A private repo makes Argo CD say `Repository not found`. The image is `wil42/playground`, tags `v1` and `v2`.

On the 42 host, where `gh` is logged in:

```sh
make p3-v2
```

Back in the lab, or on the host via the forwarded port:

```sh
curl -s http://localhost:8888/
```

`"v2"`, then `make p3-v1` puts the repo back so the next demo starts on `v1`. Argo CD polls about every 3 minutes. In `k9s`, `0` then the deployment, `y` shows the live object.

Argo CD in a browser. From the lab:

```sh
kubectl -n argocd port-forward --address 0.0.0.0 svc/argocd-server 8080:443
```

On the 42 host, open `https://localhost:8080`. User `admin`. Password from the setup script.

## 5. Bonus

Only after parts 1 to 3. The part 3 cluster stays up. GitLab wants about 6 GB. First boot is about 15 minutes. The lab is 8 GB and 4 CPU. If the VM aborts, it ran out of memory. `make lab` brings the disk back. Do not run `setup.sh` a second time.

```sh
cd /iot
./bonus/scripts/install.sh
./bonus/scripts/setup.sh
kubectl get pods -n gitlab
curl -s http://localhost:8888/
```

The pod reaches `1/1`. The curl is still `v1`. `jq` is inside the lab if you want it formatted. Namespace `gitlab`. Image `gitlab/gitlab-ce:latest` in `bonus/confs/gitlab.yaml`. The latest Helm chart no longer bundles PostgreSQL or Redis, so this is one Omnibus pod, not a Helm install.

`setup.sh` creates the public project `root/elel-yak-iot` and points Argo CD at that GitLab URL instead of GitHub. The root password is printed once. It is also in the pod at `/etc/gitlab/initial_root_password`. Change `v1` to `v2` in that GitLab project and curl `:8888` again.

In `k9s`: `0`, namespace `gitlab`, select the deployment, `y`.

## What the subject asks, and what this repo does not do

Asked, and present:

- Part 1: two Vagrant VMs, Ubuntu, `config.vm.box_url` pointing at Canonical, K3s server and agent, kubectl, `.110` and `.111` on a dedicated interface (`enp0s8`, not `eth0`).
- Part 2: one VM, three apps by `Host`, app2 has 3 replicas, anything else is app3.
- Part 3: no Vagrantfile. An install script for the defense. Namespaces `argocd` and `dev`. A public GitHub repo whose name contains the login. `wil42/playground` on port 8888.
- Bonus: GitLab in namespace `gitlab`. The same v1 to v2 flow, with Argo CD reading GitLab.

Not in this repo: Terraform, AWS, a custom Docker Hub image, committed tokens, kubeconfigs, or passwords. Part 3 is not a Vagrant machine. The lab VM is the computer you defend from. The subject allows any tool to set that computer up.

Nested virtualization is on in `bonus/Vagrantfile`. If `vagrant up` in `/iot/p1` cannot start VirtualBox, that flag did not stick. Do not add a second lab.

## Layout

```
bonus/Vagrantfile          the lab VM
bonus/scripts/lab-provision.sh
p1/  Vagrantfile  scripts  confs
p2/  Vagrantfile  scripts  confs
p3/  scripts      confs    confs/gitops
bonus/scripts     bonus/confs
Makefile  scripts/vg  scripts/check  docs/
```

| Path | Job |
| --- | --- |
| `scripts/vg` | `vagrant`, or the host wrapper inside the nix chroot |
| `scripts/destroy-part` | `make fclean` uses this so a VM created inside the lab does not block the host |
| `p1/scripts/server.sh` | K3s server |
| `p1/scripts/worker.sh` | K3s agent |
| `p2/scripts/deploy.sh` | three apps and the Ingress |
| `p3/scripts/install.sh` | Docker, k3d, kubectl, helm, Argo CD CLI, make |
| `p3/scripts/setup.sh` | k3d cluster, Argo CD, the Application |
| `p3/scripts/switch-version.sh` | push `v1` or `v2` |
| `bonus/scripts/install.sh` | GitLab pod |
| `bonus/scripts/setup.sh` | GitLab project, point Argo CD at it |

## Checks

```sh
make check
```

This does not boot a VM. It checks the layout, the first line of this file, the hostnames and IPs, `wil42/playground`, and that no token is committed.
