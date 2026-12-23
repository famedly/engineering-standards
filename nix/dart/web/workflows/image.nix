## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0
{
  config,
  lib,
  standardsLib,
  ...
}:
let
  allowed-actions = config.famedly.standards.allowed-action-versions;
  inherit (standardsLib) directory suffix;

  imageWorkflow = standardsLib.imageWorkflow { inherit config; };
in
{
  perSystem =
    { config, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.web.enable && project.web.image.enable
      ) config.famedly.standards.dart.projects;

      # The site was built once in `build`, and every destination ships those
      # same bytes.
      mkJobs =
        project: projectConfig:
        imageWorkflow.webJobs {
          inherit project;
          output = "dartWebImages";
          container = "smoke-web${suffix project}";
          cfg = projectConfig.web.image;
          lockfile = "${directory project}pubspec.lock";
          release = config.famedly.standards.release.enable;

          needs = [ "build" ];

          prepare = [
            {
              uses = allowed-actions."actions/download-artifact".uses;

              with_ = {
                name = projectConfig.web.artifact;
                path = "site";
              };
            }
          ];
        };
    in
    {
      famedly.standards.buildsImages = lib.mkIf (projects != { }) true;

      githubActions.workflows = lib.mapAttrs' (
        project: projectConfig:
        lib.nameValuePair projectConfig.web.workflowId { jobs = mkJobs project projectConfig; }
      ) projects;

      # The registry a tag is pushed to, which is the one a release refers to.
      famedly.standards.release.signedImages = lib.mapAttrsToList (_: projectConfig: {
        reference = "${projectConfig.web.image.releaseRegistry}/${projectConfig.web.image.name}";
        workflow = "${projectConfig.web.workflowId}.yml";
      }) projects;
    };
}
