# Helium (https://helium.computer): Chromium for dev work and DRM streaming; Zen stays the default
# browser. Not in nixpkgs; packaged by the helium-browser flake input.
{ inputs, ... }:
{
  imports = [
    inputs.helium-browser.homeModules.default
  ];

  programs.helium-browser = {
    enable = true;
    crashReporting = "disabled";

    # Web Store installs go through Helium's extension proxy: nothing installs until Helium services
    # are accepted in the browser. On macOS, enable each new extension once when prompted.
    # uBlock Origin is built in.
    extensions = [
      # Proton Pass
      { id = "ghmbeldphafepmbegfdlkpapadhbakde"; }
      # Dark Reader
      { id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"; }
      # SponsorBlock
      { id = "mnjggcdmjocbbbhaepdhchncahnbgone"; }
      # I still don't care about cookies
      { id = "edibdbjcniadpccecjdfdjjppcpchdlm"; }
      # Wappalyzer
      { id = "gppongmhjkpfnbhagpmjfkannfbllamg"; }
    ];

    profiles.default = {
      # Defaults applied once per declared change; later edits in the browser are kept. Activation
      # skips the merge while Helium is running: close it and switch again.
      preferenceMode = "seed";

      privacy.globalPrivacyControl = true;

      # The Nix store is read-only; the flake input updates it.
      services.browserUpdates = false;

      settings = {
        # Proton Pass replaces the built-in manager.
        credentials_enable_service = false;
        autofill.credit_card_enabled = false;
      };
    };
  };
}
