# Downloads llama-server for Windows (llama.cpp's Vulkan build, which uses
# the graphics card when there is one and the processor otherwise),
# checks its SHA-256 digest and unpacks it into -Destination. The release
# workflow puts it next to fir_file_manager.exe in a "llama" folder, where
# the app looks for it. The model is not included; the app downloads it
# when the user turns the assistant on.
param(
  [Parameter(Mandatory = $true)][string]$Destination
)
$ErrorActionPreference = 'Stop'

$Tag = 'b13368'
$Asset = "llama-$Tag-bin-win-vulkan-x64.zip"
$Sha256 = '77549767d85ad0fa04d8c5823394baad7b24ee032e2f444b065c65d51e125a07'
$Url = "https://github.com/ggml-org/llama.cpp/releases/download/$Tag/$Asset"

$Archive = Join-Path ([System.IO.Path]::GetTempPath()) $Asset
Invoke-WebRequest -Uri $Url -OutFile $Archive -UseBasicParsing
$Actual = (Get-FileHash -Algorithm SHA256 $Archive).Hash.ToLowerInvariant()
if ($Actual -ne $Sha256) {
  Remove-Item $Archive
  throw "SHA-256 mismatch: expected $Sha256, got $Actual"
}

$Stage = Join-Path ([System.IO.Path]::GetTempPath()) "llama-$Tag"
if (Test-Path $Stage) { Remove-Item -Recurse -Force $Stage }
Expand-Archive -Path $Archive -DestinationPath $Stage
$Server = Get-ChildItem -Path $Stage -Recurse -Filter 'llama-server.exe' |
  Select-Object -First 1
if (-not $Server) { throw 'llama-server.exe is not in the archive' }

New-Item -ItemType Directory -Force -Path $Destination | Out-Null
Copy-Item $Server.FullName $Destination
# The DLLs the server loads (ggml backends, llama) sit next to it.
Get-ChildItem -Path $Server.DirectoryName -Filter '*.dll' |
  Copy-Item -Destination $Destination
Write-Host "llama-server ready in $Destination"
