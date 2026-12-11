_This project has been created as part of the 42 curriculum by elel-yak._

# Inception-of-Things

<img width="400" align="right" alt="Inception of Things" src="https://user-images.githubusercontent.com/22397481/163789570-6e50e533-786f-4af4-8f2f-9151bb38d30f.png">

Subject **v4.1**. Login **elel-yak**. Subject file: `iot-en.subject.pdf`.

A pass is four demonstrations, in this order: two K3s nodes, three apps on one IP, `wil42/playground` moving from `v1` to `v2` through Argo CD, then the same flip from a local GitLab. The 42 host cannot do that. It has no sudo. One headless Ubuntu VM is the computer you defend from.

![The host has no sudo, so the cluster lives in here](docs/lain-room.jpg)

## Constraints that decide the shape

These are the facts the layout is built from. Remove one and the steps below change.

- The host has no sudo. `p3/scripts/install.sh` calls sudo. That script runs inside the lab.
- Part 3 has no Vagrantfile. The subject says install K3d on your virtual machine, without Vagrant. The lab is that machine. K3d is not another VM.
- Part 1 and part 2 both claim `elel-yakS` and `192.168.56.110`. One of them is destroyed before the other starts.
- The lab must not use `192.168.56.0/24`. That subnet is the inner host-only network. The lab is `192.168.57.10`.
- `curl http://localhost:8888/` must stay `{"status":"ok","message":"v1"}` or `"v2"`. That body is Wil's image. Do not wrap it.
- GitLab plus the part 3 cluster needs about 6 GB. The lab is 8 GB. The part 2 VM is 1 GB and comes down first.
- The GitHub repo `pix3l-p33p3r/elel-yak-iot` is public. Argo CD has no credentials for it.

## Where you type

```mermaid
flowchart TB
  host["42 host — no sudo<br/>make build / make fclean"]
  lab["Lab VM elel-yak<br/>192.168.57.10<br/>sudo"]

  host -->|SSH| lab

  subgraph inner ["Inside the lab, not all at once"]
    p1s["p1 elel-yakS .110<br/>K3s server"]
    p1w["p1 elel-yakSW .111<br/>K3s agent"]
    p2["p2 elel-yakS .110<br/>app1 / app2 x3 / app3"]
  end

  lab --> p1s
  lab --> p1w
  lab --> p2
  lab --> k3d["k3d cluster iot"]
  k3d --> argocd["ns argocd"]
  k3d --> dev["ns dev :8888"]
  k3d --> gitlab["ns gitlab"]
  gh["GitHub elel-yak-iot"] --> argocd
  gitlab --> argocd
  argocd --> dev
```

| Prompt | You are on | You type |
| --- | --- | --- |
| `elel-yak ~/42-project/IoT` | 42 host | `make build`, `make fclean` |
| `vagrant@elel-yak` | lab VM | `make p1`, `make p1-test`, then p2, p3, bonus |

`192.168.56.110` exists only inside the lab. Ports `8080` and `8888` are forwarded, so once part 3 is up, `curl http://localhost:8888/` also works on the 42 host.

First boot is about 15 minutes. Later boots are about 1 minute. The box is Ubuntu 22.04 from Canonical (`config.vm.box_url`), about 650 MB. Ignore the login line that offers `do-release-upgrade`.

```sh
make
make build
```

`make` prints the commands. `make build` boots the headless lab and opens the shell. A second `make build` opens that shell again. It runs `scripts/vg`, which calls Vagrant outside the nix chroot. VirtualBox setuid does not work inside that chroot. On a normal machine the same script is just `vagrant`.

`make fclean` deletes the lab and any part 1 or part 2 VM the host can see. `make clean` leaves the lab. Exit SSH first.

### Tools, inside the lab only

`sudo bash /iot/bonus/scripts/lab-provision.sh` installs them on a lab that was built before they existed.

