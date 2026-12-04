_This project has been created as part of the 42 curriculum by elel-yak._

# Inception-of-Things

Subject v4.0, login **elel-yak**.

| Part | What it builds |
| --- | --- |
| `p1` | Two Vagrant VMs: `elel-yakS` (K3s server, `192.168.56.110`) and `elel-yakSW` (K3s agent, `192.168.56.111`) |
| `p2` | One VM `elel-yakS` with K3s, three web apps chosen by `Host` through an Ingress |
| `p3` | No Vagrant: K3d cluster, Argo CD, app deployed from a public GitHub repository |
| `bonus` | Local GitLab in namespace `gitlab`, Argo CD reads from it |

VMs use Ubuntu 26.04 LTS (`cloud-image/ubuntu-26.04`), 1 CPU, 1024 MB.

## Quick start

```sh
make
```

It installs the tools, runs part 1, replaces it with part 2, then starts part 3.
Part 2 and part 3 stay running.

What you need on the machine:

- the subject wants **the whole project inside a virtual machine**. In that VM,
  enable **nested virtualization**, or part 1 and part 2 cannot start their VMs;
- Docker running as root. A *rootless* Docker without the `cpu` cgroup (usual on 42
  school computers) cannot run K3d: part 3 stops with a message. Run it in your VM;
- internet, about 8 GB of free disk, and `sudo` if VirtualBox or Docker is missing;
- a GitHub account.

**First run only:** if your GitOps repository does not exist yet, `make` downloads the
GitHub CLI and asks you to log in. Follow the code and link it prints. It then creates
the public repository `<your-account>/elel-yak-iot` and fills it.

If that name is already used:

| The repository is | What happens |
| --- | --- |
| empty, or already holds the playground | reused, put back on `v1` |
| private, or holds something else | left untouched; `elel-yak-iot_01`, `_02`, ... is used |

Choose a name yourself with `make p3 REPO=elel-yak-iot_01`.

Pushing uses your SSH key, or the GitHub CLI login when there is no key.
No secret is stored in this repository.

## Commands

| Command | What it does |
| --- | --- |
| `make` | everything, in order |
| `make help` | list the commands |
| `make setup` | tools and GitHub repository only |
| `make p1` / `p2` / `p3` | one part (`p1` removes the `p2` VM and the reverse: same IP) |
| `make p3-v1` / `p3-v2` | change the app version through git |
| `make ui` | Argo CD password, then UI on https://localhost:8080 |
| `make shell` | shell where `vagrant`, `kubectl`, `k3d` are available |
| `make bonus`, `bonus-v1`, `bonus-v2` | GitLab bonus |
| `make check` | static checks |
| `make clean` | delete the VMs and the cluster |

Tools, boxes and VMs are stored in `/goinfre/$USER/iot` when `/goinfre` exists,
otherwise in `~/.iot`. Type `make shell` before using `vagrant` or `kubectl` by hand.

---

# Defense guide

