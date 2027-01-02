# Native ARM64 Steam launcher. The bootstrap is substituted by default.nix.
set -euo pipefail

# The kernel invokes nix-ld through /lib/ld-linux-aarch64.so.1. Set its
# environment explicitly so a terminal opened before relogin also works.
if [[ -e /run/current-system/sw/share/nix-ld/lib/ld.so ]]; then
  export NIX_LD=/run/current-system/sw/share/nix-ld/lib/ld.so
  export NIX_LD_LIBRARY_PATH=/run/current-system/sw/share/nix-ld/lib${NIX_LD_LIBRARY_PATH:+:$NIX_LD_LIBRARY_PATH}
fi

bootstrap=@BOOTSTRAP@
restart_status=42

if [[ $(id -u) == 0 ]]; then
  echo "steam: cannot run as root" >&2
  exit 1
fi

# Follow an existing ARM64 install, or initialise the default Steam directory.
steamroot=$(readlink -e "$HOME/.steam/steam" || true)
if [[ -z $steamroot || ! -x $steamroot/steamrtarm64/steam ]]; then
  steamroot=${XDG_DATA_HOME:-$HOME/.local/share}/Steam
  if [[ ! -x $steamroot/steamrtarm64/steam ]]; then
    (umask 077 && mkdir -p "$steamroot" && tar -xJf "$bootstrap" -C "$steamroot")
  fi
fi

# Steam otherwise defaults to x86 Proton. Keep this as a first-run default;
# later choices in Settings > Compatibility are left untouched.
config=$steamroot/config/config.vdf
if [[ ! -e $config ]]; then
  (
    umask 077
    mkdir -p "${config%/*}"
    cat >"$config" <<'VDF'
"InstallConfigStore"
{
  "Software"
  {
    "Valve"
    {
      "Steam"
      {
        "CompatToolMapping"
        {
          "0"
          {
            "name" "proton-experimental-arm64"
            "config" ""
            "priority" "75"
          }
        }
      }
    }
  }
}
VDF
  )
fi

mkdir -p "$HOME/.steam"
ln -sfn "$steamroot" "$HOME/.steam/steam"
ln -sfn "$steamroot" "$HOME/.steam/root"
ln -sfn "$steamroot/linuxarm64" "$HOME/.steam/sdkarm64"

cd "$steamroot"
while :; do
  status=0
  "$steamroot/steamrtarm64/steam" "$@" || status=$?
  ((status == restart_status)) || exit "$status"
done
