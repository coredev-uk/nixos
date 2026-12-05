{ pkgs, ... }:
{
  # Paseo's desktop app and `paseo` CLI, for the cluster's Paseo environments
  # (paseo-hyperion-0/-2.hera.ac; home-ops kubernetes/apps/paseo, docs/paseo.md). In the app, add
  # each as a direct connection: the host, port 443, SSL on, and the password from
  # op://Kubernetes/paseo/PASEO_PASSWORD; away from home, over Headscale. The CLI takes
  # `--host wss://paseo-hyperion-0.hera.ac:443` with the password in PASEO_PASSWORD. Client and
  # daemon keep the protocol compatible across versions, so nixpkgs' build may trail the cluster.
  home.packages = [
    pkgs.paseo-desktop
    pkgs.paseo
  ];
}
