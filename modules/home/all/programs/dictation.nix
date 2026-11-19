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
in
{
  # Push-to-talk dictation: Super+D toggles recording (bound in hyprland.lua),
  # whisper.cpp transcribes locally, result is typed at the cursor via wtype.
  config = lib.mkIf (isLinux && osConfig.profiles.desktop.enable) {
    services.voxtype = {
      enable = true;
      # whisper.cpp on the GPU via Vulkan (NVIDIA); CPU build is far too slow
      # on a box that's often busy with microvms/builds.
      package = pkgs.voxtype-vulkan;
      settings = {
        state_file = "auto"; # required by `voxtype record toggle`
        hotkey.enabled = false; # compositor keybind drives it
        whisper = {
          model = "${whisperModel}";
          language = "en";
          on_demand_loading = false;
        };
        # voxtype's own OSD frontends aren't in the nixpkgs package; the
        # jakeschurch/voxtype noctalia plugin is the indicator instead.
        osd.enabled = false;
        audio = {
          max_duration_secs = 120;
          feedback.enabled = true;
        };
        output = {
          mode = "type";
          fallback_to_clipboard = true;
          # Give the user time to let go of Super so typed letters don't
          # become Super+<key> shortcuts.
          pre_type_delay_ms = 150;
          notification = {
            on_recording_start = false;
            on_transcription = false;
            on_no_speech = true;
          };
        };
      };
    };
  };
}
