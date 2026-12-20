{ pkgs, lib, ... }:

let
  # The orchestrator lives next to this module as real Python. writeText keeps
  # it out of a Nix string, where ''${ would need escaping.
  script = pkgs.writeText "focus-music.py" (builtins.readFile ./focus-music.py);

  # One track, looped. It lives outside the repo and this config already
  # hardcodes /home/thedreamdev paths (see AGENTS.md), so: absolute path.
  track = "/home/thedreamdev/Music/Escape Reality/Your Eyes.mp3";

  # Everything the script shells out to: niri for the focus event stream,
  # mpv for playback, pipewire for the pw-dump audio snapshot.
  runtimePath = lib.makeBinPath [ pkgs.niri pkgs.mpv pkgs.pipewire ];
in {
  systemd.user.services.focus-music = {
    Unit = {
      Description = "Loop background music only while the desktop is empty and nothing else plays audio";
      # Niri starts the session target; the service needs NIRI_SOCKET and
      # PipeWire, so it only makes sense inside a running graphical session.
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${pkgs.python3}/bin/python3 ${script}";
      Environment = [
        # The track path contains spaces: the whole assignment is quoted so
        # systemd does not split it into three.
        "FOCUS_MUSIC_FILE=\"${track}\""
        # Background music, not a main player: half volume.
        "FOCUS_MUSIC_VOLUME=50"
        "PATH=${runtimePath}"
      ];
      Restart = "on-failure";
      RestartSec = 5;
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };
}
