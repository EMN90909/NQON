# SPDX-License-Identifier: Apache-2.0
$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "NQON.psm1") -Force
$nqonPath = Join-Path $PSScriptRoot "../../examples/project-latest.nqon"
if (-not (Test-Nqon $nqonPath)) { throw "Test-Nqon failed" }
$doc = ConvertFrom-Nqon (Get-Content -Raw $nqonPath)
if ($doc.name -ne "demo" -or $doc.version -ne ">" -or $doc.private -ne $true -or $doc.packages.forge -ne ">") {
    throw "PowerShell NQON mismatch"
}
Write-Output "POWERSHELL_BINDINGS_OK"
