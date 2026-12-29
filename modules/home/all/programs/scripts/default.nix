{
  pkgs,
  ...
}:
let

  inherit (pkgs) lib;
  inherit (lib) mkScript;
  inherit (pkgs)
    python3
    asciinema
    asciinema-agg
    ffmpeg
    jq
    coreutils
    mosh
    coreutils-prefixed
    gnutar
    gzip
    bzip2
    xz
    unzip
    p7zip
    unrar
    zstd
    ;

  # spell-check-env-vars = lib.mkScript {
  #   pname = "spell-check-env-vars";
  #   src = ./spell_check_env_vars.py;
  #   propagatedBuildInputs = lib.singleton (
  #     python3.withPackages (
  #       ps: with ps; [
  #         pyspellchecker
  #       ]
  #     )
  #   );
  #   description = "Spell check env vars";
  # };

  record-gif = mkScript {
    pname = "record-gif";
    src = ./record-gif.sh;
    propagatedBuildInputs = [
      asciinema
      asciinema-agg
    ];
    description = "Record a gif";
  };

  gif2mp4 = mkScript {
    pname = "gif2vid";
    src = ./gif2vid.sh;
    propagatedBuildInputs = [ ffmpeg ];
    description = "Make mp4 from gif";
  };

  parse-aws-config = mkScript {
    pname = "parse_aws_config";
    src = ./parse_aws_config.py;
    propagatedBuildInputs = lib.singleton (
      python3.withPackages (
        ps: with ps; [
          configparser
        ]
      )
    );

    description = "Parse AWS config script";
  };

  aws-login = mkScript {
    pname = "aws-login";
    src = ./aws_profile_login.sh;
    propagatedBuildInputs = [
      jq
      coreutils
      parse-aws-config
    ];
    description = "AWS login script";
  };

  fg-commit-wrapper = mkScript {
    pname = "fg-commit";
    src = ./fg-commit-wrapper.sh;
    propagatedBuildInputs = [ coreutils ];
    description = "Prepare commit message for fg features";
  };

  motd = mkScript {
    pname = "motd";
    src = ./motd/motd.sh;
    description = "Message of the day";
    propagatedBuildInputs = with pkgs; [ yq-go ];
  };

  ssh-wrapper = mkScript {
    pname = "ssh-wrapper";
    src = ./ssh-wrapper.sh;
    description = "ssh wrapper";
    propagatedBuildInputs = [ mosh ];
  };

  nvim-wrapper = mkScript {
    pname = "nvim-wrapper";
    src = ./nvim-wrapper.sh;
    description = "neovim wrapper";
    propagatedBuildInputs = [ coreutils-prefixed ];
  };

  notify-when = mkScript {
    pname = "notify-when";
    src = ./notify-when.sh;
    description = "Run command and notify on success";
    propagatedBuildInputs = [ pkgs.libnotify ];
  };

  extract = mkScript {
    pname = "extract";
    src = ./extract.sh;
    propagatedBuildInputs = [
      gnutar
      gzip
      bzip2
      xz
      unzip
      p7zip
      unrar
      zstd
    ];
    description = "Extract any archive format";
  };

  clipboard-key = mkScript {
    pname = "clipboard-key";
    src = ./clipboard-key.sh;
    propagatedBuildInputs = [
      jq
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      pkgs.cliphist
      pkgs.wtype
    ];
    description = "Route Super+C/V to the right clipboard shortcut per app";
  };
  cliphist-pick = mkScript {
    pname = "cliphist-pick";
    src = ./cliphist-pick.sh;
    propagatedBuildInputs = [
      jq
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      pkgs.cliphist
      pkgs.wtype
    ];
    description = "Open cliphist picker in floating wezterm and paste selection";
  };
  termcopy = mkScript {
    pname = "termcopy";
    src = ./termcopy.sh;
    propagatedBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      pkgs.wl-clipboard
      pkgs.xclip
      pkgs.xsel
    ];
    description = "Copy stdin to clipboard, dispatching by OS/display server";
  };
  # Short name for termcopy: `cmd | copy`. (No clipboard `paste` — that would
  # shadow coreutils paste; use termpaste.)
  copy = pkgs.writeShellScriptBin "copy" ''exec ${lib.getExe termcopy} "$@"'';
  termpaste = mkScript {
    pname = "termpaste";
    src = ./termpaste.sh;
    propagatedBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      pkgs.wl-clipboard
      pkgs.xclip
      pkgs.xsel
    ];
    description = "Write clipboard to stdout, dispatching by OS/display server";
  };
  cliphist-pic = mkScript {
    pname = "cliphist-pic";
    src = ./cliphist-pic.sh;
    propagatedBuildInputs = [
      jq
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      pkgs.cliphist
      pkgs.wtype
    ];
    description = "Open cliphist image picker in floating wezterm and paste selection";
  };

in
{
  home.packages = [
    pkgs.nh
    (pkgs.writeShellApplication {
      name = "nh-pick";
      runtimeInputs = [
        pkgs.nh
        jq
        pkgs.fzf
      ];
      text = ''
        nh search packages --json --limit 100 "$@" \
          | jq -r '
              def name_column:
                if length > 42 then .[:41] + "…" else . + (" " * (42 - length)) end;
              .results[] | [
                .package_attr_name,
                ((.package_attr_name | name_column) + "  " + (.package_pversion // "—")),
                ((.package_description // "No description available.") | gsub("\\s+"; " "))
              ] | @tsv
            ' \
          | fzf --prompt='Nix package › ' --layout=reverse --border=rounded \
              --header="$(printf '%-42s  %s' PACKAGE VERSION)" \
              --delimiter='\t' --with-nth=2 --accept-nth=1 \
              --preview='printf "%s\n\n%s\n" {1} {3}' --preview-window='down,5,wrap'
      '';
    })
    parse-aws-config
    aws-login
    fg-commit-wrapper
    motd
    ssh-wrapper
    nvim-wrapper
    gif2mp4
    record-gif
    extract
    notify-when
    termcopy
    copy
    termpaste
    # spell-check-env-vars
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    clipboard-key
    cliphist-pick
    cliphist-pic
  ];

  home.file.".config/motd/quotes.yaml".source = ./motd/quotes.yaml;
}
