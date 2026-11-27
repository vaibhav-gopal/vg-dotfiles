# How the buildbot master on vgkraken is reached, as the tailscale instance's serve role settings
# (nix/clan/default.nix gives them to it): the web UI on the tailnet only, and GitHub's webhook path
# alone on the internet through Funnel, on an HTTPS port nothing else is served on (Funnel opens a
# whole port). nix/scripts/tests/funnel.test.sh checks the public part is exactly the hook path.
# tend: vg-dotfiles/Clan/buildbot-nix
rec {
  # the one public path: GitHub's webhook (buildbot's change hook), on Funnel's port 8443
  hookPath = "/change_hook/github";
  hookPort = 8443;

  # buildbot-nix's nginx (port 80): its web UI and OAuth login, tailnet-only at https://vgkraken.<tailnet>
  routes = [ { port = 80; } ];
  # public at https://vgkraken.<tailnet>:8443/change_hook/github, proxied to nginx at the same path
  funnel = [ { port = 80; path = hookPath; httpsPort = hookPort; } ];
}
