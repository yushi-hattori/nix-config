# Google Cloud CLI (gcloud) — used to set up Google Workspace / Docs MCP auth.
{ pkgs, ... }:
{
  home.packages = [ pkgs.google-cloud-sdk ];
}
