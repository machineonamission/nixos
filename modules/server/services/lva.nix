# Rootless Linux Voice Assistant using melody's lingering user PipeWire session.
# No Sendspin player is assumed on this host; LVA's own speaker is the output.
{
  virtualisation.oci-containers = {
    backend = "podman";
    containers.lva = {
      image = "ghcr.io/ohf-voice/linux-voice-assistant-pr:726";
      pull = "missing";
      podman.user = "melody";
      user = "1000:1000";
      networks = [ "host" ];
      capabilities.SYS_NICE = true;
      extraOptions = [
        "--group-add=audio"
        "--security-opt=apparmor=unconfined"
      ];

      environment = {
        CLIENT_NAME = "lva_melserver2";
        HOST = "0.0.0.0";
        PORT = "6053";
        # The unauthenticated peripheral API stays on loopback.
        PERIPHERAL_HOST = "127.0.0.1";
        ENABLE_ZEROCONF = "1";
        ENABLE_SENDSPIN_BRIDGE = "0";
        ENABLE_VOLUME_HARDWARE_SYNC = "1";
        ENABLE_THINKING_SOUND = "1";
        LISTEN_DURING_WAKE_SOUND = "1";

        XDG_RUNTIME_DIR = "/run/user/1000";
        PULSE_SERVER = "unix:/run/user/1000/pulse/native";
        PULSE_COOKIE = "/run/user/1000/pulse/cookie";
        LVA_XDG_RUNTIME_DIR = "/run/user/1000";
        LVA_PULSE_SERVER = "unix:/run/user/1000/pulse/native";
        LVA_PULSE_COOKIE = "/run/user/1000/pulse/cookie";

        # HA 2026.12 compatibility shim; see the adjacent Python file.
        PYTHONPATH = "/app/patches";
      };

      volumes = [
        "lva-wakewords:/app/wakewords"
        "lva-configuration:/app/configuration"
        "lva-custom-wakewords:/app/wakewords/custom"
        "lva-sounds:/app/sounds/custom"
        "/run/user/1000:/run/user/1000:ro"
        "/etc/localtime:/etc/localtime:ro"
        "/etc/timezone:/etc/timezone:ro"
        "${./lva_sitecustomize.py}:/app/patches/sitecustomize.py:ro"
      ];
    };
  };

  # The OCI module runs this as melody. Wait for the user manager so PipeWire's
  # user sockets have a chance to start before the container is launched.
  systemd.services.podman-lva = {
    wants = [ "user@1000.service" ];
    after = [ "user@1000.service" ];
    environment.XDG_RUNTIME_DIR = "/run/user/1000";
  };

  networking.firewall.allowedTCPPorts = [ 6053 ];
}
