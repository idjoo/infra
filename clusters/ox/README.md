# ox

Workloads for the `ox` k3s cluster, which runs on `dragon`.

Flux applies every manifest under this directory. The Flux Operator installs Flux and
points it here. Both are set up in NixOS, in `idjoo/dotfiles` →
`modules/nixos/k3s/flux.nix`, not in this repo.

Write apps as plain YAML: a chart source (`HelmRepository` or `OCIRepository`) and a
`HelmRelease`. No `kustomization.yaml` is needed, because Flux applies every YAML file
it finds here.
