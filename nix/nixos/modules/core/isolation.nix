# Guest isolation on a box shared with other people (the standard users in profiles.users): the host is the owner's
# own tailnet node, so a guest must not reach past it, nor see the owner's or each other's work.
# - network: guests (primary group `guests`, which their Slurm jobs run under too) reach the internet
#   and MagicDNS only, never the tailnet or the LAN; inbound, the tailnet gets sshd alone
#   (modules.tailscale.trustTailnet off). The same holds for the Nix daemon's build users (nixbld):
#   a fixed-output derivation downloads as one, so a guest's build would otherwise reach the LAN for
#   them. The pool is shared, so the admin's builds can't fetch from there either (substitution runs
#   as root and flake inputs as the user, so neither is affected). A guest's rootless containers are
#   theirs too: their subordinate uids (a container's own users) get the rule. The rule set itself
#   is core.egress (egress.nix), which CI's build users use too
# - processes: /proc is mounted hidepid=invisible, so a guest sees only their own; the owner and the
#   services that inspect other users' processes are in `proc`
# - /tmp, /var/tmp, /dev/shm: each guest's sessions get private ones (pam_namespace), and each Slurm
#   job its own (modules.slurm)
# Tested end to end in a VM, every refusal beside a control: nix/nixos/tests/isolation.nix
# tend: vg-dotfiles/NixOS/Core
{ config, lib, usrlib, pkgs, username, ... }:
let
  cfg = config.core.headless.isolation;
  guests = config.profiles.standard;
  procGid = config.ids.gids.proc;

  # nixpkgs' pam_namespace reads its config from linux-pam's store path; this copy reads /etc/security
  pamNamespace = pkgs.linux-pam.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace modules/pam_namespace/pam_namespace.h \
        --replace-fail '(SCONFIG_DIR "/namespace' '("/etc/security/namespace'
    '';
  });
  # instance dirs live under a root-only prefix; `~` limits polyinstantiation to the listed users
  instances = "/var/lib/guest-tmp";
  users = "~${lib.concatStringsSep "," guests}";
  namespaceRule = {
    control = "required";
    modulePath = "${pamNamespace}/lib/security/pam_namespace.so";
    # after pam_unix and pam_loginuid, before pam_systemd
    order = config.security.pam.services.sshd.rules.session.systemd.order - 10;
  };
in {
  options.core.headless.isolation = {
    enable = usrlib.mkEnableOptionFalse "isolate the guest accounts: no tailnet or LAN from them, hidden processes, private /tmp";
  };

  config = lib.mkIf (cfg.enable && guests != [ ]) {
    users.groups.guests = { };
    users.users = lib.genAttrs guests (_: { group = "guests"; })
      // { ${username}.extraGroups = [ "proc" ]; };

    # internet only (egress.nix): the guests' own processes and jobs, every build's downloads, and
    # the guests' rootless containers
    core.egress = { groups = [ "guests" "nixbld" ]; subuidUsers = guests; };
    modules.tailscale.trustTailnet = false;

    # hidepid, as nixpkgs' old security.hideProcessInformation did, plus polkit (it checks the
    # processes asking it for authorization)
    boot.specialFileSystems."/proc".options = [ "hidepid=2" "gid=${toString procGid}" ];
    users.groups.proc.gid = procGid;
    systemd.services.systemd-logind.serviceConfig.SupplementaryGroups = [ "proc" ];
    systemd.services.polkit.serviceConfig.SupplementaryGroups = [ "proc" ];

    dot.help.privacy = {
      title = "What's private on this shared machine, and what you can reach from it";
      profiles = [ "standard" ];
      text = ''
        Your home directory, your /tmp, /var/tmp and /dev/shm are yours alone (a job gets its own /tmp too).
        You see only your own processes (ps, top) and your own Slurm jobs.
        From here you reach the internet, not the machine owner's network or tailnet.
        Something blocked that your work needs? Ask the admin.
      '';
    };

    environment.etc."security/namespace.conf".text = ''
      /tmp     ${instances}/tmp-     user   ${users}
      /var/tmp ${instances}/vartmp-  user   ${users}
      /dev/shm /dev/shm              tmpfs  ${users}
    '';
    systemd.tmpfiles.rules = [ "d ${instances} 0000 root root -" ];
    # the ssh sessions, and the user manager (systemd-run --user) they start
    security.pam.services.sshd.rules.session.namespace = namespaceRule;
    security.pam.services.systemd-user.rules.session.namespace = namespaceRule;
  };
}
