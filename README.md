_This project has been created as part of the 42 curriculum by elel-yak._

# Inception-of-Things

Subject **v4.1**. Login **elel-yak**.

You work inside one headless Ubuntu VM (the lab). That VM has sudo. Part 1 and part 2 are smaller VMs started from inside it. Part 3 and the bonus run on the lab VM itself, with no extra Vagrant.

## Architecture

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

  k3d["k3d cluster on the lab VM<br/>no Vagrant"]
  lab --> k3d
  k3d --> argocd["namespace argocd"]
  k3d --> dev["namespace dev<br/>wil42/playground :8888"]
  k3d --> gitlab["namespace gitlab<br/>bonus"]
  gh["GitHub pix3l-p33p3r/elel-yak-iot"] --> argocd
  gitlab --> argocd
  argocd --> dev
```

Part 1 and part 2 are never up together. Both use the name `elel-yakS` and the address `192.168.56.110`. Destroy one before starting the other. Leave part 3 up when you start the bonus.

## How you interact

Two places to type. Do not mix them.

| Where | Prompt is | What you type |
| --- | --- | --- |
| 42 host | your normal terminal | `make lab`, `make lab-ssh`, `make fclean` |
| Lab VM | the SSH session | `vagrant`, `kubectl`, `curl`, the part 3 and bonus scripts |

`192.168.56.110` answers only **inside** the lab VM. On the 42 host that address is not the part 2 app. The lab itself is `192.168.57.10`, on a different subnet, so it does not collide with part 1 and part 2.

There is no desktop. Checks are `curl` in the SSH session. Argo CD's UI is a browser on the 42 host, via the forwarded port below.

## 1. Start the lab VM

From the repo on the 42 host. First boot installs VirtualBox, Vagrant, Docker, k3d, kubectl, helm, the Argo CD CLI, and the tools in the table below. Budget about 15 minutes. Later boots are about 1 minute.

```sh
make lab
make lab-ssh
```

`make lab` is `cd bonus && ../scripts/vg up`. On this workstation `scripts/vg` runs Vagrant outside the nix chroot, because VirtualBox setuid does not work inside it. On a machine where `vagrant` already works, the same command uses that `vagrant`.

These run inside the lab VM, after `make lab-ssh`. They are not on the 42 host.

| Command | Use |
| --- | --- |
| `jq` | Format JSON. `curl -s http://localhost:8888/ \| jq` |
| `k9s` | Cluster view for K3s and K3d. `0` shows every namespace. `l` logs, `y` YAML, `q` quits. It opens on `default`, which is empty. |
| `lazykube` | The same cluster on one screen: namespaces, services, deployments, pods. `Tab` moves between panels. `Ctrl-c` quits. |
| `lazydocker` | Docker containers, including the K3d nodes. |
| `lazygit` | Git, from a repository directory such as `/iot`. |

A lab VM built before this table existed does not have them yet. Install with `sudo bash /iot/bonus/scripts/lab-provision.sh`.

Stop it from the 42 host, after you have typed `exit`. `make fclean` destroys the lab VM and any part 1 or part 2 VM started on the host. `make clean` does not touch the lab VM.

```sh
make fclean
```

## 2. Part 1 — two K3s nodes

Inside the lab VM. About 10 minutes the first time (the Ubuntu box is about 680 MB).

```sh
cd /iot/p1
vagrant up
vagrant ssh elel-yakS -c 'hostname; ip -4 -o addr; kubectl get nodes -o wide'
vagrant ssh elel-yakSW -c 'hostname; ip -4 -o addr; systemctl is-active k3s-agent'
vagrant destroy -f
```

Expect `elel-yakS` on `192.168.56.110` with `k3s` active, `elel-yakSW` on `192.168.56.111` with `k3s-agent` active, and both nodes `Ready`. `vagrant ssh` is the passwordless SSH.

`kubectl get nodes -o wide` is the part 1 proof. Read it like this:

| Column | `elel-yaks` | `elel-yaksw` |
| --- | --- | --- |
| NAME | Kubernetes lowercases the hostname. `elel-yakS` becomes `elel-yaks`. | `elel-yakSW` becomes `elel-yaksw`. |
| STATUS | `Ready` means it can run pods. | `Ready`. |
| ROLES | `control-plane` is the server. It runs the API. | empty means agent. It only runs workloads. |
| AGE | How long this node has been up. | The agent joins after the server. |
| VERSION | K3s `v1.37.3+k3s1` on both, so they match. | same |
| INTERNAL-IP | `192.168.56.110`, the subject address, on `enp0s8`. | `192.168.56.111` |
| EXTERNAL-IP | `<none>` is normal. These VMs are not on a public network. | `<none>` |
| OS-IMAGE | Ubuntu 22.04. | same |
| KERNEL-VERSION | The guest kernel. | same |
| CONTAINER-RUNTIME | `containerd` shipped inside K3s, not Docker. | same |

## 3. Part 2 — three apps

Inside the lab VM, only after part 1 is destroyed. About 10 minutes.

```sh
cd /iot/p2
vagrant up
curl -s -H "Host: app1.com" http://192.168.56.110
curl -s -H "Host: app2.com" http://192.168.56.110
curl -s http://192.168.56.110
vagrant ssh elel-yakS -c 'kubectl get deploy,ingress'
vagrant destroy -f
```

Expect app1, app2, and app3 in that order. `app2` has 3 replicas. Show the Ingress. The subject leaves it out of the screenshots on purpose.

