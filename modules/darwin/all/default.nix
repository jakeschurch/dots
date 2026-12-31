{
  config,
  lib,
  pkgs,
  flake,
  ...
}:
let
  cachesData = import ../../data/caches.nix;
in
{
  nix = {
    distributedBuilds = true;
    channel.enable = false;

    settings = {
      auto-optimise-store = false;
      build-users-group = "nixbld";
      cores = 0;
      experimental-features = "nix-command flakes";
      max-jobs = "auto";
      require-sigs = true;
      # Large Home Manager closures exceed macOS sandbox profile size limits.
      sandbox = false;
      sandbox-fallback = lib.mkForce true;
      substituters = cachesData.defaultUrlsFor "darwin";
      trusted-substituters = cachesData.defaultUrlsFor "darwin";
      trusted-public-keys = cachesData.defaultKeysFor "darwin";
      trusted-users = [
        "root"
        flake.config.me.username
      ];
    };
    optimise.automatic = false;
    gc = {
      automatic = true;
      options = "--delete-older-than 7d";
    };
  };

  ids.gids.nixbld = 350;
  ids.uids.nixbld = 350;

  nix.linux-builder = {
    enable = true;
    ephemeral = true;
    maxJobs = 4;
    config = {
      virtualisation = {
        darwin-builder = {
          diskSize = 60 * 1024; # 60GB for k3s images
          memorySize = 8 * 1024; # 8GB RAM
        };
        cores = 4;
      };
    };
  };

  # Fallback when location-based time zone (timezone.auto below) is unavailable.
  time.timeZone = "America/New_York";

  # A reconnected keyboard can lose its active mapping while hidutil still reports it.
  launchd.user.agents.keyboard-mapping = lib.mkIf config.system.keyboard.enableKeyMapping {
    serviceConfig = {
      ProgramArguments = [
        "/usr/bin/hidutil"
        "property"
        "--matching"
        "keyboard"
        "--set"
        (builtins.toJSON { UserKeyMapping = config.system.keyboard.userKeyMapping; })
      ];
      RunAtLoad = true;
      StartInterval = 30;
    };
  };

  system = {
    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToEscape = true;
    };

    defaults = {
      CustomUserPreferences."com.raycast.macos".raycastGlobalHotkey = "Command-49";
      # Set the time zone from the current location (needs Location Services).
      CustomSystemPreferences."/Library/Preferences/com.apple.timezone.auto".Active = true;
      controlcenter.BatteryShowPercentage = true;
      ".GlobalPreferences"."com.apple.mouse.scaling" = 1.5;
      spaces.spans-displays = false;
      WindowManager = {
        StandardHideWidgets = true;
        StageManagerHideWidgets = true;
      };
      NSGlobalDomain = {
        AppleInterfaceStyle = "Dark";
        AppleShowScrollBars = "WhenScrolling";
        NSAutomaticCapitalizationEnabled = true;
        NSAutomaticPeriodSubstitutionEnabled = true;
        "com.apple.swipescrolldirection" = false;
        _HIHideMenuBar = false;
        NSAutomaticWindowAnimationsEnabled = true;
        NSWindowShouldDragOnGesture = true;
      };

      dock = {
        autohide = true;
        orientation = "left";
        showhidden = true;
        mru-spaces = false;
        mineffect = "scale";
        minimize-to-application = true;
        expose-group-apps = true;
        tilesize = 38;
      };

      trackpad = {
        Clicking = true;
        TrackpadRightClick = true;
        TrackpadThreeFingerDrag = false;
      };

      screencapture = {
        location = "~/Documents/Screenshots";
        target = "clipboard";
      };

      menuExtraClock = {
        ShowAMPM = true;
        ShowDate = 0;
        ShowDayOfWeek = true;
      };

      finder = {
        AppleShowAllExtensions = true;
        AppleShowAllFiles = true;
        QuitMenuItem = true;
        FXEnableExtensionChangeWarning = false;
        FXPreferredViewStyle = "Nlsv";
        NewWindowTarget = "Recents";
        ShowExternalHardDrivesOnDesktop = true;
        ShowHardDrivesOnDesktop = false;
        ShowRemovableMediaOnDesktop = true;
      };
    };

    # Merge only Spotlight's shortcut so other macOS shortcuts are preserved.
    activationScripts.postActivation.text = ''
      /usr/sbin/systemsetup -setusingnetworktime on >/dev/null
      launchctl asuser "$(id -u ${lib.escapeShellArg flake.config.me.username})" \
        sudo --user=${lib.escapeShellArg flake.config.me.username} -- \
        /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
        ${lib.escapeShellArg (
          lib.generators.toPlist { escape = true; } {
            enabled = false;
            value = {
              parameters = [
                32
                49
                1048576
              ];
              type = "standard";
            };
          }
        )}
    '';

    stateVersion = 6;
  };

  environment = {
    extraOutputsToInstall = [
      "share"
      "man"
      "info"
      "doc"
      "devdoc"
    ];

    pathsToLink = [
      "/share"
      "/bin"
      "/usr/bin"
      "/doc"
      "/etc"
      "/info"
      "/share/doc"
    ];
  };

  documentation = {
    enable = true;
    doc.enable = true;
    man.enable = true;
    info.enable = true;
  };

  fonts.packages = import ../../data/nerd-fonts.nix pkgs;

  # Add ability to used TouchID for sudo authentication
  security.pam.services.sudo_local.touchIdAuth = true;
  # The sudo-session LaunchAgent clears this account-wide cache at login and logout.
  security.sudo.extraConfig = ''
    Defaults timestamp_timeout=-1
    Defaults:${flake.config.me.username} timestamp_type=global
    Defaults pwfeedback
  '';
}
