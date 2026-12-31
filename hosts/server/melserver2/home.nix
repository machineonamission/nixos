# MelServer2 user environment: deliberately slim (this is a server).
{ pkgs, ... }:
{
  home.username = "melody";
  home.homeDirectory = "/home/melody";

  home.packages = with pkgs; [
    ffmpeg
    v4l-utils # webcam sanity checks
  ];

  programs.git.enable = true;
  home.stateVersion = "26.11";
}
