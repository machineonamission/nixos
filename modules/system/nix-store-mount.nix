# /nix/store mount options — workaround for the read-only store regression.
#
# nixpkgs (Dec 2026) made `boot.nixStoreMountOpts` default to
# [ "x-initrd.mount" "ro" "nodev" "nosuid" ]: prepare-root bind-mounts
# /nix/store read-only at boot, and the option docs promise the store daemon
# "will undo the bind mount". That promise only holds for the *unprivileged*
# daemon — nix-daemon.nix drops `ro` for that variant precisely because
# "We can't remount rw while unprivileged". With the default root daemon
# nothing remounts, so after the first boot into such a generation every
# nix operation dies on its store lockfile:
#
#   error: opening lock file "/nix/store/…-foo.drv.lock": Read-only file system
#
# (verified on MelTab1 2026-12-30: `nixos-rebuild switch` from the *previous*
# generation works, the reboot into the new one bricks all nix builds until
# `mount -o remount,rw,bind /nix/store`).
#
# Keep the nodev/nosuid hardening, drop ro until upstream makes the ro store
# work with the root daemon (then delete this module).
{
  boot.nixStoreMountOpts = [
    "x-initrd.mount"
    "nodev"
    "nosuid"
  ];
}
