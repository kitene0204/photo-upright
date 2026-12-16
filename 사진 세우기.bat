@echo off
rem Runs the .ps1 in this folder, so the .bat can be renamed freely.
for %%f in ("%~dp0*.ps1") do powershell -NoProfile -ExecutionPolicy Bypass -File "%%f" %*
