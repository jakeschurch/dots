{ inputs, ... }:
let
  inherit (inputs) self deploy-rs;
  activateNixos = host: deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.${host};
in
{
  flake.deploy.nodes = {
    beebs-dream-pc = {
      hostname = "192.168.5.11";
      sshUser = "jake";
      sshOpts = [
        "-p"
        "22222"
        "-i"
        "~/.ssh/id_apollo"
        "-oIdentitiesOnly=yes"
        "-oForwardAgent=no"
        "-oStrictHostKeyChecking=yes"
      ];
      magicRollback = true;
      autoRollback = true;
      profiles.system = {
        user = "root";
        path = activateNixos "beebs-dream-pc";
      };
    };

    apollo = {
      hostname = "10.10.5.7";
      sshUser = "jake";
      sshOpts = [
        "-p"
        "22222"
      ];
      profiles.system = {
        user = "root";
        path = activateNixos "apollo";
      };
    };

    artemis = {
      hostname = "10.10.5.110";
      sshUser = "jake";
      sshOpts = [
        "-p"
        "22222"
      ];
      profiles.system = {
        user = "root";
        path = activateNixos "artemis";
      };
    };
  };

  # Catch deploy-rs schema errors at `nix flake check`
  flake.checks.x86_64-linux = deploy-rs.lib.x86_64-linux.deployChecks inputs.self.deploy;
}