Follows the correction page. The page is **old** (2021): see
[Differences with the old correction page](#differences-with-the-old-correction-page).
The evaluation **stops** at the first failed section.

## Before the defense

1. The work is committed, pushed, and on the branch the evaluator clones.
2. `git clone` into an empty folder, then `make check`.
3. Run `make` once at home. It downloads the large files and creates the GitHub repository.
4. No other VM is running.
5. Open your GitHub repository and https://hub.docker.com/r/wil42/playground/tags in a browser.

## 0. General questions

Say it in your own words.

**What is K3s?**
A small, certified Kubernetes distribution in one binary. A *server* node runs the
control plane (API, scheduler, database). An *agent* node only runs workloads.
It ships with Traefik (Ingress controller) and a simple load balancer.

**What is Vagrant?**
A tool that creates and configures virtual machines from a text file, the
`Vagrantfile`. It downloads a *box* (base image), asks a *provider* (VirtualBox) to
create the VM, then runs *provisioners* (our shell scripts). Same file, same machines.

**What is K3d?**
A tool that runs K3s **inside Docker containers**. Each node is a container, so a
cluster starts in seconds, without a VM.

**What is continuous integration, and Argo CD?**
Continuous integration: every change is pushed to a shared repository and checked and
built automatically. Continuous delivery/deployment then puts it in the cluster.
Argo CD does that part the *GitOps* way: the git repository describes what should run,
Argo CD compares it with the cluster and applies the difference.

Be honest: our lab builds no image. Wil's images already exist, so what you show is
the deployment side.

## 1. Part 1: configuration

**They check:** `p1/Vagrantfile`, two machines, the OS, the IPs, the names.

**Do:** `cat p1/Vagrantfile`, then `ls p1/scripts p1/confs`.

**Say:**

- `BOX`: Ubuntu 26.04, the latest LTS. The subject lets us choose the distribution.
- `config.vm.provider`: 1 CPU, 1024 MB for both. `linked_clone` saves disk.
- `config.vm.define`: one block per machine, with hostname, private IP and VirtualBox name.
- Names: login + `S` (server) and login + `SW` (server worker).
- `TOKEN_FILE`: a random secret created on first run, never committed. Both machines
  receive it; the agent uses it to join the server.
- `file` provisioner: copies the K3s settings into the VM. `shell` provisioner: installs K3s.
- `confs/server.yaml`, `worker.yaml`: become `/etc/rancher/k3s/config.yaml`.
- `--flannel-iface`: pods must communicate over the private network, not the NAT interface.
- 1 CPU and 1 GB are tight, so the scripts add 1 GB of swap and stop unused daemons, and
  `disable:` turns off the K3s add-ons the part does not use (part 1 has no Traefik).

## 2. Part 1: usage

**Do:**

```sh
make p1
make shell
cd p1
vagrant status
vagrant ssh elel-yakS
```

Inside `elel-yakS`:

```sh
hostname
ip a show enp0s8
ifconfig enp0s8
systemctl status k3s --no-pager
kubectl get nodes -o wide
exit
```

Then:

```sh
vagrant ssh elel-yakSW
hostname
ip a show enp0s8
systemctl status k3s-agent --no-pager
exit
```

**Say:**

- SSH needs no password: Vagrant creates a key pair per machine.
- The interface is `enp0s8`, not `eth1`: modern Linux uses predictable names. The subject says so.
- The server runs the service `k3s`, the worker runs `k3s-agent`.
- `kubectl get nodes -o wide`: two nodes, `Ready`. `elel-yaks` has the role
  `control-plane`, `elel-yaksw` has none. `INTERNAL-IP` is `.110` and `.111`.
- Node names are lower case because Kubernetes requires it. The hostnames keep the capitals.
- `kubectl` is installed by K3s. It works on the server, where the cluster
  credentials are.

## 3. Part 2: configuration

**Do:** `make p2` (it removes the part 1 VMs first), then `cat p2/Vagrantfile` and `ls p2/confs p2/scripts`.

**Say:**

- One machine, `elel-yakS`, `192.168.56.110`, K3s in server mode.
- `server.sh` installs K3s. `deploy.sh` applies the manifests and tests the routing.
- `app1.yaml`, `app2.yaml`, `app3.yaml`: each has a **ConfigMap** (the HTML page),
  a **Deployment** (nginx pods) and a **Service** (stable address for those pods).
- `app2` has `replicas: 3`.
- `ingress.yaml`: routes by `Host` header. The last rule has no host, so anything else goes to `app3`.

## 4. Part 2: usage

**Do:**

```sh
make shell
cd p2
vagrant ssh elel-yakS
```

Inside the VM:

```sh
hostname
ip a show enp0s8
kubectl get nodes -o wide
kubectl get all
kubectl get all -n kube-system
kubectl get ingress
kubectl describe ingress iot-ingress
exit
```

From the host:

```sh
curl -H "Host: app1.com" http://192.168.56.110
curl -H "Host: app2.com" http://192.168.56.110
curl http://192.168.56.110
curl -H "Host: whatever.com" http://192.168.56.110
```

Expected pages: `app1`, `app2`, `app3`, `app3`.

For a browser, add `192.168.56.110 app1.com app2.com` to the host `/etc/hosts`
(needs `sudo`), or use curl.

**Say:**

- `kubectl get all` shows the apps (namespace `default`). `app2` shows `3/3`.
- `-n kube-system` shows what K3s itself runs: CoreDNS, Traefik, metrics server, and so on.
- **Ingress** is a set of HTTP routing rules. The **Ingress controller** (Traefik)
  reads the rules and does the routing.
- Path of a request: browser, `192.168.56.110:80`, Traefik, Service, one of the pods.
- A Deployment keeps the number of pods you ask for. Delete one `app2` pod with
  `kubectl delete pod <name>` and show that a new one appears.

## 5. Part 3: configuration

**Do:**

```sh
make p3
make shell
ls p3 p3/confs p3/scripts
kubectl get ns
kubectl get pods -n dev
kubectl get pods -n argocd
make ui
```

`make ui` prints the user `admin` and the password. Open https://localhost:8080 and
accept the certificate warning. Keep that terminal open.

**Say, file by file:**

| File | Role |
| --- | --- |
| `scripts/install.sh` | installs Docker, kubectl, k3d (the script the subject asks for) |
| `scripts/setup.sh` | creates the cluster, the namespaces, Argo CD, the Application |
| `scripts/repo.sh` | finds or creates the public GitHub repository |
| `scripts/gitops.sh` | commits and pushes the version change |
| `confs/k3d.yaml` | cluster `iot`, host port 8888 mapped to the cluster load balancer |
| `confs/cluster.env` | names used by the scripts |
| `confs/application.yaml` | tells Argo CD which repository to watch and where to deploy |
| `confs/gitops/` | initial content of the GitHub repository |

**Namespace and pod:** a namespace is a named group that isolates resources inside a
cluster. A pod is the smallest thing Kubernetes runs: one or more containers sharing
a network address. Pods live in namespaces.

**`application.yaml`:** `source` is the GitHub repository, `destination` is namespace
`dev`. `automated` syncs by itself, `prune` removes what disappears from git,
`selfHeal` undoes manual changes in the cluster. `__GITOPS_REPO_URL__` is replaced by
`setup.sh` with your repository. Show the real value:

```sh
kubectl get application -n argocd -o yaml | grep repoURL
```

**They also check:** the login is in the repository name (`elel-yak-iot`), and the
image is `wil42/playground` with the tags `v1` and `v2` on Docker Hub.

## 6. Part 3: usage

**Show version 1:**

```sh
curl http://localhost:8888/
kubectl -n dev get deploy -o wide
```

Expected: `{"status":"ok", "message": "v1"}`. In the UI, open `elel-yak-playground`:
`Synced` and `Healthy`.

**Change to version 2.** The page asks to commit and push to GitHub. Do it by hand
so you can explain it (`<you>` is your GitHub account):

```sh
git clone git@github.com:<you>/elel-yak-iot.git /tmp/gitops
cd /tmp/gitops
sed -i 's/playground:v1/playground:v2/' deployment.yaml
git commit -am v2
git push
```

Shortcut: `make p3-v2`. Editing the file on github.com also works.

**Check:** Argo CD looks at git every 3 minutes. To go faster, click **Refresh**,
then **Sync** if it still shows `OutOfSync`.

```sh
kubectl get pods -n dev
curl http://localhost:8888/
```

Expected: a new pod, and `"message": "v2"`. Go back with `make p3-v1`.

**Say:** push to GitHub, Argo CD sees a difference between git and the cluster,
applies the new manifest, Kubernetes pulls `v2` from Docker Hub and does a rolling
update. Nobody runs `kubectl apply` by hand.

## 7. Bonus

Evaluated **only** if everything above is perfect. It needs about 8 GB of **free**
RAM, so close everything else or use the bigger VM in `bonus/`.

```sh
make p3
make bonus
```

The first run takes 10 to 20 minutes.

**Files:** `gitlab-values.yaml` (small settings for the official Helm chart),
`dependencies.yaml` (PostgreSQL and Redis, no longer included in the chart since
GitLab 19), `application.yaml` (Argo CD now reads the in-cluster GitLab),
`install.sh`, `setup.sh`.

**They check:**

1. GitLab works: open the UI, create a repository, add a file in it.

   ```sh
   kubectl -n gitlab port-forward svc/gitlab-webservice-default 8081:8181
   kubectl -n gitlab get secret gitlab-gitlab-initial-root-password -o jsonpath='{.data.password}' | base64 -d
   ```

   Open http://127.0.0.1:8081, user `root`.
2. Part 3 works with GitLab: `make bonus-v2`, then `curl http://localhost:8888/`, then `make bonus-v1`.
3. Argo CD points to GitLab: `kubectl get application -n argocd -o yaml | grep repoURL`.

Limits of this small install: no uploads, LFS, CI artifacts or package registry
(they need object storage).

## Differences with the old correction page

| The page says | Subject v4.0 / this project | What to say |
| --- | --- | --- |
| latest CentOS | any distribution | the subject lets us choose; Ubuntu 26.04 LTS |
| `ifconfig eth1` | predictable names | `ifconfig enp0s8`; the subject allows it |
| `kubectl get all -n kube -system` shows 3 apps | apps are in `default` | the command has a typo; show `kubectl get all`, then `-n kube-system` |

Check which scale your intranet shows before the defense.

## If something goes wrong

| Problem | Fix |
| --- | --- |
| `VERR_VMX_IN_VMX_ROOT_MODE` or no VT-x | stop other hypervisors (`sudo modprobe -r kvm_intel kvm`), or enable nested virtualization |
| a VM with the same name already exists | `make clean`, then check `VBoxManage list vms` |
| part 1 or 2 half done | `make clean-p1` or `make clean-p2`, then run it again |
| port 8888 already in use | stop the program using it, then `make clean-p3 p3` |
| Docker permission denied | log out and in again |
| application not syncing | check that the GitHub repository is public |
