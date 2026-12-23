## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# The project configuration the fixture is evaluated against. Every option the
# Dart standards offer is set to something other than its default here, so that
# a refactor which drops one shows up as a difference in the generated files
# rather than as a silent loss downstream.
{
  perSystem = { pkgs, ... }: {
    famedly.standards.dart.projects = {
      # A plain Dart server at the repository root: the compiled-binary image,
      # the checks that need no framework, and the vodozemac bindings.
      "." = {
        checks = {
          testCommand = "dart test test/unit/";
          privateDependencies = true;

          coverage = {
            enable = true;
            flags = "unit-tests";
          };

          licenses.enable = true;

          dependencies = {
            enable = true;
            ignore = [ "build_runner" ];
          };
        };

        linting = {
          exclude = [ "lib/shared/l10n/*.dart" ];

          dartCodeLinter = {
            enable = true;
            disabledRules = [ "member-ordering" ];

            extraRules = [
              {
                avoid-banned-imports.entries = [
                  {
                    paths = [ "features/.*\\.dart" ];
                    deny = [ "services/implementations.*\\.dart" ];
                    message = "Use the service API instead.";
                  }
                ];
              }
            ];
          };
        };

        runtime = {
          libraries = [ pkgs.sqlite ];
          env.FIXTURE_RUNTIME = "set";
        };

        vodozemac.enable = true;

        image = {
          enable = true;
          name = "famedly-fixture-server";
          entrypoint = "bin/fixture.dart";
          binary = "fixture";
          healthPath = "/api/v1/health";
          writableDirs = [ "/app/data" ];
          gate = "./.github/workflows/test.yaml";
          files."/app/config.yaml" = ./files/config.yaml;
        };
      };

      # A Flutter application in a subdirectory: the web target and all three
      # of its destinations, plus the checks only a framework project has.
      "./app" = {
        flutter = true;

        checks = {
          testCommand = "flutter test --coverage";
          browser = true;
          coverage.enable = true;
          translations.enable = true;
          fatalInfos = false;
        };

        web = {
          enable = true;
          sentry.enable = true;
          livekitE2eeWorker.enable = true;
          buildArgs = [ "--dart-define=FLAVOR=production" ];

          preBuildSteps = [
            {
              name = "Prepare the web build";
              run = "./scripts/prepare-web.sh";
            }
          ];

          image = {
            enable = true;
            name = "famedly-fixture-client";
            server = "nginx";
            crossOriginIsolation = true;
            nightlyBranches = [ "next" ];

            extraConfig = ''
              location /assets/ {
                try_files $uri =404;
              }
            '';
          };

          githubPages = {
            enable = true;
            baseHref = "/famedly-fixture/";
          };

          reviewApp = {
            enable = true;
            projectName = "famedly-fixture";
          };
        };
      };
    };

    # A Rust service beside them. The fixture has grown past its directory's
    # name: this is the one place that evaluates the standards the way a
    # repository uses them, and an image is the part of the Rust standards
    # that generates anything worth diffing.
    famedly.standards.rust.projects."./service".image = {
      enable = true;
      name = "famedly-fixture-service";

      # Any package with a `meta.mainProgram` stands in for a compiled
      # service: the image is instantiated here, never started.
      package = pkgs.hello;

      port = 8081;
      healthPath = "/";
      user.uid = 20002;
      releaseRegistry = "registry.famedly.net/docker-oss";
      runners.arm64Release = "ubuntu-24.04-arm-8core";
    };

    # The same image for a package in no language the standards know, with
    # every option the Rust one leaves at its default set instead.
    famedly.standards.images.daemon = {
      name = "famedly-fixture-daemon";
      package = pkgs.hello;
      lockfile = "daemon/package-lock.json";

      port = 8082;
      healthPath = "/health";

      user = {
        uid = 30003;
        gid = 30004;
      };

      nightlyRegistry = "registry.famedly.net/docker-oss-nightly";

      runners = {
        amd64 = "ubuntu-24.04";
        arm64 = "ubuntu-24.04-arm-4core";
      };
    };

    # A site that is a package of the flake rather than a build CI makes,
    # served by the server the Flutter project above does not use, with the
    # options that one leaves at their defaults set instead.
    famedly.standards.webImages.site = {
      name = "famedly-fixture-site";
      site = pkgs.runCommand "fixture-site" { } "cp -r ${./files} $out";
      lockfile = "site/package-lock.json";

      documentRoot = "/srv/site";
      cacheControl = true;
      headers.X-Frame-Options = "SAMEORIGIN";
      contentTypes.json = "application/json";

      port = 8083;
      releaseRegistry = "registry.famedly.net/docker-oss";
      runners.arm64 = "ubuntu-24.04-arm-4core";
    };
  };
}