## 4. Part 3 — K3d and Argo CD

Still inside the lab VM. No Vagrant. Docker and k3d are already installed by the lab provision. About 5 minutes, then up to 3 minutes for Argo CD to notice a git push.

```sh
cd /iot
./p3/scripts/setup.sh
kubectl get ns
kubectl get pods -n dev
curl -s http://localhost:8888/
```

Expect namespaces `argocd` and `dev`, one running pod, and `{"status":"ok", "message": "v1"}`. The setup script prints the Argo CD admin password.

The evaluator edits https://github.com/pix3l-p33p3r/elel-yak-iot (`wil42/playground:v1` to `:v2`) and pushes. You can do the same:

```sh
make p3-v2
curl -s http://localhost:8888/
```

Expect `"v2"`. Put it back with `make p3-v2` only changes to v2; `make p3-v1` returns to v1.

Argo CD in a browser, from the lab VM:

```sh
kubectl -n argocd port-forward --address 0.0.0.0 svc/argocd-server 8080:443
```

Then on the 42 host open `https://localhost:8080` (user `admin`). Port 8080 and port 8888 are forwarded from the lab VM to the 42 host, so `curl http://localhost:8888/` also works on the host once part 3 is up.

## 5. Bonus — GitLab

Only if parts 1 to 3 passed. Inside the lab VM, with the part 3 cluster still running. GitLab needs about 6 GB free. First boot is about 15 minutes.

```sh
cd /iot
./bonus/scripts/install.sh
./bonus/scripts/setup.sh
kubectl get pods -n gitlab
kubectl -n argocd get application
```

GitLab runs in namespace `gitlab` from the official image `gitlab/gitlab-ce:latest` (`bonus/confs/gitlab.yaml`). The setup script creates a public project `root/elel-yak-iot` and points Argo CD at that GitLab URL instead of GitHub. Change `v1` to `v2` in GitLab and curl `:8888` again.

The root password is printed by `setup.sh`. It is also in the pod at `/etc/gitlab/initial_root_password`.

## In and out

In the subject, and in this repo:

- Part 1: two Vagrant VMs, latest stable Ubuntu, `config.vm.box_url` pointing at Canonical, K3s server plus agent, kubectl, IPs `.110` and `.111` on a dedicated interface.
- Part 2: one Vagrant VM, three apps chosen by the `Host` header, app2 has 3 replicas, app3 is the default.
- Part 3: no Vagrantfile. An install script run during the defense. Namespaces `argocd` and `dev`. Public GitHub repo whose name contains the login. `wil42/playground` tags `v1` and `v2` on port 8888.
- Bonus: local GitLab in namespace `gitlab`. The same v1 to v2 flow, with Argo CD reading GitLab.

Out:

- No Terraform, no AWS, no paid cloud.
- No custom Docker Hub image. The app is Wil's public image.
- No committed tokens, kubeconfigs, or passwords.
- Part 3 is not a Vagrant machine. The lab VM is only the computer you defend from. The subject allows any tool to set that computer up.

## Ups and downs

What holds up:

- One SSH session is the whole defense. sudo exists there, which the 42 host does not give you.
- Part 1 and part 2 already pass on VirtualBox: hostnames, IPs, both nodes Ready, Host routing, 3 replicas, app3 as the default.
- Part 3 and the bonus already pass inside a VM of this size: Argo CD synced from GitHub and from GitLab, and `curl :8888` moved from `v1` to `v2`.

What can go wrong:

- Part 1 inside the lab needs nested virtualization. The Vagrantfile turns it on. If `vagrant up` in `/iot/p1` cannot start VirtualBox, nested virt did not stick. Do not invent a second lab.
- The lab uses 8 GB RAM and a 40 GB disk. GitLab will not fit in the 1 GB part 1 or part 2 VMs.
- Argo CD polls git about every 3 minutes. A `v2` curl that still says `v1` means wait, or refresh the application in the UI.
- The GitHub repo must stay public. A private repo makes Argo CD report "Repository not found".
- Kubernetes lowercases node names (`elel-yakS` becomes `elel-yaks`). That is normal.

## Layout

```
bonus/Vagrantfile          the lab VM
bonus/scripts/lab-provision.sh
p1/Vagrantfile  p1/scripts  p1/confs
p2/Vagrantfile  p2/scripts  p2/confs
p3/scripts      p3/confs    p3/confs/gitops
bonus/scripts   bonus/confs
Makefile  scripts/vg  scripts/check
```

| Path | Job |
| --- | --- |
| `scripts/vg` | `vagrant`, or the host wrapper when the shell is inside the nix chroot |
| `p1/scripts/server.sh` | K3s server |
| `p1/scripts/worker.sh` | K3s agent |
| `p2/scripts/deploy.sh` | three apps and the Ingress |
| `p3/scripts/install.sh` | Docker, k3d, kubectl, helm, argocd CLI |
| `p3/scripts/setup.sh` | k3d cluster, Argo CD, the Application |
| `p3/scripts/switch-version.sh` | push `v1` or `v2` |
| `bonus/scripts/install.sh` | GitLab pod in namespace `gitlab` |
| `bonus/scripts/setup.sh` | GitLab project, point Argo CD at it |

## Checks

```sh
make check
```

This does not boot a VM. It checks the layout, the first line of this file, the hostnames and IPs, `wil42/playground`, and that no token is committed.
