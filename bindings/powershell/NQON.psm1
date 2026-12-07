# SPDX-License-Identifier: Apache-2.0
function ConvertFrom-Nqon {
    param([Parameter(Mandatory=$true)][string]$InputObject)
    $script = Join-Path $PSScriptRoot "../../bin/nqon.mjs"
    $tmp = [System.IO.Path]::GetTempFileName()
    try {
        [System.IO.File]::WriteAllText($tmp, $InputObject)
        $json = & node $script to-json $tmp
        return ($json | ConvertFrom-Json)
    } finally {
        Remove-Item -Force $tmp -ErrorAction SilentlyContinue
    }
}

function Test-Nqon {
    param([Parameter(Mandatory=$true)][string]$Path)
    $script = Join-Path $PSScriptRoot "../../bin/nqon.mjs"
    & node $script validate $Path | Out-Null
    return ($LASTEXITCODE -eq 0)
}