| Command | Use |
| --- | --- |
| `jq` | `curl -s http://localhost:8888/ \| jq` |
| `k9s` | `0` all namespaces, `l` logs, `y` YAML, `q` quit. Opens on `default`, which is empty. |
| `lazykube` | After `make p1` or `make p2`, `~/.kube/config` is that cluster. Then `lazykube`, with no prefix. `Tab` moves. `Ctrl-c` quits. A real terminal only. |
| `lazydocker` | The K3d containers. |
| `lazygit` | Git, from `/iot`. |

![kubectl version, and the flag that replaced it](docs/kubectl-version.png)

## Correction

`make build` keeps the terminal. The next commands are typed at `vagrant@elel-yak`, from `/iot`. `make` runs from the repo root, so each test is `./scripts/correct`, not a path from inside `p1/`.

```sh
make build
make p1
make p1-test
```

`make p1-test` checks hostname, `ip a`, `systemctl`, and `kubectl get nodes -o wide`. The scale's `ip` command follows the default route and prints the NAT address `10.0.2.15`. The subject address is on `enp0s8`: `.110` and `.111`.

`make p1` and `make p2` copy that cluster's kubeconfig to `~/.kube/config`. `lazykube` and `k9s` open it with no prefix. `make p3` replaces the same file with the k3d cluster.

Part 1 and part 2 share a name and an IP. From `/iot/p1`, run `vagrant destroy -f` before part 2.

```sh
make p2
make p2-test
```

`make p2-test` checks hostname, the scale `ip` command, `enp0s8`, `k3s`, `kubectl get all`, the Ingress, and the three Host curls. app2 must be `3/3`. Then `vagrant destroy -f` from `/iot/p2`. Part 3 needs the RAM.

```sh
make p3
make p3-test
```

`make p3-test` checks namespaces `argocd` and `dev`, the dev pod, the `wil42/playground` image, and `curl http://localhost:8888/`. It does not push. `make p3-v2` is typed on the 42 host, in a second terminal, because `gh` is logged in there. `make p3-v1` puts the tag back.

```sh
make bonus
make bonus-test
```

`make bonus-test` checks the gitlab pod, the Argo CD source, and the curl. Do not run `bonus/scripts/setup.sh` twice. Leave the lab shell, then `make fclean` on the host.

## How a part proves itself

```mermaid
flowchart LR
  subgraph p1 [p1]
    H1[lab] --> V1[Vagrant]
    V1 --> S["elel-yakS .110 server"]
    V1 --> W["elel-yakSW .111 agent"]
    S -->|token| W
  end
  subgraph p2 [p2]
    H2[lab] --> V2[Vagrant]
    V2 --> S2["elel-yakS .110"]
    S2 --> I[Ingress]
    I -->|Host app1.com| A1[app1]
    I -->|Host app2.com| A2["app2 x3"]
    I -->|else| A3[app3]
  end
  subgraph p3 [p3 and bonus]
    D[k3d] --> Argo[Argo CD]
    GH[GitHub] --> Argo
    GL["GitLab ns gitlab"] -.-> Argo
    Argo --> Dev["dev wil42/playground :8888"]
  end
```

![Kubernetes, Kubernetes everywhere](docs/k8s-everywhere.png)

![Before make build. After, it fits in one VM](docs/floor-lab.png)

The token is how the agent joins. The `Host` header is the only thing that changes between the three pages. app2 is three pods serving one page, so `curl` cannot show the replica count. The solid arrow into Argo CD is part 3. The dashed arrow is the bonus: same pod, different git remote.

## Part 1

About 10 minutes the first time. `Waiting for machine to boot` is the wait. Do not press Ctrl+C.

```sh
cd /iot/p1
vagrant up
vagrant ssh elel-yakS -c 'hostname; ip -4 -o addr; kubectl get nodes -o wide'
vagrant ssh elel-yakSW -c 'hostname; ip -4 -o addr; systemctl is-active k3s-agent'
```

Pass: `elel-yakS` on `enp0s8` at `192.168.56.110`, `k3s` active. `elel-yakSW` at `192.168.56.111`, `k3s-agent` active. Both nodes `Ready`. `vagrant ssh` asks for no password.

