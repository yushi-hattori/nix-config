# python — python toolchain.
#
# A python313 env with the data-science stack (pandas, numpy, sklearn, jupyter,
# etc.). PyTorch/ROCm is intentionally left to mamba/conda to avoid long Nix
# build times. ROCm visibility tools (rocm-smi/rocminfo) are host-specific and
# live in users/yhattori/hosts/framework13.nix.
{ pkgs, ... }:
let
  pythonPackages =
    ps: with ps; [
      pandas
      numpy
      matplotlib
      scikit-learn
      seaborn
      black
      isort
      pip
      ipykernel
      jupyterlab
      ipywidgets
      widgetsnbextension
      jupytext
    ];
in
{
  home.packages = with pkgs; [
    (python313.withPackages pythonPackages)
  ];
}
