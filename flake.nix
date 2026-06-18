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
     buildCModule = buildLib.buildCModule { inherit kernel; };
     linuxConfigs = pkgs.callPackage "${kernelFlake}/configs/kernel.nix" {
       enableBPF = false;
       enableRust = false;
       enableKdf = true;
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

     module = (buildCModule { name = "modules"; src = ./examples; }).overrideAttrs (_: {
      KDIR = "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build";
    });

     modules = [ module ];

     kernelDrv = buildLib.buildKernel {
       inherit (kernelArgs) src modDirVersion version;
       kernelPatches = [];
       inherit configfile configModule nixpkgs;
     };

     linuxDrv = pkgs.linuxPackagesFor kernelDrv;
     kernel = linuxDrv.kernel;

     initramfs = buildLib.buildInitramfs {
       inherit kernel modules;
     };

     runQemu = (buildLib.buildQemuCmd { inherit kernel initramfs; }).overrideAttrs (prev: {
       text = ''
       sudo qemu-system-x86_64 \
         -enable-kvm \
         -kernel ${kernel}/bzImage \
         -initrd ${initramfs}/initrd.gz \
         -nographic -append "console=ttyS0" \
         -no-reboot \
         -s

       '';
     });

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