| Column | Server `elel-yaks` | Agent `elel-yaksw` |
| --- | --- | --- |
| NAME | The hostname is lowercased. `elel-yakS` becomes `elel-yaks`. | `elel-yakSW` becomes `elel-yaksw`. |
| STATUS | `Ready`: it can run pods. | `Ready`. |
| ROLES | `control-plane`: the API. | empty: workloads only. |
| AGE | Uptime. | Joins after the server. |
| VERSION | Same K3s build on both. | same |
| INTERNAL-IP | `192.168.56.110` | `192.168.56.111` |
| EXTERNAL-IP | `<none>`. No public address. | `<none>` |
| OS-IMAGE | Ubuntu 22.04. | same |
| KERNEL-VERSION | Guest kernel. | same |
| CONTAINER-RUNTIME | `containerd` from K3s, not Docker. | same |

Then `vagrant destroy -f`.

## Part 2

About 10 minutes. The box is already on disk.

```sh
cd /iot/p2
vagrant up
curl -s -H "Host: app1.com" http://192.168.56.110
curl -s -H "Host: app2.com" http://192.168.56.110
curl -s http://192.168.56.110
vagrant ssh elel-yakS -c 'kubectl get deploy,ingress'
```

One `curl` per line. A pasted block with no newlines runs only the first. Pass: `<h1>app1`, `<h1>app2`, `<h1>app3`. Deployments `1/1`, `3/3`, `1/1`. Ingress hosts `app1.com,app2.com` at `192.168.56.110`. app3 is missing from that host list because it is the catch-all. The subject hides the Ingress on purpose. Show it.

Then `vagrant destroy -f`. Part 3 needs the RAM.

## Part 3

No Vagrant. About 5 minutes, then up to 3 minutes after a push.

![Docker, K3s, K8s, and K3d, all at once](docs/surrounded.gif)

```sh
cd /iot
./p3/scripts/setup.sh
kubectl get ns
kubectl get pods -n dev
curl -s http://localhost:8888/
```

Pass: namespaces `argocd` and `dev`, one running pod, body `{"status":"ok", "message": "v1"}`. The script prints the Argo CD password.

On the 42 host (`gh` is logged in there):

```sh
make p3-v2
```

Then curl again, in the lab or on the host. Pass: `"v2"`. `make p3-v1` restores the starting tag. If the curl is still `v1`, Argo CD has not polled yet.

UI, from the lab:

```sh
kubectl -n argocd port-forward --address 0.0.0.0 svc/argocd-server 8080:443
```

Browser on the 42 host: `https://localhost:8080`, user `admin`.

## Bonus

Part 3 stays up. About 15 minutes. Namespace `gitlab`, image `gitlab/gitlab-ce:latest`.

![A cluster on the desk](docs/homelab.png)

The current Helm chart does not bundle Postgres or Redis, so this is one pod (`bonus/confs/gitlab.yaml`).

```sh
cd /iot
./bonus/scripts/install.sh && ./bonus/scripts/setup.sh
kubectl get pods -n gitlab
curl -s http://localhost:8888/
```

Pass: pod `1/1`, curl still `v1`, Argo CD source is `http://gitlab.gitlab.svc.cluster.local/root/elel-yak-iot.git` instead of GitHub. The root password is printed once and stored at `/etc/gitlab/initial_root_password` in the pod. Edit `v1` to `v2` in that GitLab project and curl again.

Do not run `setup.sh` twice. If the VM state becomes `aborted`, it ran out of memory. `make build` boots the same disk. GitLab's data is on that disk.

## The defense stops when

- `vagrant` is typed on the 42 host. It is not installed there. Use `make build`, then `vagrant` inside.
- Part 1 and part 2 are started together. The second boot fails on the name or the address.
- The lab address is put on `192.168.56.0/24`. Inner Vagrant refuses the host-only network.
- Ctrl+C during `Waiting for machine to boot`. The VM is left half installed. Run `vagrant up` again. Do not destroy it unless `vagrant status` is not `running`.
- The GitHub repo is private. Argo CD reports `Repository not found`.
- `v2` is curled immediately. The poll is about 3 minutes.
- `k9s` is judged empty. It is showing namespace `default`. Press `0`.
- `do-release-upgrade` is run. The tested system is 22.04.
- GitLab is installed on the 1 GB part 1 or part 2 VM.

