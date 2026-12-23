## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# An image that is the closure of a package of the flake and nothing else: the
# libraries the package links come with it, and one that is linked statically
# comes alone.
#
# Nothing here knows what language the package was written in, which is the
# point. A Rust service, a Node server or a C daemon differ in how they are
# built, and the package is where that is said; once built, each is a store
# path with a main program. Whatever else one needs at runtime — its
# configuration, its interpreter, the arguments it is started with — belongs
# in the package too, so a project whose main program needs wrapping wraps it
# there, with `makeWrapper` or a script, rather than asking the image for files.
{
  lib,
  imageOptions,
  ociLabels,
}:
{
  # The options, as a module for the submodule that holds them under `prefix`:
  # `[ "image" ]` for a project's image, `[ ]` for an image of its own.
  module =
    prefix:
    { config, ... }:
    let
      cfg = lib.getAttrFromPath prefix config;
      path = lib.concatStringsSep "." ([ "config" ] ++ prefix);
    in
    {
      # Imported rather than merged into the options below, since both
      # declare `runners`.
      imports = [
        {
          options = lib.setAttrByPath prefix (imageOptions {
            uid = cfg.user.uid;
            uidPath = "${path}.user.uid";
          });
        }
      ];

      # This covers both what goes into the image and what CI does with it,
      # since the workflow reads half of these options too.
      options = lib.setAttrByPath prefix {
        package = lib.mkOption {
          description = ''
            The package to ship. Its `meta.mainProgram` is what the
            image runs.
          '';
          type = lib.types.package;
          example = lib.literalExpression "config.packages.default";
        };

        healthPath = lib.mkOption {
          description = ''
            Path of the health endpoint, or `null` for none. CI then
            starts the image and asks it before the image is pushed.

            The image itself carries no healthcheck: Kubernetes asks the
            endpoint itself, and a `curl` in the image would bring a libc
            and a TLS library into one that may hold nothing but a static
            binary.
          '';
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/healthz";
        };

        runners = {
          arm64 = lib.mkOption {
            description = ''
              Runner that builds the arm64 image.

              Building the image compiles the package, so a project
              that waits on this can name a larger runner here.
            '';
            type = lib.types.str;
            default = "ubuntu-24.04-arm";
          };

          arm64Release = lib.mkOption {
            description = ''
              Runner that builds the arm64 release image, for projects
              that want to spend more on it than on nightlies.
            '';
            type = lib.types.str;
            default = cfg.runners.arm64;
            defaultText = "${path}.runners.arm64";
          };
        };
      };
    };

  mkImage =
    pkgs: cfg:
    # A function for what CI knows and a build by hand does not: there is no
    # commit to name outside of a run.
    {
      # The main program as built outside of Nix, for a loop that cannot wait
      # for the package: cargo on a developer's machine recompiles what
      # changed, and a static binary it cross-compiles goes into this same
      # image there, whatever that machine is. The package is not evaluated
      # then, since it may not be buildable on that machine.
      binary ? null,
      source ? null,
      revision ? null,
      version ? null,
    }:
    let
      program =
        if binary == null then
          lib.getExe cfg.package
        else
          "${
            pkgs.runCommand "${cfg.name}-binary" { } ''
              install -Dm555 ${binary} $out/bin/${cfg.name}
            ''
          }/bin/${cfg.name}";
    in
    pkgs.dockerTools.streamLayeredImage {
      inherit (cfg) name;
      tag = "latest";

      contents = [ pkgs.dockerTools.caCertificates ];

      # Many programs write a temporary file without asking for a volume, and
      # a volume mounted over this keeps the mode it had here.
      fakeRootCommands = ''
        mkdir tmp
        chmod 1777 tmp
      '';

      config = {
        # Not `Cmd`: Kubernetes replaces that with a container's `args`, and
        # appends them to this.
        Entrypoint = [ program ];
        User = "${toString cfg.user.uid}:${toString cfg.user.gid}";

        # What the package ships is found by name, as an exec probe names
        # it. Only that: the image gains no shell and no other tool.
        Env = [ "PATH=${dirOf program}" ];

        Labels = ociLabels {
          inherit source revision version;
          title = cfg.name;
        };

        ExposedPorts."${toString cfg.port}/tcp" = { };
      };
    };
}
