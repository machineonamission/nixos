# Melody is the only interactive user. SSH keys are the intended login;
# no placeholder password is committed to this public repository.
{
  users.users.melody = {
    isNormalUser = true;
    uid = 1000;
    description = "Melody";
    # Needed for the rootless LVA container and its user PipeWire session.
    linger = true;
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
      "render"
      "input"
      "audio"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEiF/cMzJoAYv9ykHcuMSQLRq1mu7Bx+X8Z9yzxCvoj9 melody@mel-desktop"
    ];
  };
}
