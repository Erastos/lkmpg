{
   inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-25.11";
   inputs.kernelFlake = {
     url = "github:jordanisaacs/kernel-development-flake";
     inputs.nixpkgs.follows = "nixpkgs";
   };
   outputs = {
     self,
     nixpkgs,
     kernelFlake
   }:
   let
     system = "x86_64-linux";
     pkgs = nixpkgs.legacyPackages.${system};
     buildLib = kernelFlake.lib.builders { inherit pkgs; };
     linuxConfigs = pkgs.callPackage "${kernelFlake}/configs/kernel.nix" {
       enableBPF = false;
       enableRust = false;
       enableKdf = false;
     };
     inherit (linuxConfigs) kernelArgs kernelConfig;
     configModule = buildLib.buildKernelConfigModule {
       inherit (kernelConfig) structuredExtraConfig;
       inherit nixpkgs;
     };
     configfile = buildLib.buildKernelConfig {
       inherit (kernelConfig) generateConfigFlags;
       inherit configModule kernel nixpkgs;
     };

     kernelDrv = buildLib.buildKernel {
       inherit (kernelArgs) src modDirVersion version;
       kernelPatches = [];
       inherit configfile configModule nixpkgs;
     };

     linuxDrv = pkgs.linuxPackagesFor kernelDrv;
     kernel = linuxDrv.kernel;

     initramfs = buildLib.buildInitramfs {
       inherit kernel;
     };

     runQemu = buildLib.buildQemuCmd {inherit kernel initramfs;};
   in
   {
     packages.${system} = {
       inherit kernel initramfs runQemu;
     };
     devShells.${system}.default = pkgs.mkShell {
       nativeBuildInputs = [ pkgs.qemu ];
       KERNEL = kernel.dev;
     };
   };
}
