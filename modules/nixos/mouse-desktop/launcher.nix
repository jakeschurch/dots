{ pkgs, noctalia }:
let
  shortcut =
    name: desktopName: icon: keywords: command:
    pkgs.makeDesktopItem {
      name = "noctalia-${name}";
      inherit desktopName keywords;
      icon = "${icon}-symbolic";
      exec = "${noctalia}/bin/noctalia msg ${command}";
      categories = [ "Settings" ];
    };
in
[
  (shortcut "wallpapers" "Wallpapers" "preferences-desktop-wallpaper" [
    "background"
    "backdrop"
    "desktop picture"
  ] "panel-open wallpaper")
  (shortcut "rotation" "Wallpaper Rotation & Slideshow" "preferences-desktop-wallpaper" [
    "shuffle"
    "rotate"
    "wallpaper settings"
  ] "settings-open wallpaper")
  (shortcut "brightness" "Brightness" "display-brightness" [
    "dim"
    "screen"
    "backlight"
  ] "panel-open control-center monitor")
  (shortcut "night-light" "Night Light" "night-light" [
    "warmth"
    "temperature"
    "blue light"
    "night shift"
  ] "settings-open location")
  (shortcut "sound" "Sound & Volume" "audio-volume-high" [
    "microphone"
    "mic"
    "speakers"
    "headphones"
  ] "panel-open control-center audio")
  (shortcut "wifi" "Wi-Fi" "network-wireless" [
    "wifi"
    "internet"
    "wireless"
    "ethernet"
  ] "panel-open control-center network")
  (shortcut "screenshot" "Screenshot" "camera-photo" [
    "capture"
    "snip"
    "screengrab"
  ] "screenshot-region")
  (shortcut "ocr" "OCR – Copy Text from Screen" "edit-copy" [
    "extract text"
    "recognize text"
    "scan text"
  ] "plugin alexander/screen-toolkit:service all ocr")
  (shortcut "toolkit" "Screen Toolkit" "scanner" [
    "color picker"
    "qr code"
    "record screen"
  ] "panel-open alexander/screen-toolkit:panel")
  (shortcut "cursor" "Cursor Themes" "input-mouse" [
    "pointer"
    "mouse"
  ] "panel-open vn1k/cursor:manager")
  (shortcut "appearance" "Appearance" "preferences-system" [
    "theme"
    "colors"
    "dark mode"
    "palette"
  ] "settings-open appearance")
]
