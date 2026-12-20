{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux;

  # Pinned in the store so the daemon never downloads at runtime.
  whisperModel = pkgs.fetchurl {
    name = "ggml-small.en.bin";
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en.bin";
    sha256 = "0p8yqkwvpl9lyy43yajk305bps0v5z1qgyg0jwh35j7cb1nqs4y6";
  };

  # Start/stop cues played through PipeWire as short-lived processes. voxtype's
  # built-in feedback keeps one ALSA output stream open for the daemon's whole
  # life; when the default sink changes it wedges in a POLLERR loop (~50k log
  # lines/min, most of a CPU core) and never recovers.
  cue =
    name:
    pkgs.writeShellScript "voxtype-cue-${name}" ''
      ${pkgs.util-linux}/bin/setsid -f ${pkgs.pipewire}/bin/pw-play \
        ${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/${name}.oga \
        >/dev/null 2>&1 </dev/null
    '';

  hyprctl = lib.getExe' osConfig.programs.hyprland.package "hyprctl";
  # Streaming bypasses Voxtype's modifier-release guard. Suppress compositor
  # shortcuts only during output and leave any other active submap alone.
  typingSubmap = pkgs.writeShellScript "voxtype-typing-submap" ''
    [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || exit 0
    current="$(${hyprctl} submap)" || exit
    case "$1:$current" in
      enter:default) ${hyprctl} dispatch 'hl.dsp.submap("voxtype_typing")' ;;
      leave:voxtype_typing) ${hyprctl} dispatch 'hl.dsp.submap("reset")' ;;
    esac
  '';
in
{
  # Streaming dictation: Super+D toggles recording (bound in hyprland.lua),
  # whisper.cpp transcribes locally, result is typed at the cursor via wtype.
  config = lib.mkIf (isLinux && osConfig.profiles.desktop.enable) {
    services.voxtype = {
      enable = true;
      # whisper.cpp on the GPU via Vulkan (NVIDIA); CPU build is far too slow
      # on a box that's often busy with microvms/builds.
      package = pkgs.voxtype-vulkan;
      # The HM unit's PATH is only coreutils+which; voxtype runs the
      # pre_*_command hooks through `sh -c`, so a shell must be on it too.
      # (Later PATH= assignments win in systemd's Environment=.)
      environment.PATH = lib.makeBinPath [
        pkgs.bash
        pkgs.coreutils
        pkgs.which
      ];
      settings = {
        state_file = "auto"; # required by `voxtype record toggle`
        hotkey.enabled = false; # compositor keybind drives it
        whisper = {
          model = "${whisperModel}";
          language = "en";
          on_demand_loading = false;
          # Type text while still speaking: whisper re-transcribes a sliding
          # window and types each settled chunk (~0.1s per pass on the GPU).
          streaming = true;
        };
        # voxtype's own OSD frontends aren't in the nixpkgs package; the
        # jakeschurch/voxtype noctalia plugin is the indicator instead.
        osd.enabled = false;
        audio = {
          max_duration_secs = 120;
          feedback.enabled = false; # see `cue` above
          external_trigger_stop_command = "${cue "device-removed"}";
        };
        output = {
          mode = "type";
          fallback_to_clipboard = true;
          # Give the user time to let go of Super so typed letters don't
          # become Super+<key> shortcuts.
          pre_type_delay_ms = 150;
          pre_recording_command = "${cue "device-added"}";
          notification = {
            on_recording_start = false;
            on_transcription = false;
            on_no_speech = true;
          };
        }
        // lib.optionalAttrs osConfig.programs.hyprland.enable {
          pre_output_command = "${typingSubmap} enter";
          post_output_command = "${typingSubmap} leave";
        };
      };
    };
  };
}