## What is not in the grade

No Terraform, no AWS, no custom image. The app is `wil42/playground`. No tokens or kubeconfigs are committed. Nested virtualization is enabled in `bonus/Vagrantfile`. If part 1 cannot start VirtualBox inside the lab, that flag did not apply. Fix that VM. Do not add another one.

## Tree

```text
.
├── bonus
│   ├── confs
│   │   ├── application.yaml
│   │   ├── gitlab.env
│   │   └── gitlab.yaml
│   ├── scripts
│   │   ├── install.sh
│   │   ├── lab-provision.sh
│   │   └── setup.sh
│   └── Vagrantfile
├── devenv.lock
├── devenv.nix
├── devenv.yaml
├── docs
│   ├── floor-lab.png
│   ├── homelab.png
│   ├── k8s-everywhere.png
│   ├── kubectl-version.png
│   ├── lain-room.jpg
│   └── surrounded.gif
├── iot-en.subject.pdf
├── LICENSE
├── Makefile
├── p1
│   ├── confs
│   │   ├── cluster-token
│   │   ├── k3s.yaml
│   │   ├── node-token
│   │   ├── server.env
│   │   └── worker.env
│   ├── scripts
│   │   ├── server.sh
│   │   └── worker.sh
│   └── Vagrantfile
├── p2
│   ├── confs
│   │   ├── app1.yaml
│   │   ├── app2.yaml
│   │   ├── app3.yaml
│   │   ├── ingress.yaml
│   │   └── server.env
│   ├── scripts
│   │   ├── deploy.sh
│   │   └── server.sh
│   └── Vagrantfile
├── p3
│   ├── confs
│   │   ├── application.yaml
│   │   ├── cluster.env
│   │   ├── gitops
│   │   │   ├── deployment.yaml
│   │   │   └── README.md
│   │   └── k3d.yaml
│   └── scripts
│       ├── install.sh
│       ├── push-gitops.sh
│       ├── setup.sh
│       └── switch-version.sh
├── README.md
└── scripts
    ├── check
    ├── correct
    ├── destroy-part
    ├── kubeconfig
    └── vg

16 directories, 50 files
```

## Files

| Path | Why it exists |
| --- | --- |
| `bonus/Vagrantfile` | The lab. Nested virt, `.57.10`, ports 8080 and 8888. |
| `bonus/scripts/lab-provision.sh` | VirtualBox, Vagrant, part 3 tools, `jq`, `k9s`, `lazykube`, `lazydocker`, `lazygit`. |
| `scripts/vg` | Host `vagrant`, or the chroot wrapper. |
| `scripts/correct` | Corrector checks: `hostname`, `ip a`, `systemctl`, `kubectl get nodes -o wide`, the three curls. `./scripts/correct p1` inside the lab. |
| `scripts/kubeconfig` | Copies `p1/confs/k3s.yaml` or `p2/confs/k3s.yaml` to `~/.kube/config`. `make p1` and `make p2` run it. |
| `scripts/destroy-part` | `make fclean` drops lab-created VM metadata the host is not allowed to delete. |
| `p1/scripts/server.sh` | K3s server. |
| `p1/scripts/worker.sh` | K3s agent. |
| `p2/scripts/deploy.sh` | Apps and Ingress. |
| `p3/scripts/install.sh` | Packages for the defense. Runs on first lab boot. |
| `p3/scripts/setup.sh` | Cluster, Argo CD, Application. |
| `p3/scripts/switch-version.sh` | Push `v1` or `v2`. |
| `bonus/scripts/install.sh` | GitLab pod. |
| `bonus/scripts/setup.sh` | GitLab project. Points Argo CD at it. |

```sh
make check
```

`make check` does not boot anything. It checks this file's first line, the layout, the hostnames and IPs, `wil42/playground`, and that no token is committed.
