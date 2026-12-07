_: {
  # TLS for hs.hera.ac (Let's Encrypt over HTTP-01, hence port 80) in front of Headscale, which
  # listens on loopback only (headscale.nix).
  services.caddy = {
    enable = true;
    virtualHosts."hs.hera.ac".extraConfig = ''
      reverse_proxy 127.0.0.1:8080
    '';
  };

  networking.firewall.allowedTCPPorts = [
    80
    443
  ];
}
