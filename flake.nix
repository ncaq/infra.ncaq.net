{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      flake-parts,
      treefmt-nix,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        treefmt-nix.flakeModule
      ];

      systems = [ "x86_64-linux" ];

      perSystem =
        {
          system,
          ...
        }:
        let
          pkgs = import inputs.nixpkgs {
            inherit system;
            config = {
              allowlistedLicenses = with inputs.nixpkgs.lib.licenses; [
                bsl11 # Terraformを使うので許可します。個人的にもAGPLがフリーでbsl11がフリーじゃないのはあまり納得感がない。
              ];
            };
          };

          mkr = pkgs.callPackage ./pkgs/mkr.nix { };
          terraform-state-history-worker = pkgs.callPackage ./pkgs/terraform-state-history-worker.nix { };
        in
        {
          treefmt.config = {
            projectRootFile = "flake.nix";
            programs = {
              actionlint.enable = true;
              deadnix.enable = true;
              hclfmt.enable = true;
              nixfmt.enable = true;
              prettier.enable = true;
              shellcheck.enable = true;
              shfmt.enable = true;
              statix = {
                enable = true;
                # treefmt-nixは自分で作った設定を渡すので、
                # 手で`statix check`を実行した時と同じ`statix.toml`の設定を読ませる。
                disabled-lints = (pkgs.lib.importTOML ./statix.toml).disabled;
              };
              terraform.enable = true;
              typos = {
                enable = true;
                # 綴りの誤りは報告するだけにして、書き換えさせない。
                # 固有名詞や識別子が別の語へ黙って書き換わると、
                # コーディングエージェントなどが変更に気付かず混乱する。
                # 報告を見て、本当の誤りなら手で直し、正しい表記なら_typos.tomlへ登録する。
                autoFix = false;
              };
              zizmor.enable = true;
            };
            settings.formatter = {
              editorconfig-checker = {
                command = pkgs.editorconfig-checker;
                includes = [ "*" ];
              };
              zizmor.options = [ "--pedantic" ];
            };
          };

          apps = {
            terraform-validate = {
              type = "app";
              meta.description = "Terraform validate because network is required";
              program = pkgs.lib.getExe (
                pkgs.writeShellApplication {
                  name = "terraform-validate";
                  runtimeInputs = [ pkgs.terraform ];
                  text = ''
                    cd "$(git rev-parse --show-toplevel)"
                    terraform init -backend=false -lockfile=readonly
                    terraform validate
                  '';
                }
              );
            };
            # `cloudflare/terraform_state_history.tf`の`external`データソースが、
            # planのたびに呼んでWorkerのJavaScriptを受け取る。
            # `external`は値が文字列だけのJSONのオブジェクトを読む。
            terraform-state-history-worker-external = {
              type = "app";
              meta.description = "Print the built terraform-state-history Worker as JSON for Terraform's external data source";
              program = pkgs.lib.getExe (
                pkgs.writeShellApplication {
                  name = "terraform-state-history-worker-external";
                  runtimeInputs = [ pkgs.jq ];
                  text = ''
                    jq --null-input --rawfile content ${terraform-state-history-worker}/index.js '{content: $content}'
                  '';
                }
              );
            };
          };

          packages = {
            # flake.lockの管理バージョンをre-exportすることで安定した利用を促進。
            inherit (pkgs)
              nix-fast-build
              terraform-mcp-server
              ;
            inherit terraform-state-history-worker;
          };

          # CIの`nix-fast-build`でWorkerの型を検査する。
          checks = {
            inherit terraform-state-history-worker;
          };

          devShells.default = pkgs.mkShell {
            buildInputs = with pkgs; [
              # treefmtで指定したプログラムの単体版。
              actionlint
              deadnix
              editorconfig-checker
              nixfmt
              prettier
              shellcheck
              shfmt
              statix
              typos
              zizmor

              # nixの関連ツール。
              nix-fast-build

              # GitHub関連ツール。
              gh

              # インフラ関連ツール。
              awscli2 # R2に残したstateの過去の版を取り出す。
              cf-terraforming
              mkr
              sops
              terraform
              terraform-docs
              terraform-ls
              tflint

              # `cloudflare/terraform_state_history/`のWorkerの開発に使う。
              # エディタ向けの型定義は`wrangler types --include-env=false`で作る。
              typescript
              wrangler
            ];
          };
        };
    };

  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org/"
      "https://niks3-public.ncaq.net/"
      "https://ncaq.cachix.org/"
      "https://nix-community.cachix.org/"
    ];
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "niks3-public.ncaq.net-1:e/B9GomqDchMBmx3IW/TMQDF8sjUCQzEofKhpehXl04="
      "ncaq.cachix.org-1:XF346GXI2n77SB5Yzqwhdfo7r0nFcZBaHsiiMOEljiE="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };
}
