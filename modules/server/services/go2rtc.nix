# Webcam and microphone are separate go2rtc sources. The FFmpeg device source
# chooses video OR audio in one query; it does not combine both in one input.
# Video is MJPEG passthrough at a mode confirmed on the HP camera.
{
  services.go2rtc = {
    enable = true;
    settings.streams = {
      melserver2-cam = "ffmpeg:device?video=/dev/video0&input_format=mjpeg&video_size=640x480&framerate=15#video=mjpeg";
      melserver2-mic = "ffmpeg:device?audio=hw:0,0&channels=1&sample_rate=16000#audio=opus";
    };
  };

  # The native module grants video; ALSA capture also needs the audio group.
  # Lists are merged, so add only audio here to avoid a duplicate video entry.
  systemd.services.go2rtc.serviceConfig.SupplementaryGroups = [ "audio" ];

  networking.firewall = {
    allowedTCPPorts = [
      1984 # API/UI
      8554 # RTSP
      8555 # WebRTC
    ];
    allowedUDPPorts = [ 8555 ];
  };
}
