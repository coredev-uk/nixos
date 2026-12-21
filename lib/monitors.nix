# Hyprland monitors per host (meta.monitors, lib/helpers.nix); the greeter uses the same layout.
# Matched by description (make, model, serial), not port: the screens sit behind a KVM switch, so a
# rule follows its screen whichever GPU port or cable it ends up on. `hyprctl monitors` lists them.
{
  atlas = [
    {
      output = "desc:LG Electronics LG ULTRAGEAR 309MAYYE6A94";
      mode = "2560x1440@165";
      position = "2560x0";
      scale = 1;
      cm = "srgb";
      # Always-on VRR (also covers tiled games, unlike misc:vrr 2/3). Needs the OSD's Adaptive-Sync
      # on Extended and kvm-relink (home/hosts/atlas.nix): without it, this screen drops its
      # DisplayPort link ~30 s after a KVM switch back and flashes black about six times.
      vrr = 1;
    }
    {
      output = "desc:LG Electronics LG ULTRAGEAR 012MAFCM9019";
      mode = "2560x1440@144";
      position = "0x0";
      scale = 1;
      cm = "srgb";
    }
  ];

  default = [
    {
      output = "";
      mode = "preferred";
      position = "auto";
      scale = 1;
    }
  ];
}
