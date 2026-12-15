## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

{
  config,
  lib,
  self,
  standardsLib,
  ...
}:
let
  inherit (config.famedly.standards.ci) steps;
  inherit (standardsLib) directory suffix;

  imageWorkflow = standardsLib.imageWorkflow { inherit config; };

  # We can't use `github.workflow` for this, it holds the display name.
  workflowId = project: "rust-image${suffix project}";

  # The member of a Cargo workspace has no lockfile of its own, cargo keeps the
  # one of the workspace at its root.
  lockfile =
    project:
    let
      own = "${directory project}Cargo.lock";
    in
    if builtins.pathExists "${self}/${own}" then own else "Cargo.lock";
in
{
  perSystem =
    { config, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.image.enable
      ) config.famedly.standards.rust.projects;

      mkWorkflow =
        project: projectConfig:
        let
          cfg = projectConfig.image;

          container = "smoke${suffix project}";
        in
        {
          name = "Build and push the container image${
            lib.optionalString (project != ".") " (${lib.removePrefix "./" project})"
          }";

          # The floor for every job here, the job that publishes raises it.
          permissions.contents = "read";

          on.pullRequest.branches = [ "**" ];
          on.push = {
            branches = [ "main" ];
            tags = [ "v*" ];
          };

          # A queue needs to see the build. Publishing skips itself there,
          # since the queue's ref would make a nonsense tag.
          on.mergeGroup = { };

          concurrency = {
            group = "${workflowId project}-\${{ github.ref }}";
            cancelInProgress = true;
          };

          jobs = {
            build = imageWorkflow.buildJob {
              inherit (cfg) runners;

              steps =
                steps.setup
                ++ [
                  # There is no step that compiles: the image is built from
                  # the package, so this builds the package first.
                  (imageWorkflow.buildStep {
                    inherit project;

                    name = "Build the image";
                    output = "rustImages";
                  })
                ]
                ++ lib.optional (cfg.healthPath != null) (
                  imageWorkflow.smokeTest {
                    name = "Smoke test the image";

                    inherit container;
                    image = cfg.name;

                    # An ephemeral port, so that concurrent jobs can't collide.
                    options = [ "--publish 127.0.0.1::${toString cfg.port}" ];

                    # Asked from the runner, which has a `curl`; the image
                    # has none.
                    checks = [
                      ''
                        url="http://$(docker port ${container} ${toString cfg.port}/tcp | head -1)${cfg.healthPath}"

                        for _ in $(seq 30); do
                          curl -fsS -o /dev/null "$url" && break
                          sleep 1
                        done

                        # Again, so that a service which never came up fails the
                        # step and not just the loop.
                        curl -fsS -o /dev/null "$url"
                      ''
                    ];
                  }
                )
                ++ [ imageWorkflow.uploadStep ];
            };

            publish = imageWorkflow.publishJob {
              needs = [ "build" ];
              reference = imageWorkflow.reference cfg;
              lockfile = lockfile project;
              release = config.famedly.standards.release.enable;
            };
          };
        };
    in
    {
      famedly.standards.buildsImages = lib.mkIf (projects != { }) true;

      githubActions.workflows = lib.mapAttrs' (
        project: projectConfig: lib.nameValuePair (workflowId project) (mkWorkflow project projectConfig)
      ) projects;

      # The registry a tag is pushed to, which is the one a release refers to.
      famedly.standards.release.signedImages = lib.mapAttrsToList (project: projectConfig: {
        reference = "${projectConfig.image.releaseRegistry}/${projectConfig.image.name}";
        workflow = "${workflowId project}.yml";
      }) projects;
    };
}
