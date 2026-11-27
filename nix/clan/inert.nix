# What Clan sets on every machine that this repo doesn't ask for, turned back off, so moving a
# machine under Clan changes nothing on it but what the repo asks for (nix/scripts/tests/
# clan-inert.test.sh compares vgwsl2 under Clan with its sub-flake build):
# - Clan's recommended defaults (systemd-networkd, resolved, nix.settings): under WSL they fight its
#   generated resolv.conf and can drop the routes tailscale and SSH use.
# - networking.hostId (so /etc/hostid), which Clan gives every machine and only ZFS reads (to know a
#   pool is this host's). No machine here runs ZFS, so it's taken back where ZFS is off, forced,
#   whatever priority Clan sets it at; a ZFS machine keeps Clan's. A machine that wants a hostId
#   for something else says so here.
# tend: vg-dotfiles/Clan
{ config, lib, ... }:
{
  clan.core.enableRecommendedDefaults = false;
  networking.hostId = lib.mkIf (!config.boot.zfs.enabled) (lib.mkForce null);
}
