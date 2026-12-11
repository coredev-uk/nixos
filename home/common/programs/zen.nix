{
  inputs,
  lib,
  meta,
  pkgs,
  ...
}:
let
  releaseChannel = "twilight";
  app = inputs.zen-browser.packages.${meta.system}.${releaseChannel};
in
{
  imports = [
    inputs.zen-browser.homeModules.${releaseChannel}
  ];

  xdg.mimeApps.defaultApplicationPackages = [
    app
  ];

  programs.zen-browser =
    let
      extensions =
        let
          mkExtensionSettings = builtins.mapAttrs (
            _: pluginId: {
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/${pluginId}/latest.xpi";
              installation_mode = "force_installed";
            }
          );
        in
        {
          # Allowlist: anything else is blocked and removed.
          "*".installation_mode = "blocked";
        }
        // mkExtensionSettings {
          # Dark Reader
          "addon@darkreader.org" = "darkreader";
          # YouTube
          "sponsorBlocker@ajay.app" = "sponsorblock";
          # Cookies
          "idcac-pub@guus.ninja" = "istilldontcareaboutcookies";
          # Proton
          "78272b6fa58f4a1abaac99321d503a20@proton.me" = "proton-pass";
          "vpn@proton.ch" = "proton-vpn-firefox-extension";
          # Wappalyzer
          "wappalyzer@crunchlabz.com" = "wappalyzer";
          # AdBlocker
          "uBlock0@raymondhill.net" = "ublock-origin";
          # CSFloat Market Cheker
          "{194d0dc6-7ada-41c6-88b8-95d7636fe43c}" = "csgofloat";
          # Firefox Multi-Accounts Containers
          "@testpilot-containers" = "multi-account-containers";
          # Keepa (Amazon price history)
          "amptra@keepa.com" = "keepa";
        };

      containers = {
        Personal = {
          color = "blue";
          icon = "fingerprint";
          id = 1;
        };
        Work = {
          color = "orange";
          icon = "briefcase";
          id = 2;
        };
        Banking = {
          color = "green";
          icon = "dollar";
          id = 3;
        };
        Shopping = {
          color = "pink";
          icon = "cart";
          id = 4;
        };
        Facebook = {
          color = "toolbar";
          icon = "fence";
          id = 6;
        };
        TikTok = {
          color = "toolbar";
          icon = "fence";
          id = 7;
        };
      };

      spaces = {
        Universal = {
          icon = "🌐";
          container = containers.Personal.id;
          position = 1000;
          pins = {
            Outlook = {
              container = containers.Personal.id;
              url = "https://outlook.office.com/mail/";
              position = 201;
            };
            Plex = {
              container = containers.Personal.id;
              url = "https://plex.hera.ac";
              position = 202;
            };
            Amazon = {
              container = containers.Personal.id;
              url = "https://www.amazon.co.uk/";
              position = 203;
            };
            X = {
              container = containers.Personal.id;
              url = "https://x.com/";
              position = 204;
            };
            Outline = {
              container = containers.Personal.id;
              url = "https://docs.hera.ac";
              position = 205;
            };
            Typst = {
              container = containers.Personal.id;
              url = "https://typst.app/";
              position = 206;
            };
            AppleMusic = {
              container = containers.Personal.id;
              url = "https://music.apple.com/";
              position = 207;
            };
          };
          theme = {
            type = "gradient";
            opacity = 0.5;
            rotation = null;
            texture = 0.0;
            colors = [
              {
                red = 127;
                green = 72;
                blue = 26;
                custom = false;
                algorithm = "analogous";
                lightness = 30;
                position = {
                  x = 237;
                  y = 210;
                };
              }
              {
                red = 77;
                green = 125;
                blue = 28;
                custom = false;
                algorithm = "analogous";
                lightness = 30;
                position = {
                  x = 181;
                  y = 247;
                };
              }
              {
                red = 122;
                green = 31;
                blue = 78;
                custom = false;
                algorithm = "analogous";
                lightness = 30;
                position = {
                  x = 244;
                  y = 143;
                };
              }
            ];
          };
        };
        Programming = {
          icon = "💻";
          container = containers.Personal.id;
          position = 2000;
          pins = {
            Cloudflare = {
              container = containers.Personal.id;
              url = "https://dash.cloudflare.com/";
              position = 301;
            };
            MyNixOS = {
              container = containers.Personal.id;
              url = "https://mynixos.com/";
              position = 303;
            };
            "nvf Configuration" = {
              container = containers.Personal.id;
              url = "https://nvf.notashelf.dev/options.html";
              position = 304;
            };
            ProtonDB = {
              container = containers.Personal.id;
              url = "https://www.protondb.com/";
              position = 305;
            };
            AreWeAntiCheatYet = {
              container = containers.Personal.id;
              url = "https://areweanticheatyet.com/";
              position = 306;
            };
            "MDN Web Docs" = {
              container = containers.Personal.id;
              url = "https://developer.mozilla.org/";
              position = 307;
            };
            DevDocs = {
              container = containers.Personal.id;
              url = "https://devdocs.io/";
              position = 308;
            };
            "Can I Use" = {
              container = containers.Personal.id;
              url = "https://caniuse.com/";
              position = 309;
            };
            "Talos Docs" = {
              container = containers.Personal.id;
              url = "https://docs.siderolabs.com/talos/";
              position = 310;
            };
            "Kubernetes Docs" = {
              container = containers.Personal.id;
              url = "https://kubernetes.io/docs/";
              position = 311;
            };
            RegExr = {
              container = containers.Personal.id;
              url = "https://regexr.com/";
              position = 312;
            };
            "JSON Formatter" = {
              container = containers.Personal.id;
              url = "https://jsonformatter.org/";
              position = 313;
            };
          };
          theme = {
            type = "gradient";
            opacity = 0.578;
            rotation = null;
            texture = 0.0;
            colors = [
              {
                red = 11;
                green = 68;
                blue = 162;
                custom = false;
                algorithm = "complementary";
                lightness = 16;
                position = {
                  x = 131;
                  y = 143;
                };
              }
              {
                red = 75;
                green = 40;
                blue = 7;
                custom = false;
                algorithm = "complementary";
                lightness = 16;
                position = {
                  x = 207;
                  y = 195;
                };
              }
            ];
          };
        };
        Work = {
          icon = "💼";
          container = containers.Work.id;
          position = 3000;
          pins = {
            TEMPO = {
              container = containers.Work.id;
              url = "https://tempo.external.lmco.com/fiori";
              position = 503;
            };
            "LMTalent Central" = {
              container = containers.Work.id;
              url = "https://performancemanager8.successfactors.com/login?company=Lockheed";
              position = 504;
            };
            "Benefits Compass" = {
              container = containers.Work.id;
              url = "https://lmbenefitscompass.com/";
              position = 505;
            };
            "Legal & General" = {
              container = containers.Work.id;
              url = "https://myaccount.landg.com/";
              position = 506;
            };
          };
          theme = {
            type = "gradient";
            opacity = 0.635;
            rotation = null;
            texture = 0.5;
            colors = [
              {
                red = 131;
                green = 73;
                blue = 122;
                custom = false;
                algorithm = "analogous";
                lightness = 40;
                position = {
                  x = 265;
                  y = 79;
                };
              }
              {
                red = 138;
                green = 68;
                blue = 66;
                custom = false;
                algorithm = "analogous";
                lightness = 40;
                position = {
                  x = 300;
                  y = 185;
                };
              }
              {
                red = 96;
                green = 80;
                blue = 124;
                custom = false;
                algorithm = "analogous";
                lightness = 40;
                position = {
                  x = 162;
                  y = 38;
                };
              }
            ];
          };
        };
      };

      # Essential pins: shown in every space using their container (space pins: spaces.*.pins).
      pins = {
        # Universal and Programming spaces
        Google = {
          container = containers.Personal.id;
          url = "https://www.google.com/";
          isEssential = true;
          position = 101;
        };
        YouTube = {
          container = containers.Personal.id;
          url = "https://www.youtube.com/";
          isEssential = true;
          position = 102;
        };
        GitHub = {
          container = containers.Personal.id;
          url = "https://github.com/";
          isEssential = true;
          position = 103;
        };
        Forgejo = {
          container = containers.Personal.id;
          url = "https://git.coredev.uk/";
          isEssential = true;
          position = 104;
        };
        Dynacat = {
          container = containers.Personal.id;
          url = "https://home.hera.ac/";
          isEssential = true;
          position = 105;
        };
        ProtonMail = {
          container = containers.Personal.id;
          url = "https://mail.proton.me/u/0/inbox";
          isEssential = true;
          position = 106;
        };

        # Work space
        "Google (Work)" = {
          container = containers.Work.id;
          url = "https://www.google.com/";
          isEssential = true;
          position = 401;
        };
        "Outlook (Work)" = {
          container = containers.Work.id;
          url = "https://owa.external.lmco.com/owa/";
          isEssential = true;
          position = 402;
        };
        MyLM = {
          container = containers.Work.id;
          url = "https://lmc-wz4hr-prod-qcdjf9te.workzonehr.cfapps.us10.hana.ondemand.com/site#workzone-home&/home";
          isEssential = true;
          position = 403;
        };
      };
    in
    {
      enable = true;

      languagePacks = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) [
        "en-GB"
      ];

      policies = {
        AutofillAddressEnabled = true;
        AutofillCreditCardEnabled = false;
        DisableAppUpdate = true;
        DisableFeedbackCommands = true;
        DisableFirefoxStudies = true;
        DisableTelemetry = true;
        DontCheckDefaultBrowser = true;
        NoDefaultBookmarks = true;
        # Proton Pass replaces the built-in manager.
        PasswordManagerEnabled = false;
        TranslateEnabled = false;
        EnableTrackingProtection = {
          Value = true;
          Locked = true;
          Cryptomining = true;
          Fingerprinting = true;
        };
        ExtensionSettings = extensions;
      };

      profiles.default = {
        name = "Default";
        isDefault = true;

        settings = {
          "browser.ctrlTab.sortByRecentlyUsed" = true;
        };

        containersForce = true;
        spacesForce = true;
        pinsForce = true;
        inherit containers spaces pins;
      };
    };
}
