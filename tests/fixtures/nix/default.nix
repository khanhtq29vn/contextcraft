# A local package.
{ pkgs }:
let helper = import ./helper.nix;
in {
  package = pkgs.callPackage ./package {};
  source = ./asset.txt;
  message = name: "Hello ${name}";
}
