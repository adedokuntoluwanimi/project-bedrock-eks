param(
    [string]$UserName = "bedrock-dev-view",
    [string]$OutputPath = ".grading-credentials.json"
)

$ErrorActionPreference = "Stop"

if (Test-Path -LiteralPath $OutputPath) {
    throw "The credentials file already exists at '$OutputPath'. Move or securely delete it before creating another key."
}

$alphabet = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@#%"
$random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$randomBytes = New-Object byte[] 4
$passwordCharacters = 1..24 | ForEach-Object {
    $random.GetBytes($randomBytes)
    $index = [BitConverter]::ToUInt32($randomBytes, 0) % $alphabet.Length
    $alphabet[$index]
}
$random.Dispose()
$consolePassword = -join $passwordCharacters

aws iam create-login-profile `
    --user-name $UserName `
    --password $consolePassword `
    --password-reset-required | Out-Null

$accessKey = aws iam create-access-key --user-name $UserName | ConvertFrom-Json
$accountId = aws sts get-caller-identity --query Account --output text

$credentials = [ordered]@{
    account_id       = $accountId
    console_url      = "https://$accountId.signin.aws.amazon.com/console"
    username         = $UserName
    console_password = $consolePassword
    access_key_id    = $accessKey.AccessKey.AccessKeyId
    secret_access_key = $accessKey.AccessKey.SecretAccessKey
}

$credentials | ConvertTo-Json | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Write-Host "Credentials were written to '$OutputPath'. This file is ignored by Git; share it only through the private grading document."
