# Run in Windows PowerShell (not in GitHub Actions).
# A private PFX stays on your PC; its encrypted copy and password go directly to GitHub Secrets.
[CmdletBinding()]
param(
    [string]$BackupDirectory = (Join-Path $env:USERPROFILE 'Linphone-signing')
)
$ErrorActionPreference = 'Stop'
$repo = 'remynicol/linphone-android'
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'Install GitHub CLI: winget install --id GitHub.cli -e ; reopen PowerShell and retry.'
}
gh auth status --hostname github.com
if ($LASTEXITCODE -ne 0) {
    gh auth login --hostname github.com --web --git-protocol https
    if ($LASTEXITCODE -ne 0) { throw 'GitHub authentication failed.' }
}

# Refuse to generate a replacement key if GitHub already has signing material.
$secretJson = gh secret list --repo $repo --json name
if ($LASTEXITCODE -ne 0) { throw 'Unable to inspect GitHub secrets.' }
$existingSecrets = $secretJson | ConvertFrom-Json
$variableJson = gh variable list --repo $repo --json name,value
if ($LASTEXITCODE -ne 0) { throw 'Unable to inspect GitHub variables.' }
$existingFingerprint = ($variableJson | ConvertFrom-Json | Where-Object name -eq 'ANDROID_SIGNING_CERT_SHA256').value

New-Item -ItemType Directory -Force -Path $BackupDirectory | Out-Null
$pfx = Join-Path $BackupDirectory 'linphone-signing.p12'
if (!(Test-Path -LiteralPath $pfx) -and ($existingFingerprint -or ($existingSecrets | Where-Object name -in @('ANDROID_SIGNING_KEY_B64','ANDROID_SIGNING_PASSWORD')))) {
    throw 'Signing credentials already exist in GitHub. Restore the original PFX; do not generate a replacement.'
}
$password = Read-Host 'PFX password (use a strong password and save it in your password manager)' -AsSecureString
if ($password.Length -lt 12) { throw 'Use at least 12 characters.' }
if (!(Test-Path -LiteralPath $pfx)) {
    $cert = New-SelfSignedCertificate -Subject 'CN=Linphone Personal Android Signing' -Type Custom -KeyAlgorithm RSA -KeyLength 3072 -HashAlgorithm SHA256 -KeyExportPolicy Exportable -KeyUsage DigitalSignature -NotAfter (Get-Date).AddYears(30) -CertStoreLocation 'Cert:\CurrentUser\My'
    try {
        Export-PfxCertificate -Cert $cert -FilePath $pfx -Password $password -ChainOption EndEntityCertOnly -CryptoAlgorithmOption AES256_SHA256 | Out-Null
    } finally {
        Remove-Item -LiteralPath ("Cert:\CurrentUser\My\" + $cert.Thumbprint) -ErrorAction SilentlyContinue
    }
}
$pfxData = Get-PfxData -FilePath $pfx -Password $password
$certificates = @($pfxData.EndEntityCertificates)
if ($certificates.Count -ne 1) { throw 'Expected exactly one signing certificate.' }
$sha = [System.Security.Cryptography.SHA256]::Create()
try { $fingerprint = [BitConverter]::ToString($sha.ComputeHash($certificates[0].RawData)).Replace('-', '').ToLowerInvariant() }
finally { $sha.Dispose() }
if ($existingFingerprint -and $existingFingerprint.ToLowerInvariant() -ne $fingerprint) {
    throw 'Certificate does not match the previously registered fingerprint. Refusing to rotate the key.'
}

function Set-GitHubSecret([string]$Name, [string]$Value) {
    # Write directly to stdin without a trailing newline; no secret in arguments or console output.
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = (Get-Command gh -CommandType Application).Source
    $start.Arguments = "secret set $Name --repo $repo"
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $process = [System.Diagnostics.Process]::Start($start)
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Value)
        $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $process.StandardInput.Close()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "GitHub secret update failed: $Name" }
    } finally { $process.Dispose() }
}
$plain = [System.Net.NetworkCredential]::new('', $password).Password
try {
    Set-GitHubSecret 'ANDROID_SIGNING_KEY_B64' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($pfx)))
    Set-GitHubSecret 'ANDROID_SIGNING_PASSWORD' $plain
} finally {
    $plain = $null
    $password.Dispose()
}
gh variable set ANDROID_SIGNING_CERT_SHA256 --body $fingerprint --repo $repo
if ($LASTEXITCODE -ne 0) { throw 'Unable to register public certificate fingerprint.' }
Write-Host "Signing credentials configured successfully."
Write-Host "Keep a secure backup of $pfx and its password."
Write-Host "Public certificate SHA-256: $fingerprint"
