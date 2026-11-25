{
  flake,
  pkgs,
  lib,
  ...
}:
{
  # Ships the prebuilt nix-index database: swaps in the db-bearing nix-index
  # package AND symlinks the db into ~/.cache/nix-index (symlinkToCacheHome
  # defaults to programs.nix-index.enable). Without this the plain home-manager
  # nix-index module leaves an empty cache and nix-locate errors "database
  # corrupt". Set below in programs.nix-index.
  imports = [ flake.inputs.nix-index-database.homeModules.nix-index ];

  home = {
    packages =
      with pkgs;
      [
        argocd
        (pipx.overridePythonAttrs (_: {
          doCheck = false;
        }))
        uv
        nix-update
        ssm-session-manager-plugin
        kind
        lynx
        # _1password-cli
        ffmpeg
        mtr
        conftest
        libressl
        beads

        nodejs
        (
          (python313.withPackages (
            ps:
            with ps;
            [
              requests
              pip
              debugpy
              proselint
              poetry-core
              toolz
              pylama
              black
              isort
              flake8
              neovim
              mypy
            ]
            # Solaar's HID++ libs (logitech_receiver) for the noctalia
            # mx-control plugin, which runs its helper with the bare `python3`
            # on PATH. Rebuilt against this interpreter: the top-level solaar is
            # built for nixpkgs' default python and its C deps won't load here.
            ++ lib.optionals pkgs.stdenv.isLinux [
              (toPythonModule (pkgs.solaar.override { python3Packages = ps; }))
            ]
          )).override
            {
              # solaar vendors hid_parser AND propagates python-hid-parser
              ignoreCollisions = true;
              # logitech_receiver.diversion does gi.require_version("Gdk", "3.0");
              # solaar's own wrapper sets GI_TYPELIB_PATH, bare python doesn't.
              makeWrapperArgs = lib.optionals pkgs.stdenv.isLinux [
                "--prefix"
                "GI_TYPELIB_PATH"
                ":"
                (lib.makeSearchPath "lib/girepository-1.0" (
                  map lib.getLib [
                    gtk3
                    pango
                    gdk-pixbuf
                    atk
                    harfbuzz
                    glib
                    gobject-introspection
                  ]
                ))
              ];
            }
        )

        mermaid-cli

        sshuttle

        chafa
        act

        procs
        gnused
        gnugrep

        moreutils
        cloudflared
        mosh

        bat
        bat-extras.batdiff
        bat-extras.batwatch
        bat-extras.batman
        bat-extras.prettybat
        wget
        lsd
        dust

        terraform
        asciinema
        asciinema-agg

        kubectl
        kubectx
        kubernetes-helm
        kubernetes-helmPlugins.helm-diff
        kubelogin-oidc
        # Upstream tests need git + network in the sandbox; skip them.
        (flake.inputs.argonaut.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
          doCheck = false;
        })

        lazydocker
        docker-credential-helpers
        pass
        colima
        dive
        docker-compose

        jq
        tealdeer
        nix-tree
        libiconv

        sd
        tokei
        (aspellWithDicts (
          ds: with ds; [
            en
          ]
        ))
        coreutils
        expect
        difftastic

        arion

        sops
        ssh-to-pgp
        gnupg

        ctags
        bun2nix

        pre-commit

        yq-go
        docker

        awscli2
        entr
        watch
        grex
        nix-output-monitor
        nvd
        bc
        gotop
      ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        ccache
        waypipe
        xauth
      ];

    file."Documents/Templates" = {
      source = ../../../Templates;
      recursive = true;
    };

    file.".isort.cfg".text = ''
      [settings]
      multi_line_output=3
      including_trailing_comma=True
      balanced_wrapping=True
      sections=FUTURE,STDLIB,THIRDPARTY,PANDAS,FIRSTPARTY,LOCALFOLDER
      line_length=100
      force_to_top=True
    '';

    # Point cgo at Apple's clang on darwin.
    #
    # `go env CC` is the unqualified "clang", so Go resolves it from PATH. A
    # nix clang wrapper arrives transitively on the profile PATH (ghc, python3
    # and the mkScript packages all reference clang-wrapper) and wins over
    # /usr/bin/clang. That wrapper only knows the macOS SDK when the nix stdenv
    # has exported its sysroot flags, which nothing does in an interactive
    # shell, so any cgo link that touches a system library fails:
    #
    #   ld: library not found for -lresolv
    #
    # Go's net package asks for -lresolv on darwin whenever cgo is enabled, so
    # this hits `go build` on essentially anything that opens a socket.
    # /usr/bin/clang finds its own SDK without help.
    sessionVariables = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      CC = "/usr/bin/clang";
      CXX = "/usr/bin/clang++";
    };
  };

  xdg.configFile = {
    "vale/.vale.ini".text = ''
      StylesPath = styles
      MinAlertLevel = suggestion
      Packages = Google, write-good, proselint, MDX

      [formats]
      # Python + Markdown
      py = md

      # Go + Markdown
      go = md

      # ts + Markdown
      ts = md

      [*.{rs,md,py,go,ts,sh}]
      BasedOnStyles = Vale

      [*.md]
      BasedOnStyles = Vale, Google, write-good, proselint
    '';
  };

  programs = {
    zathura.enable = pkgs.stdenv.hostPlatform.isLinux;

    nix-index = {
      enable = true;
      enableFishIntegration = true;
    };
    # `, <cmd>` runs a program without installing it. Ships its own wrapped
    # copy of the prebuilt index, so there is nothing to build locally.
    nix-index-database.comma.enable = true;
    command-not-found.enable = false;

    info.enable = true;
    man = {
      enable = true;
      generateCaches = true;
    };

    nix-your-shell = {
      enable = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
    };

    readline = {
      enable = true;

      extraConfig = ''
        set editing-mode vi
        set convert-meta on
        set show-all-if-ambiguous on
        set horizontal-scroll-mode Off
        set bell-style none
        set keymap vi-command

        # Color files by types
        # Note that this may cause completion text blink in some terminals (e.g. xterm).
        set colored-stats On

        # Append char to indicate type
        set visible-stats On

        # Mark symlinked directories
        set mark-symlinked-directories On

        # Color the common prefix
        set colored-completion-prefix On

        # Color the common prefix in menu-complete
        set menu-complete-display-prefix On

        # Enable case-insensitive completion
        set completion-ignore-case On

        # Enable incremental searching (like in vim)
        set show-mode-in-prompt On

        # Bind 'Ctrl-r' to search history incrementally (like in vim)
        "\C-r": reverse-search-history

        # Bind 'Ctrl-f' to open the current line in an editor (like in vim)
        "vv": edit-and-execute-command

        "k": history-search-backward
        "j": history-search-forward

        # Bind 'h' and 'l' to move left and right in command mode
        "h": backward-char
        "l": forward-char

        # Bind '/' to incremental search forward
        "/": history-search-forward

        # Bind '?' to incremental search backward
        "?": history-search-backward

        # Bind 'Ctrl-l' to clear the screen (like in vim)
        "\C-l": clear-screen
      '';
    };

    bash = {
      enable = true;
      enableCompletion = true;
      initExtra = ''
        set -o vi
      '';
    };

    fzf = {
      enable = true;
      defaultCommand = "rg --files --hidden --no-heading --height 40% --pcre2 --ignore-file=~/.rgignore";
      defaultOptions = [
        "--extended"
        "--cycle"
      ];
      historyWidget.options = [
        "--sort"
        "--preview 'echo {}' --preview-window down:3:hidden:wrap --bind '?:toggle-preview'"
      ];
      fileWidget.command = "fd --type f --ignore --hidden";
      fileWidget.options = [
        "--preview 'bat --color=always --style=numbers --line-range=:200 {}'"
      ];
      enableBashIntegration = true;
      enableFishIntegration = true;
      enableZshIntegration = true;
    };

    starship = {
      enable = true;
      enableBashIntegration = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
      settings = {
        add_newline = true;
        character = {
          success_symbol = "[ ♥ ](bold red)";
          error_symbol = "[ 💔](bold red)";
          vicmd_symbol = "[ 💎](bold blue)";
        };
        rust = {
          symbol = "🦀 ";
        };
        directory = {
          truncation_length = 3;
          truncate_to_repo = true; # truncates to git root instead of home
        };
        hostname = {
          ssh_only = true;
          format = "on [$hostname](bold red) ";
        };
        cmd_duration = {
          min_time = 300000;
        };
        aws = {
          disabled = false;
          symbol = "☁️ ";
          format = "on [$symbol$profile]($style) ";
        };
        kubernetes = {
          disabled = false;
          contexts = [
            {
              context_pattern = ".*/(?<cluster>fg-.*?)";
              context_alias = "$cluster";
              symbol = "🚢 ";
            }
          ];
        };
        time = {
          disabled = false;
          use_12hr = true;
        };

        git_state.disabled = true;
        git_status.disabled = true;
        java.disabled = true;
        nodejs.disabled = true;
        package.disabled = true;
        ruby.disabled = true;
      };
    };

    zoxide = {
      enable = true;
      enableBashIntegration = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
    };
  };
}
