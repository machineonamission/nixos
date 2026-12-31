# PipeWire provides the built-in speaker and microphone to the rootless LVA.
# Keep the user session: melody lingers so it starts without an interactive login.
{
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    systemWide = false;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
}
