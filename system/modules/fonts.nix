{ config, pkgs, ... }: {
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    monocraft
    inter
    jetbrains-mono
    merriweather
    (google-fonts.override { fonts = [ "Playfair Display" "Pinyon Script" "Inter" ]; })
  ];
}
