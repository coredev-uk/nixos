# Headscale, the tailnet's control server (https://hs.hera.ac), with its embedded DERP relay. It
# runs here, outside the home cluster (home-ops), so remote access survives a cluster outage; the
# Talos nodes are its subnet routers for the home networks (policy.hujson).
#
# /var/lib/secrets/headscale-oidc (root:headscale, 0640) is made once from 1Password, never in Git:
#   op://kubernetes/headscale/HEADSCALE_OIDC_CLIENT_SECRET
#
# /var/lib/headscale is the state: db.sqlite, and noise_private.key and derp_server_private.key,
# which every node trusts. Losing the keys means every node registers again, the Talos nodes with a
# fresh `just headscale talos-authkey` (home-ops).
_:
let
  # The instance's reserved public IP (Oracle: Networking → Reserved public IPs → `iris`), announced
  # in the embedded DERP region. hs.hera.ac's A record (Cloudflare, DNS only, set by hand) points
  # here too. Reserved, so a reinstall keeps it.
  publicIPv4 = "143.47.233.16";
in
{
  services.headscale = {
    enable = true;
    # Caddy terminates TLS in front of it (caddy.nix).
    address = "127.0.0.1";
    port = 8080;

    settings = {
      server_url = "https://hs.hera.ac";
      metrics_listen_addr = "127.0.0.1:9090";
      grpc_listen_addr = "127.0.0.1:50443";
      trusted_proxies = [
        "127.0.0.1/32"
        "::1/128"
      ];

      derp = {
        server = {
          enabled = true;
          region_id = 999;
          region_code = "lhr";
          region_name = "Oracle London";
          verify_clients = true;
          stun_listen_addr = "0.0.0.0:3478";
          automatically_add_embedded_derp_region = true;
          ipv4 = publicIPv4;
        };
        update_frequency = "3h";
      };

      # Personal devices re-login through Pocket ID every 180 days, as on Tailscale SaaS; tagged
      # Talos nodes never expire.
      node.expiry = "180d";

      policy.path = ./policy.hujson;

      dns = {
        magic_dns = true;
        base_domain = "tail.hera.ac";
        override_local_dns = false;
        nameservers.split = {
          # Pi-hole (home-ops network/pihole), through the Talos subnet routers.
          "hera.ac" = [ "192.168.110.245" ];
          # Forgejo (home-ops docs/forgejo.md): Pi-hole answers this one name with the cluster's
          # internal gateway, which takes SSH pushes and the Pocket ID sign-in that the public
          # route refuses. Only this name: the rest of coredev.uk (the portfolio) keeps resolving
          # publicly when the cluster is down.
          "git.coredev.uk" = [ "192.168.110.245" ];
          # *.internal are UniFi local DNS records: the gateway answers them, Pi-hole returns
          # NXDOMAIN.
          internal = [ "192.168.110.1" ];
        };
      };

      oidc = {
        # The issuer (Pocket ID) runs in the cluster: if Headscale refused to start without it, a
        # reboot here during a cluster outage would also take away the remote access needed to
        # fix it. Registered devices keep working; only new logins wait for Pocket ID.
        only_start_if_oidc_is_available = false;
        issuer = "https://id.hera.ac";
        # Pocket ID client "Headscale", shared with Headplane (home-ops network/headplane).
        client_id = "d67e904f-d1ea-401b-9112-52731878fd70";
        client_secret_path = "/var/lib/secrets/headscale-oidc";
        scope = [
          "openid"
          "profile"
          "email"
        ];
        email_verified_required = false;
        pkce = {
          enabled = true;
          method = "S256";
        };
      };

      logtail.enabled = false;
      taildrop.enabled = true;
    };
  };

  # The embedded DERP relay's STUN.
  networking.firewall.allowedUDPPorts = [ 3478 ];
}
