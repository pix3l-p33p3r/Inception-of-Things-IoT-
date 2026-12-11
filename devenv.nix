{ pkgs, ... }:

{
  # Vagrant + VirtualBox come from the host (kernel modules, setuid), not from Nix.
  packages = with pkgs; [
    kubectl
    k3d
    kubernetes-helm
    argocd
    docker-client
    git
    gh
    jq
    yq-go
    shellcheck
    ruby # scripts/check: ruby -c Vagrantfile, YAML parse
    curl
    gnumake
  ];

  # `vg up` from p1/, p2/ or bonus/ — see scripts/vg.
  scripts.vg.exec = ''exec "$DEVENV_ROOT/scripts/vg" "$@"'';

  enterShell = ''
    cat <<'MSG'
    Inception-of-Things (elel-yak)
      make p1 | p2          Vagrant VMs (use `vg` instead of `vagrant` in a nix chroot)
      make p3-install | p3  k3d + Argo CD + wil42/playground
      make p3-sync | p3-v1 | p3-v2
      make bonus-install | bonus
      make check            static checks
    MSG
  '';
}
